#!/usr/bin/env bash
# Batch 2 of the Scaleway Elastic Metal benchmark: local-mode (on-server,
# zero WAN RTT) loadbench + kube-burner v2.9.0 + ClusterLoader2 for
#   tachyk k3s canonical-k8s kubespray kubekey kubeedge kind minikube k3d
# sequentially on one EM-B212X-SSD (bench-metal-b2), fresh Ubuntu 24.04
# reinstall before every stack except the first.
#
# Usage:
#   batch2.sh --run-dir DIR [--suffix b2] [--stacks "..."] [--reuse-existing]
#
# A failing step is recorded in DIR/<stack>/error.txt and the batch continues
# with the next stack. The EXIT trap deletes the bench-metal-b2 server and
# writes DIR/cleanup-verified.txt (unless KEEP_ON_FAILURE=1).
set -uo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

suffix="b2"
run_dir=""
reuse_existing=0
stacks="tachyk k3s canonical-k8s kubespray kubekey kubeedge kind minikube k3d"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-dir) run_dir="$2"; shift 2 ;;
    --suffix) suffix="$2"; shift 2 ;;
    --stacks) stacks="$2"; shift 2 ;;
    --reuse-existing) reuse_existing=1; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -n "$run_dir" ]] || die "--run-dir is required"
case "$run_dir" in
  *20261226-184735*) die "refusing to write into the Batch 1 results directory" ;;
esac
mkdir -p "$run_dir"
run_dir="$(cd "$run_dir" && pwd)"

require_cmds bash curl jq ssh scp python3 sha256sum timeout
require_secret

server_name="${METAL_TAG_PREFIX}${suffix}"
KEEP_ON_FAILURE="${KEEP_ON_FAILURE:-0}"

for s in $stacks; do
  [[ -x "$METAL_ROOT/stacks/$s.sh" ]] || die "unknown stack: $s"
done
[[ -x "$TACHYK_BIN" ]] || die "tachyk binary not found: $TACHYK_BIN"
log "batch2: tachyk binary $TACHYK_BIN ($(sha256sum "$TACHYK_BIN" | awk '{print $1}')) $("$TACHYK_BIN" --version)"
log "batch2: loadbench sha256 $(sha256sum "$METAL_ROOT/vendor/loadbench" | awk '{print $1}')"
log "batch2: kube-burner $("$METAL_ROOT/vendor/kube-burner" version 2>/dev/null | awk '/^Version:/ {print $2}')"
log "batch2: results directory $run_dir"
log "batch2: stacks: $stacks"
log "batch2: pid $$"
echo "$$" >"$run_dir/runner.pid"

record_error() {
  local dir="$1" step="$2" rc="$3" logfile="$4"
  {
    echo "[$(date -Iseconds)] step=$step exit_code=$rc"
    if [[ -n "$logfile" && -f "$logfile" ]]; then
      echo "--- last 60 lines of $(basename "$logfile") ---"
      tail -n 60 "$logfile"
    fi
  } >>"$dir/error.txt"
  log "batch2: recorded failure step=$step rc=$rc in $dir/error.txt"
}

# Delete only the Batch 2 server, then verify.
cleanup_batch2() {
  local rc=$?
  trap - EXIT
  if [[ "$KEEP_ON_FAILURE" == "1" ]]; then
    log "batch2 exit trap: KEEP_ON_FAILURE=1, leaving $server_name in place"
    exit "$rc"
  fi
  log "batch2 exit trap: rc=$rc, deleting $server_name"
  local rows zone id name status
  rows="$(list_bench_servers 2>/dev/null | awk -v n="$server_name" '$3 == n')"
  while IFS=$'\t' read -r zone id name status; do
    [[ -n "$id" ]] || continue
    log "batch2 cleanup: deleting $name ($id) in $zone, status=$status"
    scw_api DELETE "/baremetal/v1/zones/$zone/servers/$id" >/dev/null || log "batch2 cleanup: delete request for $id failed, will re-check"
  done <<<"$rows"
  local deadline=$((SECONDS + 1800)) left
  while (( SECONDS < deadline )); do
    left="$(list_bench_servers 2>/dev/null | awk -v n="$server_name" '$3 == n' | grep -c . || true)"
    [[ "$left" == "0" ]] && break
    log "batch2 cleanup: waiting for deletion, $left $server_name server(s) still listed"
    sleep 20
  done
  # provision-metal.sh records a harness-uploaded IAM key in state/ssh-key-id;
  # remove it like cleanup-metal.sh does, but only if no bench server remains.
  local bench_left all_left
  bench_left="$(list_bench_servers 2>/dev/null | grep -c . || true)"
  if [[ "$bench_left" == "0" && -f "$METAL_ROOT/state/ssh-key-id" ]]; then
    local key_id
    key_id="$(cat "$METAL_ROOT/state/ssh-key-id")"
    if scw_api DELETE "/iam/v1alpha1/ssh-keys/$key_id" >/dev/null; then
      log "batch2 cleanup: deleted harness IAM SSH key $key_id"
      rm -f "$METAL_ROOT/state/ssh-key-id"
    else
      log "batch2 cleanup: could not delete harness IAM SSH key $key_id"
    fi
  fi
  all_left="$(count_all_servers 2>/dev/null || echo unknown)"
  {
    echo "checked_at=$(date -Iseconds)"
    echo "runner_exit_code=$rc"
    echo "batch2_server_name=$server_name"
    echo "batch2_servers_remaining=$(list_bench_servers 2>/dev/null | awk -v n="$server_name" '$3 == n' | grep -c . || true)"
    echo "bench_metal_servers_remaining=$bench_left"
    echo "all_elastic_metal_servers=$all_left"
    local z n
    for z in "${METAL_ZONES[@]}"; do
      n="$(scw_api GET "/baremetal/v1/zones/$z/servers?project_id=$SCW_PROJECT_ID&page_size=100" 2>/dev/null | jq '.servers | length' 2>/dev/null || echo unknown)"
      echo "zone_$z=$n"
    done
  } >"$run_dir/cleanup-verified.txt"
  cat "$run_dir/cleanup-verified.txt" >&2
  log "batch2 cleanup: verified bench_metal_servers_remaining=$bench_left all_elastic_metal_servers=$all_left"
  exit "$rc"
}
trap cleanup_batch2 EXIT
trap 'log "batch2: received signal, exiting"; exit 143' TERM INT HUP

if [[ "$reuse_existing" -eq 1 ]]; then
  load_state "$suffix"
  log "batch2: reusing $SERVER_NAME ($SERVER_ID) at $SERVER_IP"
  wait_ssh "$SERVER_IP" || die "SSH did not come up on $SERVER_IP"
else
  log "batch2: provisioning $server_name"
  if ! "$METAL_ROOT/provision-metal.sh" --suffix "$suffix" --execute >"$run_dir/provision.log" 2>&1; then
    cat "$run_dir/provision.log" >&2
    die "provisioning $server_name failed"
  fi
  cat "$run_dir/provision.log" >&2
fi
load_state "$suffix"
log "batch2: server $SERVER_NAME id=$SERVER_ID ip=$SERVER_IP zone=$SERVER_ZONE, SSH is up"
{
  echo "server_id=$SERVER_ID"
  echo "server_name=$SERVER_NAME"
  echo "server_ip=$SERVER_IP"
  echo "zone=$SERVER_ZONE"
} >"$run_dir/server.txt"

first=1
for s in $stacks; do
  dir="$run_dir/$s"
  mkdir -p "$dir"
  echo "running" >"$dir/status.txt"
  if [[ $first -eq 0 ]]; then
    log "batch2: $s: reinstalling Ubuntu 24.04 before the stack"
    if ! "$METAL_ROOT/reinstall-os.sh" --suffix "$suffix" --execute >"$dir/reinstall.log" 2>&1; then
      log "batch2: $s: reinstall failed, retrying once"
      if ! "$METAL_ROOT/reinstall-os.sh" --suffix "$suffix" --execute >>"$dir/reinstall.log" 2>&1; then
        record_error "$dir" reinstall 1 "$dir/reinstall.log"
        echo "failed: reinstall" >"$dir/status.txt"
        continue
      fi
    fi
  fi
  first=0
  load_state "$suffix"
  export SERVER_IP SERVER_ID SERVER_ZONE
  export STACK_DIR="$dir"

  log "batch2: $s: prepare"
  rc=0
  timeout 3600 "$METAL_ROOT/stacks/$s.sh" prepare >"$dir/prepare.log" 2>&1 || rc=$?
  if [[ $rc -ne 0 ]]; then
    record_error "$dir" prepare "$rc" "$dir/prepare.log"
    echo "failed: prepare" >"$dir/status.txt"
    continue
  fi

  log "batch2: $s: bootstrap"
  rc=0
  timeout 3600 "$METAL_ROOT/stacks/$s.sh" bootstrap >"$dir/bootstrap.log" 2>&1 || rc=$?
  if [[ $rc -ne 0 ]]; then
    record_error "$dir" bootstrap "$rc" "$dir/bootstrap.log"
    echo "failed: bootstrap" >"$dir/status.txt"
    continue
  fi
  cat "$dir/bootstrap.json" >&2 2>/dev/null || true

  stack_failed=0
  log "batch2: $s: loadbench (on-server, local mode)"
  rc=0
  timeout 3600 "$METAL_ROOT/run-loadbench-local.sh" --stack "$s" --suffix "$suffix" --out "$dir" >"$dir/run-bench.log" 2>&1 || rc=$?
  if [[ $rc -ne 0 ]]; then
    record_error "$dir" loadbench-local "$rc" "$dir/run-bench.log"
    stack_failed=1
  fi

  if [[ -f "$dir/kubeconfig" ]]; then
    log "batch2: $s: kube-burner v2.9.0 (local mode)"
    rc=0
    timeout 5400 "$METAL_ROOT/run-kube-burner.sh" --stack "$s" --kubeconfig "$dir/kubeconfig" \
      --out "$dir/kube-burner" --iterations "$ITERATIONS" --mode local --server-ip "$SERVER_IP" \
      >"$dir/kube-burner.log" 2>&1 || rc=$?
    if [[ $rc -ne 0 ]]; then
      record_error "$dir" kube-burner "$rc" "$dir/kube-burner.log"
      stack_failed=1
    fi

    log "batch2: $s: ClusterLoader2 (local mode)"
    rc=0
    timeout 5400 "$METAL_ROOT/run-clusterloader2.sh" --stack "$s" --kubeconfig "$dir/kubeconfig" \
      --out "$dir/clusterloader2" --iterations "$ITERATIONS" --mode local --server-ip "$SERVER_IP" \
      >"$dir/clusterloader2.log" 2>&1 || rc=$?
    if [[ $rc -ne 0 ]]; then
      record_error "$dir" clusterloader2 "$rc" "$dir/clusterloader2.log"
      stack_failed=1
    fi
  else
    record_error "$dir" kubeconfig 1 ""
    stack_failed=1
  fi

  if [[ $stack_failed -eq 0 ]]; then
    echo "ok" >"$dir/status.txt"
  else
    echo "completed-with-errors" >"$dir/status.txt"
  fi
  log "batch2: $s: finished ($(cat "$dir/status.txt"))"
done

python3 "$METAL_ROOT/lib/summarize_run.py" "$run_dir" >"$run_dir/summarize.log" 2>&1 || log "batch2: summary generation failed"
log "batch2: run finished, cleanup runs on exit"

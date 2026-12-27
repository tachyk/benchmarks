#!/usr/bin/env bash
# End-to-end Scaleway Elastic Metal benchmark.
#
# Sequential (default): one hourly server. Before every stack, including the
# first, the OS is freshly installed (first stack uses the initial install,
# later stacks use reinstall-os.sh). Talos replaces the disk from rescue mode.
#
# Parallel (--parallel): one server per stack, all installed at once.
#
# Usage:
#   orchestrate.sh --dry-run [--stacks "tachyk k3s"] [--parallel]
#   orchestrate.sh --execute [--stacks "..."] [--parallel]
#
# Resume options:
#   --run-dir DIR         write into an existing results directory
#   --reinstall-first     with --reuse-existing, reinstall Ubuntu before the
#                         first listed stack (use when that stack is not
#                         already prepared on the current OS)
#   --keep-server         do not delete bench-metal-* servers on exit
#
# --execute creates billable servers. The EXIT trap deletes every server whose
# name starts with bench-metal- and checks that none remain.
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

execute=0
parallel=0
reuse_existing=0
reinstall_first=0
keep_server=0
run_dir_override=""
stacks="$STACKS"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) execute=0; shift ;;
    --execute) execute=1; shift ;;
    --parallel) parallel=1; shift ;;
    --reuse-existing) reuse_existing=1; shift ;;
    --reinstall-first) reinstall_first=1; shift ;;
    --keep-server) keep_server=1; shift ;;
    --run-dir) run_dir_override="$2"; shift 2 ;;
    --stacks) stacks="$2"; shift 2 ;;
    --stacks=*) stacks="${1#--stacks=}"; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done

require_cmds bash curl jq ssh scp python3 sha256sum
require_secret

stacks="${stacks//,/ }"
for s in $stacks; do
  [[ -x "$METAL_ROOT/stacks/$s.sh" ]] || die "unknown stack: $s"
done

if [[ " $stacks " == *" talos "* && "$LOADGEN_MODE" != "local" ]]; then
  die "Talos has no shell, so LOADGEN_MODE must be local for a comparable matrix"
fi

if [[ " $stacks " == *" tachyk "* ]]; then
  [[ -x "$TACHYK_BIN" ]] || die "tachyk binary not found: $TACHYK_BIN"
  log "tachyk binary: $TACHYK_BIN ($(sha256sum "$TACHYK_BIN" | awk '{print $1}')) $("$TACHYK_BIN" --version)"
fi

for bin in loadbench kubectl kubeone talosctl; do
  [[ -x "$METAL_ROOT/vendor/$bin" ]] || die "missing vendor/$bin"
done
log "loadbench sha256 $(sha256sum "$METAL_ROOT/vendor/loadbench" | awk '{print $1}')"

if [[ -n "$run_dir_override" ]]; then
  run_dir="$run_dir_override"
  [[ -d "$run_dir" ]] || die "--run-dir does not exist: $run_dir"
else
  stamp="$(date '+%Y%m%d-%H%M%S')"
  run_dir="$METAL_ROOT/results/$stamp"
fi
mkdir -p "$run_dir"
log "results directory: $run_dir"
log "stacks: $stacks"
log "mode: $([[ $parallel -eq 1 ]] && echo parallel || echo sequential)"

cleanup_done=0
cleanup_on_exit() {
  local rc=$?
  if [[ "$execute" -eq 1 && "$cleanup_done" -eq 0 && "$keep_server" -eq 0 ]]; then
    cleanup_done=1
    log "exit trap: cleaning up bench-metal-* servers"
    "$METAL_ROOT/cleanup-metal.sh" --execute || log "cleanup reported an error"
  fi
  if [[ "$keep_server" -eq 1 ]]; then
    log "exit trap: --keep-server set, leaving bench-metal-* servers in place"
  fi
  exit "$rc"
}
trap cleanup_on_exit EXIT

if [[ "$execute" -ne 1 ]]; then
  log "dry-run: read-only checks only, no server will be created"
  total="$(count_all_servers)"
  bench="$(list_bench_servers | grep -c . || true)"
  log "Elastic Metal servers in project: $total total, $bench named bench-metal-*"
  "$METAL_ROOT/provision-metal.sh" --suffix seq --dry-run
  if [[ "$parallel" -eq 1 ]]; then
    for s in $stacks; do
      log "dry-run: parallel server bench-metal-$s"
    done
  else
    log "dry-run: sequential plan on bench-metal-seq"
    first=1
    for s in $stacks; do
      if [[ $first -eq 1 ]]; then
        log "  $s: use initial Ubuntu install, prepare, bootstrap, benchmark"
        first=0
      else
        log "  $s: reinstall Ubuntu 24.04, prepare, bootstrap, benchmark"
      fi
    done
  fi
  "$METAL_ROOT/cleanup-metal.sh" --dry-run
  log "dry-run complete"
  exit 0
fi

run_stack() {
  local stack="$1" suffix="$2" dir="$3"
  export SERVER_IP SERVER_ID SERVER_ZONE
  load_state "$suffix"
  export SERVER_IP SERVER_ID SERVER_ZONE
  export STACK_DIR="$dir"
  mkdir -p "$dir"
  log "$stack: prepare"
  "$METAL_ROOT/stacks/$stack.sh" prepare >"$dir/prepare.log" 2>&1
  log "$stack: bootstrap"
  "$METAL_ROOT/stacks/$stack.sh" bootstrap >"$dir/bootstrap.log" 2>&1
  log "$stack: benchmark"
  "$METAL_ROOT/run-bench.sh" --stack "$stack" --suffix "$suffix" --out "$dir" >"$dir/run-bench.log" 2>&1
}

if [[ "$parallel" -eq 1 ]]; then
  pids=()
  for s in $stacks; do
    (
      "$METAL_ROOT/provision-metal.sh" --suffix "$s" --execute >/dev/null
      run_stack "$s" "$s" "$run_dir/$s"
    ) &
    pids+=("$!")
    sleep 5
  done
  fail=0
  for pid in "${pids[@]}"; do
    wait "$pid" || fail=1
  done
  [[ "$fail" -eq 0 ]] || log "one or more parallel stacks failed"
else
  if [[ "$reuse_existing" -eq 1 ]]; then
    load_state seq
    log "reusing existing server $SERVER_NAME ($SERVER_ID) at $SERVER_IP, waiting for SSH"
    wait_ssh "$SERVER_IP" || die "SSH did not come up on $SERVER_IP"
    remote_sudo "$SERVER_IP" "cloud-init status --wait >/dev/null 2>&1 || true"
    log "SSH is up on $SERVER_IP"
  else
    "$METAL_ROOT/provision-metal.sh" --suffix seq --execute >/dev/null
  fi
  first=1
  for s in $stacks; do
    if [[ $first -eq 0 || $reinstall_first -eq 1 ]]; then
      log "$s: reinstalling Ubuntu before the stack"
      "$METAL_ROOT/reinstall-os.sh" --suffix seq --execute
    fi
    first=0
    if ! run_stack "$s" seq "$run_dir/$s"; then
      log "$s: failed, see $run_dir/$s"
    fi
  done
fi

python3 "$METAL_ROOT/lib/summarize_run.py" "$run_dir" || log "summary generation failed"
log "run finished, cleanup runs on exit"

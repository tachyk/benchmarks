#!/usr/bin/env bash
# Run the published loadbench suite against one live cluster and store raw
# results, resource samples, hardware metadata and a short summary.
#
# Usage: run-bench.sh --stack NAME --suffix NAME --out DIR
#
# Expects stacks/<stack>.sh bootstrap to have written:
#   DIR/kubeconfig, DIR/ca.crt, DIR/client.crt, DIR/client.key, DIR/api-port
#   DIR/bootstrap.json
# tachyk also writes DIR/token.
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

stack=""
suffix="seq"
out=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack) stack="$2"; shift 2 ;;
    --suffix) suffix="$2"; shift 2 ;;
    --out) out="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -n "$stack" && -n "$out" ]] || die "usage: run-bench.sh --stack NAME --suffix NAME --out DIR"
[[ -x "$METAL_ROOT/stacks/$stack.sh" ]] || die "unknown stack: $stack"
require_cmds jq python3 curl ssh scp
load_state "$suffix"
export SERVER_IP SERVER_ID SERVER_ZONE
STACK_DIR="$out"
export STACK_DIR
mkdir -p "$STACK_DIR"

kubectl_bin="$METAL_ROOT/vendor/kubectl"
kc="$STACK_DIR/kubeconfig"
port="$(cat "$STACK_DIR/api-port")"
[[ -f "$kc" ]] || die "missing $kc"

node="$("$kubectl_bin" --kubeconfig "$kc" get nodes -o jsonpath='{.items[0].metadata.name}')"
[[ -n "$node" ]] || die "could not read node name"
echo "$node" >"$STACK_DIR/node-name"

# Hardware fingerprint. Talos has no shell, so record what talosctl exposes.
fingerprint() {
  local f="$STACK_DIR/hardware.txt"
  if [[ "$stack" == "talos" ]]; then
    {
      echo "stack=talos (no SSH shell; kernel and CPU from talosctl and the Kubernetes node object)"
      "$METAL_ROOT/vendor/talosctl" --talosconfig "$STACK_DIR/talos-out/talosconfig" -e "$SERVER_IP" -n "$SERVER_IP" version 2>&1 || true
      "$METAL_ROOT/vendor/talosctl" --talosconfig "$STACK_DIR/talos-out/talosconfig" -e "$SERVER_IP" -n "$SERVER_IP" get disks 2>&1 || true
      "$kubectl_bin" --kubeconfig "$kc" get node "$node" -o jsonpath='{.status.nodeInfo}' || true
      echo
      if [[ -f "$METAL_ROOT/state/$suffix-hardware.txt" ]]; then
        echo "--- hardware recorded on the Ubuntu install of this server ---"
        cat "$METAL_ROOT/state/$suffix-hardware.txt"
      fi
    } >"$f" 2>&1
  else
    remote_sudo "$SERVER_IP" "echo '## uname'; uname -a
echo '## os'; . /etc/os-release; echo \"\$PRETTY_NAME\"
echo '## lscpu'; lscpu
echo '## free'; free -h
echo '## disks'; lsblk -d -o NAME,MODEL,SIZE,ROTA,TRAN
echo '## governor'; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo unavailable
echo '## boost'; cat /sys/devices/system/cpu/cpufreq/boost 2>/dev/null || echo unavailable
echo '## intel_no_turbo'; cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null || echo unavailable
echo '## numa'; numactl --hardware 2>/dev/null | head -n 20 || lscpu | grep -i numa || true
" >"$f" 2>&1 || log "hardware fingerprint failed"
  fi
}

fingerprint

# TLS / HTTP2 check from the load generator (this machine).
tls_args=(--cacert "$STACK_DIR/ca.crt")
if [[ -f "$STACK_DIR/client.crt" ]]; then
  tls_args+=(--cert "$STACK_DIR/client.crt" --key "$STACK_DIR/client.key")
fi
curl -sv "${tls_args[@]}" "https://$SERVER_IP:$port/healthz" 2>&1 \
  | grep -E 'SSL connection|ALPN:' >"$STACK_DIR/tls-check.txt" || true

# Pre-pull pause image on the node, outside the measured burst.
log "$stack: pre-pulling registry.k8s.io/pause:3.10"
"$kubectl_bin" --kubeconfig "$kc" delete pod prepull-pause --force --grace-period=0 >/dev/null 2>&1 || true
"$kubectl_bin" --kubeconfig "$kc" run prepull-pause --image=registry.k8s.io/pause:3.10 \
  --overrides "{\"spec\":{\"nodeSelector\":{\"kubernetes.io/hostname\":\"$node\"}}}" --restart=Never >/dev/null
"$kubectl_bin" --kubeconfig "$kc" wait --for=condition=Ready pod/prepull-pause --timeout=180s >/dev/null
"$kubectl_bin" --kubeconfig "$kc" delete pod prepull-pause --force --grace-period=0 >/dev/null 2>&1 || true
sleep 5

sample() {
  "$METAL_ROOT/stacks/$stack.sh" sample 2>/dev/null | tail -n1
}

idle_json="$STACK_DIR/idle-samples.jsonl"
: >"$idle_json"
for _ in 1 2 3; do
  s="$(sample || true)"
  [[ -n "$s" ]] && echo "$s" >>"$idle_json"
  sleep 1
done

lb_args=(--stack "$stack" --server "https://$SERVER_IP:$port" --ca "$STACK_DIR/ca.crt" --worker-node "$node" --pods "$PODS")
if [[ -s "$STACK_DIR/client.crt" ]]; then
  lb_args+=(--cert "$STACK_DIR/client.crt" --key "$STACK_DIR/client.key")
fi
if [[ -s "$STACK_DIR/token" ]]; then
  lb_args+=(--token "$(cat "$STACK_DIR/token")")
fi

if [[ "$LOADGEN_MODE" != "local" ]]; then
  die "LOADGEN_MODE=$LOADGEN_MODE is not supported for the full 8-stack matrix: Talos has no shell. Use local."
fi

# loadbench deletes its bench-* namespaces at the end of an iteration and
# returns before those namespaces are gone. On the next iteration
# ensureNamespace treats the 409 from a namespace that is still Terminating
# as success, the namespace then disappears, and reads, writes, watches and
# the pod burst fail with 404 (seen on k3s iteration 2: 14093 errors,
# namespaces "bench-pods" not found). Wait until no bench-* namespace is
# left, and until every bench-* namespace is Active after creation is not
# possible from here, so also require the API to answer /readyz.
bench_namespaces_left() {
  "$kubectl_bin" --kubeconfig "$kc" --request-timeout=10s get namespaces -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null     | grep -c '^bench-' || true
}

wait_bench_namespaces_gone() {
  local deadline=$((SECONDS + ${NAMESPACE_CLEANUP_TIMEOUT_S:-300}))
  local left
  while (( SECONDS < deadline )); do
    left="$(bench_namespaces_left)"
    if [[ "$left" == "0" ]]; then
      return 0
    fi
    sleep 1
  done
  log "$stack: bench-* namespaces still present after waiting: $(bench_namespaces_left)"
  return 1
}

wait_api_ready() {
  local deadline=$((SECONDS + 120))
  while (( SECONDS < deadline )); do
    if [[ "$("$kubectl_bin" --kubeconfig "$kc" --request-timeout=5s get --raw=/readyz 2>/dev/null | tr -d '\r')" == "ok" ]]; then
      return 0
    fi
    sleep 1
  done
  return 1
}

for ((i = 1; i <= ITERATIONS; i++)); do
  if ! wait_bench_namespaces_gone; then
    log "$stack: refusing to start iteration $i while previous bench namespaces are terminating"
    exit 1
  fi
  wait_api_ready || log "$stack: API /readyz not ok before iteration $i"
  log "$stack: loadbench iteration $i/$ITERATIONS"
  load_jsonl="$STACK_DIR/load-samples-iter$i.jsonl"
  : >"$load_jsonl"
  stop_flag="$STACK_DIR/.monitor-stop-$i"
  rm -f "$stop_flag"
  (
    while [[ ! -f "$stop_flag" ]]; do
      s="$(sample || true)"
      [[ -n "$s" ]] && echo "$s" >>"$load_jsonl"
      sleep 0.5
    done
  ) &
  mon_pid=$!
  set +e
  "$METAL_ROOT/vendor/loadbench" "${lb_args[@]}" --out "$STACK_DIR/loadbench-iter$i.json" \
    >"$STACK_DIR/loadbench-iter$i.stdout.json" 2>"$STACK_DIR/loadbench-iter$i.log"
  rc=$?
  set -e
  touch "$stop_flag"
  wait "$mon_pid" || true
  rm -f "$stop_flag"
  if [[ $rc -ne 0 ]]; then
    log "$stack: loadbench iteration $i failed (rc=$rc)"
    cat "$STACK_DIR/loadbench-iter$i.log" >&2 || true
  fi
done

"$METAL_ROOT/stacks/$stack.sh" meta >"$STACK_DIR/meta.json" 2>"$STACK_DIR/meta.err" || log "$stack: meta collection failed"
k8s_ver="$("$kubectl_bin" --kubeconfig "$kc" version -o json 2>/dev/null | jq -r '.serverVersion.gitVersion // empty')"
runtime="$("$kubectl_bin" --kubeconfig "$kc" get node "$node" -o jsonpath='{.status.nodeInfo.containerRuntimeVersion}' 2>/dev/null || true)"

python3 "$METAL_ROOT/lib/summarize_stack.py" "$STACK_DIR" "$stack" "$k8s_ver" "$runtime" "$ITERATIONS"
log "$stack: results written to $STACK_DIR"

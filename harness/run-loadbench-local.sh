#!/usr/bin/env bash
# Run the published loadbench suite ON the bare-metal server against
# https://127.0.0.1:<api-port>, so the WAN round trip is not part of the
# measurement. Resource sampling, namespace-race protection and the summary
# are the same as run-bench.sh (which runs loadbench from the harness host).
#
# Usage: run-loadbench-local.sh --stack NAME --suffix NAME --out DIR
#
# Expects stacks/<stack>.sh bootstrap to have written:
#   DIR/kubeconfig, DIR/ca.crt, DIR/client.crt, DIR/client.key, DIR/api-port
#   DIR/bootstrap.json
# tachyk also writes DIR/token.
#
# TLS: loadbench verifies the server certificate against the host in --server.
# If the API certificate does not carry 127.0.0.1 as a SAN, the target falls
# back to the server's own public IP, which is still delivered locally on the
# host (no WAN hop). The chosen target is recorded in DIR/loadgen-mode.txt.
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

stack=""
suffix="b2"
out=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack) stack="$2"; shift 2 ;;
    --suffix) suffix="$2"; shift 2 ;;
    --out) out="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -n "$stack" && -n "$out" ]] || die "usage: run-loadbench-local.sh --stack NAME --suffix NAME --out DIR"
[[ -x "$METAL_ROOT/stacks/$stack.sh" ]] || die "unknown stack: $stack"
require_cmds jq python3 curl ssh scp openssl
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

fingerprint() {
  local f="$STACK_DIR/hardware.txt"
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
}
fingerprint

# Upload loadbench and credentials to the server.
rdir="/tmp/loadbench-local-$stack"
remote_sudo "$SERVER_IP" "rm -rf '$rdir' && mkdir -p '$rdir' && chown $SSH_USER '$rdir'"
copy_to "$METAL_ROOT/vendor/loadbench" "$SERVER_IP" "$rdir/loadbench"
copy_to "$STACK_DIR/ca.crt" "$SERVER_IP" "$rdir/ca.crt"
remote "$SSH_USER@$SERVER_IP" "chmod 755 '$rdir/loadbench'"
have_client_cert=0
if [[ -s "$STACK_DIR/client.crt" && -s "$STACK_DIR/client.key" ]]; then
  have_client_cert=1
  copy_to "$STACK_DIR/client.crt" "$SERVER_IP" "$rdir/client.crt"
  copy_to "$STACK_DIR/client.key" "$SERVER_IP" "$rdir/client.key"
  remote "$SSH_USER@$SERVER_IP" "chmod 600 '$rdir/client.key'"
fi
token=""
if [[ -s "$STACK_DIR/token" ]]; then
  token="$(cat "$STACK_DIR/token")"
fi

# TLS / HTTP2 check and target selection, performed ON the server.
probe_tls() {
  local host="$1" auth=""
  if [[ $have_client_cert -eq 1 ]]; then
    auth="--cert '$rdir/client.crt' --key '$rdir/client.key'"
  fi
  remote "$SSH_USER@$SERVER_IP" "curl -sv --cacert '$rdir/ca.crt' $auth 'https://$host:$port/healthz' -o /dev/null -w 'HTTP_CODE=%{http_code}\n'" 2>&1 || true
}

target_host="127.0.0.1"
probe_out="$(probe_tls 127.0.0.1)"
printf '%s\n' "$probe_out" >"$STACK_DIR/tls-check.txt"
if ! grep -q 'SSL connection' <<<"$probe_out"; then
  log "$stack: TLS probe to 127.0.0.1:$port on the server failed, trying own public IP $SERVER_IP (still local delivery)"
  target_host="$SERVER_IP"
  probe_out="$(probe_tls "$SERVER_IP")"
  {
    echo "# 127.0.0.1 probe failed; probe against own public IP $SERVER_IP:"
    printf '%s\n' "$probe_out"
  } >>"$STACK_DIR/tls-check.txt"
  grep -q 'SSL connection' <<<"$probe_out" || die "$stack: API TLS probe on the server failed for both 127.0.0.1 and $SERVER_IP"
fi
{
  echo "load_generator=on-server"
  echo "loadbench_target=https://$target_host:$port"
  echo "loadbench_sha256=$(sha256sum "$METAL_ROOT/vendor/loadbench" | awk '{print $1}')"
  echo "wan_rtt_included=no"
} >"$STACK_DIR/loadgen-mode.txt"
log "$stack: loadbench runs on the server against https://$target_host:$port"

# Round-trip sanity measurement from the server to the chosen target.
remote "$SSH_USER@$SERVER_IP" "for i in 1 2 3 4 5; do curl -s -o /dev/null --cacert '$rdir/ca.crt' $( [[ $have_client_cert -eq 1 ]] && echo "--cert '$rdir/client.crt' --key '$rdir/client.key'" ) -w '%{time_total}\n' 'https://$target_host:$port/healthz'; done" \
  >"$STACK_DIR/local-healthz-rtt-s.txt" 2>&1 || true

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

lb_args=(--stack "$stack" --server "https://$target_host:$port" --ca "$rdir/ca.crt" --worker-node "$node" --pods "$PODS")
if [[ $have_client_cert -eq 1 ]]; then
  lb_args+=(--cert "$rdir/client.crt" --key "$rdir/client.key")
fi
if [[ -n "$token" ]]; then
  lb_args+=(--token "$token")
fi
printf -v lb_cmd_args '%q ' "${lb_args[@]}"

bench_namespaces_left() {
  "$kubectl_bin" --kubeconfig "$kc" --request-timeout=10s get namespaces -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -c '^bench-' || true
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

failed=0
for ((i = 1; i <= ITERATIONS; i++)); do
  if ! wait_bench_namespaces_gone; then
    log "$stack: refusing to start iteration $i while previous bench namespaces are terminating"
    exit 1
  fi
  wait_api_ready || log "$stack: API /readyz not ok before iteration $i"
  log "$stack: loadbench (on-server) iteration $i/$ITERATIONS"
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
  remote "$SSH_USER@$SERVER_IP" "cd '$rdir' && ./loadbench $lb_cmd_args --out '$rdir/loadbench-iter$i.json'" \
    >"$STACK_DIR/loadbench-iter$i.stdout.json" 2>"$STACK_DIR/loadbench-iter$i.log"
  rc=$?
  set -e
  touch "$stop_flag"
  wait "$mon_pid" || true
  rm -f "$stop_flag"
  if remote "$SSH_USER@$SERVER_IP" "test -s '$rdir/loadbench-iter$i.json'"; then
    copy_from "$SERVER_IP" "$rdir/loadbench-iter$i.json" "$STACK_DIR/loadbench-iter$i.json" || log "$stack: could not fetch iteration $i result"
  elif [[ -s "$STACK_DIR/loadbench-iter$i.stdout.json" ]] && jq -e . "$STACK_DIR/loadbench-iter$i.stdout.json" >/dev/null 2>&1; then
    cp "$STACK_DIR/loadbench-iter$i.stdout.json" "$STACK_DIR/loadbench-iter$i.json"
  fi
  if [[ $rc -ne 0 ]]; then
    failed=1
    log "$stack: loadbench iteration $i failed (rc=$rc)"
    cat "$STACK_DIR/loadbench-iter$i.log" >&2 || true
  fi
done

remote_sudo "$SERVER_IP" "rm -rf '$rdir'" || true

"$METAL_ROOT/stacks/$stack.sh" meta >"$STACK_DIR/meta.json" 2>"$STACK_DIR/meta.err" || log "$stack: meta collection failed"
k8s_ver="$("$kubectl_bin" --kubeconfig "$kc" version -o json 2>/dev/null | jq -r '.serverVersion.gitVersion // empty')"
runtime="$("$kubectl_bin" --kubeconfig "$kc" get node "$node" -o jsonpath='{.status.nodeInfo.containerRuntimeVersion}' 2>/dev/null || true)"

python3 "$METAL_ROOT/lib/summarize_stack.py" "$STACK_DIR" "$stack" "$k8s_ver" "$runtime" "$ITERATIONS"
log "$stack: results written to $STACK_DIR"
exit "$failed"

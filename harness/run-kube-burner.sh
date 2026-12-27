#!/usr/bin/env bash
# Run the kube-burner node-density and api-density workloads against one
# cluster and summarize kube-burner's own local JSON output.
#
# Usage:
#   run-kube-burner.sh --stack NAME --kubeconfig PATH --out DIR
#       [--iterations N] [--mode remote|local] [--server-ip IP]
#       [--workloads "node-density api-density"] [--ssh-user USER]
#
# Modes:
#   remote  kube-burner runs on this machine and talks to the API server
#           address in the kubeconfig (default).
#   local   kube-burner, kubectl and the workload configs are copied to the
#           target server and kube-burner runs there against 127.0.0.1, so
#           the WAN round trip is not part of the measurement. Requires
#           --server-ip and a server with an SSH shell (not Talos). The
#           kubeconfig is rewritten to https://127.0.0.1:<port> and
#           tls-server-name keeps certificate verification against the
#           original API server host.
set -euo pipefail

METAL_ROOT="$(cd "$(dirname "$0")" && pwd)"
KB_BIN="$METAL_ROOT/vendor/kube-burner"
KB_DIR="$METAL_ROOT/kube-burner"
KUBECTL_BIN="$METAL_ROOT/vendor/kubectl"
SSH_PRIVATE_KEY="${SSH_PRIVATE_KEY:-$METAL_ROOT/ssh/bench-metal}"
NAMESPACE_CLEANUP_TIMEOUT_S="${NAMESPACE_CLEANUP_TIMEOUT_S:-300}"
KB_JOB_TIMEOUT="${KB_JOB_TIMEOUT:-30m}"

log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

stack=""
kubeconfig=""
out=""
iterations=3
mode="remote"
server_ip=""
ssh_user="${SSH_USER:-ubuntu}"
workloads="node-density api-density"

usage() {
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack) stack="$2"; shift 2 ;;
    --kubeconfig) kubeconfig="$2"; shift 2 ;;
    --out) out="$2"; shift 2 ;;
    --iterations) iterations="$2"; shift 2 ;;
    --mode) mode="$2"; shift 2 ;;
    --server-ip) server_ip="$2"; shift 2 ;;
    --ssh-user) ssh_user="$2"; shift 2 ;;
    --workloads) workloads="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

if [[ -z "$stack" || -z "$kubeconfig" || -z "$out" ]]; then
  usage >&2
  exit 1
fi
[[ -f "$kubeconfig" ]] || die "kubeconfig not found: $kubeconfig"
[[ "$iterations" =~ ^[1-9][0-9]*$ ]] || die "--iterations must be a positive integer"
[[ "$mode" == "remote" || "$mode" == "local" ]] || die "--mode must be remote or local"
for w in $workloads; do
  [[ -f "$KB_DIR/$w.yml" ]] || die "unknown workload: $w"
done
[[ -x "$KB_BIN" ]] || die "missing $KB_BIN"
[[ -x "$KUBECTL_BIN" ]] || die "missing $KUBECTL_BIN"
command -v python3 >/dev/null 2>&1 || die "missing required command: python3"

kubeconfig="$(cd "$(dirname "$kubeconfig")" && pwd)/$(basename "$kubeconfig")"
mkdir -p "$out"
out="$(cd "$out" && pwd)"

ssh_opts=(-i "$SSH_PRIVATE_KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 -o BatchMode=yes)

# ---------------------------------------------------------------- local mode
# Copy everything to the server and re-run this script there in remote mode
# against a kubeconfig whose server address is https://127.0.0.1:<port>.
if [[ "$mode" == "local" ]]; then
  [[ -n "$server_ip" ]] || die "--mode local requires --server-ip"
  command -v ssh >/dev/null 2>&1 || die "ssh is required for --mode local"
  command -v scp >/dev/null 2>&1 || die "scp is required for --mode local"
  remote_dir="/tmp/kube-burner-$stack-$$"
  local_kc="$out/kubeconfig.localhost"
  python3 - "$kubeconfig" "$local_kc" <<'PY'
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
lines = open(src, encoding="utf-8").read().splitlines()
result = []
for line in lines:
    m = re.match(r"^(\s*)server:\s*(\S+)\s*$", line)
    if m:
        indent, url = m.group(1), m.group(2)
        pm = re.match(r"^https://(\[[^\]]+\]|[^:/]+)(?::(\d+))?/?$", url)
        if not pm:
            sys.exit("unsupported server URL in kubeconfig: %s" % url)
        host, port = pm.group(1), pm.group(2) or "443"
        result.append("%sserver: https://127.0.0.1:%s" % (indent, port))
        result.append("%stls-server-name: %s" % (indent, host.strip("[]")))
        continue
    result.append(line)
open(dst, "w", encoding="utf-8").write("\n".join(result) + "\n")
PY
  log "$stack: copying kube-burner to $server_ip:$remote_dir"
  ssh "${ssh_opts[@]}" "$ssh_user@$server_ip" \
    "rm -rf '$remote_dir' && mkdir -p '$remote_dir/vendor' '$remote_dir/kube-burner' '$remote_dir/out'" \
    || die "cannot open $remote_dir on $server_ip (no SSH shell?)"
  scp -q "${ssh_opts[@]}" "$KB_BIN" "$KUBECTL_BIN" "$ssh_user@$server_ip:$remote_dir/vendor/"
  scp -q -r "${ssh_opts[@]}" "$KB_DIR/." "$ssh_user@$server_ip:$remote_dir/kube-burner/"
  scp -q "${ssh_opts[@]}" "$METAL_ROOT/run-kube-burner.sh" "$ssh_user@$server_ip:$remote_dir/"
  scp -q "${ssh_opts[@]}" "$local_kc" "$ssh_user@$server_ip:$remote_dir/kubeconfig"
  set +e
  ssh "${ssh_opts[@]}" "$ssh_user@$server_ip" \
    "cd '$remote_dir' && chmod +x run-kube-burner.sh vendor/kube-burner vendor/kubectl && ./run-kube-burner.sh --stack '$stack' --kubeconfig kubeconfig --out out --iterations '$iterations' --mode remote --workloads '$workloads'"
  rc=$?
  set -e
  log "$stack: fetching results from $server_ip"
  scp -q -r "${ssh_opts[@]}" "$ssh_user@$server_ip:$remote_dir/out/." "$out/" || die "could not fetch results from $server_ip"
  ssh "${ssh_opts[@]}" "$ssh_user@$server_ip" "rm -rf '$remote_dir'" || log "$stack: could not remove $remote_dir on $server_ip"
  if [[ -f "$out/kube-burner-summary.json" ]]; then
    python3 - "$out/kube-burner-summary.json" <<'PY'
import json
import sys

p = sys.argv[1]
with open(p, encoding="utf-8") as fh:
    data = json.load(fh)
data["mode"] = "local"
with open(p, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
    fh.write("\n")
PY
    sed -i 's/^- load generator mode: remote$/- load generator mode: local/' "$out/kube-burner-summary.md" || true
  fi
  exit "$rc"
fi

# --------------------------------------------------------------- remote mode
kc="$kubeconfig"
k() { "$KUBECTL_BIN" --kubeconfig "$kc" "$@"; }

kb_namespaces_left() {
  k --request-timeout=10s get namespaces -o json 2>/dev/null | python3 -c '
import json
import sys

try:
    items = json.load(sys.stdin).get("items", [])
except ValueError:
    print("unknown")
    sys.exit(0)
n = 0
for ns in items:
    name = ns["metadata"]["name"]
    labels = ns["metadata"].get("labels") or {}
    if name.startswith("kb-") or "kube-burner.io/job" in labels:
        n += 1
print(n)
'
}

wait_kb_namespaces_gone() {
  local deadline=$((SECONDS + NAMESPACE_CLEANUP_TIMEOUT_S)) left
  while (( SECONDS < deadline )); do
    left="$(kb_namespaces_left)"
    [[ "$left" == "0" ]] && return 0
    sleep 1
  done
  log "$stack: kube-burner namespaces still present after ${NAMESPACE_CLEANUP_TIMEOUT_S}s: $(kb_namespaces_left)"
  return 1
}

wait_api_ready() {
  local deadline=$((SECONDS + 120))
  while (( SECONDS < deadline )); do
    if [[ "$(k --request-timeout=5s get --raw=/readyz 2>/dev/null | tr -d '\r')" == "ok" ]]; then
      return 0
    fi
    sleep 1
  done
  return 1
}

prepull_pause() {
  local node
  node="$(k get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
  log "$stack: pre-pulling registry.k8s.io/pause:3.10"
  k delete pod kb-prepull-pause -n default --force --grace-period=0 >/dev/null 2>&1 || true
  if [[ -n "$node" ]]; then
    k run kb-prepull-pause -n default --image=registry.k8s.io/pause:3.10 --restart=Never \
      --overrides "{\"spec\":{\"nodeSelector\":{\"kubernetes.io/hostname\":\"$node\"}}}" >/dev/null 2>&1 || true
  else
    k run kb-prepull-pause -n default --image=registry.k8s.io/pause:3.10 --restart=Never >/dev/null 2>&1 || true
  fi
  k wait --for=condition=Ready pod/kb-prepull-pause -n default --timeout=180s >/dev/null 2>&1 \
    || log "$stack: pause image pre-pull did not become ready within 180s"
  k delete pod kb-prepull-pause -n default --force --grace-period=0 >/dev/null 2>&1 || true
}

kb_version="$("$KB_BIN" version 2>/dev/null | awk '/^Version:/ {print $2}')"
failed=0

for workload in $workloads; do
  if [[ "$workload" == "node-density" ]]; then
    prepull_pause
  fi
  for ((i = 1; i <= iterations; i++)); do
    iter_dir="$out/$workload/iter$i"
    rm -rf "$iter_dir"
    mkdir -p "$iter_dir"
    cp "$KB_DIR/$workload.yml" "$iter_dir/"
    cp -r "$KB_DIR/templates" "$iter_dir/"
    if ! wait_kb_namespaces_gone; then
      log "$stack: refusing to start $workload iteration $i while kube-burner namespaces are terminating"
      printf '{"exitCode": 125, "wallSeconds": null}\n' >"$iter_dir/status.json"
      failed=1
      break
    fi
    wait_api_ready || log "$stack: API /readyz not ok before $workload iteration $i"
    log "$stack: kube-burner $workload iteration $i/$iterations"
    start_ns="$(date +%s%N)"
    set +e
    (cd "$iter_dir" && "$KB_BIN" init -c "$workload.yml" --kubeconfig "$kc" \
      --timeout "$KB_JOB_TIMEOUT" --uuid "$stack-$workload-$i") \
      >"$iter_dir/kube-burner.log" 2>&1
    rc=$?
    set -e
    end_ns="$(date +%s%N)"
    wall="$(python3 -c "print(round(($end_ns - $start_ns) / 1e9, 2))")"
    printf '{"exitCode": %d, "wallSeconds": %s}\n' "$rc" "$wall" >"$iter_dir/status.json"
    if [[ $rc -ne 0 ]]; then
      failed=1
      log "$stack: kube-burner $workload iteration $i failed (rc=$rc)"
      tail -n 20 "$iter_dir/kube-burner.log" >&2 || true
    fi
  done
  wait_kb_namespaces_gone || log "$stack: kube-burner namespaces left after $workload"
done

python3 "$KB_DIR/summarize.py" "$out" "$stack" "$mode" "$kb_version"
log "$stack: kube-burner summary written to $out/kube-burner-summary.json"
exit "$failed"

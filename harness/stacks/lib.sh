#!/usr/bin/env bash
# Helpers shared by the stack scripts. Each stack script is called as:
#   stacks/<stack>.sh prepare     install packages/binaries, do not start the cluster
#   stacks/<stack>.sh bootstrap   start the cluster, wait for Ready, write access files
#   stacks/<stack>.sh sample      print one JSON sample of control-plane RSS/CPU
#   stacks/<stack>.sh meta        print JSON metadata (versions, datastore, CNI)
#
# Required environment: SERVER_IP, STACK_DIR (local output dir for this stack),
# SSH_PRIVATE_KEY, SSH_USER. NODE_NAME is the Kubernetes node name used for the
# pod burst (the single bare-metal node).

source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
load_config

: "${SERVER_IP:?SERVER_IP is required}"
: "${STACK_DIR:?STACK_DIR is required}"
mkdir -p "$STACK_DIR"

now_ms() { date +%s%3N; }

# Seconds with millisecond precision between two epoch-ms values.
elapsed_s() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.3f", (b - a) / 1000 }'
}

# Upload a local file and install it as root at the given remote path.
put_root() {
  local src="$1" dst="$2"
  copy_to "$src" "$SERVER_IP" "/tmp/$(basename "$dst").upload"
  remote_sudo "$SERVER_IP" "install -D -m 0755 /tmp/$(basename "$dst").upload $dst"
}

node_name() {
  remote "$SSH_USER@$SERVER_IP" hostname | tr -d '\r' | tr '[:upper:]' '[:lower:]'
}

# Wait until the Kubernetes API answers /readyz with "ok" through an
# authenticated admin kubeconfig on the server.
#
# The client binary differs per distribution: k3s ships "k3s kubectl", RKE2
# ships /var/lib/rancher/rke2/bin/kubectl, k0s ships "k0s kubectl" and no
# standalone kubectl. k0s also runs kube-apiserver with
# --anonymous-auth=false, so an unauthenticated probe only ever gets 401.
# Try every known client with the admin kubeconfig and require the body "ok".
# Bounded by a wall-clock timeout (API_HEALTH_TIMEOUT_S, default 600 s).
api_health_probe() {
  local kc="$1"
  remote_sudo "$SERVER_IP" "
    kc='$kc'
    [ -s \"\$kc\" ] || exit 1
    for c in 'kubectl' 'k0s kubectl' 'k3s kubectl' '/var/lib/rancher/rke2/bin/kubectl' 'rke2 kubectl' 'microk8s kubectl'; do
      if KUBECONFIG=\"\$kc\" timeout 10 \$c get --raw=/readyz --request-timeout=5s 2>/dev/null; then
        exit 0
      fi
    done
    exit 1
  " 2>/dev/null | tr -d '\r'
}

wait_api_health() {
  local kc="$1" timeout_s="${API_HEALTH_TIMEOUT_S:-600}"
  local deadline=$((SECONDS + timeout_s))
  while (( SECONDS < deadline )); do
    if [[ "$(api_health_probe "$kc" || true)" == "ok" ]]; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

# Wait until N nodes are Ready, using kubectl on the harness host.
wait_nodes_ready() {
  local want="$1" i got
  local deadline=$((SECONDS + ${NODES_READY_TIMEOUT_S:-600}))
  for ((i = 0; i < 1200; i++)); do
    (( SECONDS < deadline )) || break
    got="$(timeout 15 "$METAL_ROOT/vendor/kubectl" --kubeconfig "$STACK_DIR/kubeconfig" --request-timeout=5s get nodes --no-headers 2>/dev/null | awk '$2 == "Ready" { c++ } END { print c + 0 }')"
    if [[ "$got" -ge "$want" ]]; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

# Extract CA, client cert and client key from a kubeconfig into STACK_DIR.
# usage: split_kubeconfig <kubeconfig text file> <port>
split_kubeconfig() {
  local kc="$1" port="$2" host="$SERVER_IP"
  sed -E "s#server: https://[^[:space:]]+#server: https://${host}:${port}#" "$kc" >"$STACK_DIR/kubeconfig"
  local field
  for field in certificate-authority-data client-certificate-data client-key-data; do
    local out
    case "$field" in
      certificate-authority-data) out=ca.crt ;;
      client-certificate-data) out=client.crt ;;
      client-key-data) out=client.key ;;
    esac
    awk -v k="$field:" '$1 == k { print $2; exit }' "$kc" | base64 -d >"$STACK_DIR/$out"
    [[ -s "$STACK_DIR/$out" ]] || die "kubeconfig is missing $field"
  done
  chmod 600 "$STACK_DIR/client.key"
  echo "$port" >"$STACK_DIR/api-port"
}

write_bootstrap() {
  jq -n --argjson api "$1" --argjson nodes "$2" --arg note "${3:-}" \
    '{api_healthy_s: $api, nodes_ready_s: $nodes} + (if $note == "" then {} else {note: $note} end)' \
    >"$STACK_DIR/bootstrap.json"
}

# Control-plane process sampler for Linux distributions.
# usage: sample_linux "name1 name2 ..."
sample_linux() {
  local targets="$1"
  if ! remote "$SSH_USER@$SERVER_IP" "test -x /tmp/sample_linux.py" >/dev/null 2>&1; then
    copy_to "$METAL_ROOT/stacks/sample_linux.py" "$SERVER_IP" /tmp/sample_linux.py
    remote "$SSH_USER@$SERVER_IP" "chmod 755 /tmp/sample_linux.py"
  fi
  # shellcheck disable=SC2086
  remote_sudo "$SERVER_IP" "python3 /tmp/sample_linux.py $targets"
}

base_packages() {
  remote_sudo "$SERVER_IP" "export DEBIAN_FRONTEND=noninteractive; apt-get update -qq && apt-get install -y -qq curl ca-certificates jq python3 >/dev/null"
}

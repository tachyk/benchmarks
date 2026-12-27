#!/usr/bin/env bash
# k3d (k3s in Docker) single-node dev cluster exposed on SERVER_IP:6443.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

K3D_VERSION="${K3D_VERSION:-v5.9.0}"
K3D_CLUSTER_NAME="${K3D_CLUSTER_NAME:-bench}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq docker.io >/dev/null
systemctl enable --now docker
curl -fsSL 'https://github.com/k3d-io/k3d/releases/download/$K3D_VERSION/k3d-linux-amd64' -o /usr/local/bin/k3d
chmod 0755 /usr/local/bin/k3d
"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "k3d cluster create '$K3D_CLUSTER_NAME'       --api-port 0.0.0.0:6443       --k3s-arg '--tls-san=$SERVER_IP@server:*'       --wait       --timeout 5m >/var/log/k3d-bootstrap.log 2>&1"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "k3d kubeconfig get '$K3D_CLUSTER_NAME'" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "k3d node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "k3d cluster create --wait (k3s in Docker)"
    ;;
  sample)
    sample_linux "k3s-server"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "k3d version | tr '
' ' '" | tr -d '')"
    jq -n --arg v "$ver"       '{stack: "k3d", category: "dev", distro_version: $v, datastore: "SQLite (embedded via Kine in k3s container)", cni: "Flannel (k3s embedded default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "k3d cluster delete '$K3D_CLUSTER_NAME' >/dev/null 2>&1 || true"
    ;;
  *) die "usage: k3d.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

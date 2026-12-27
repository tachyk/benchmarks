#!/usr/bin/env bash
# Minikube single-node dev cluster (Docker driver) exposed on SERVER_IP:6443.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

MINIKUBE_VERSION="${MINIKUBE_VERSION:-v1.39.0}"
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-bench}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq docker.io conntrack >/dev/null
systemctl enable --now docker
curl -fsSL 'https://github.com/kubernetes/minikube/releases/download/$MINIKUBE_VERSION/minikube-linux-amd64' -o /usr/local/bin/minikube
chmod 0755 /usr/local/bin/minikube
"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "minikube start       --profile='$MINIKUBE_PROFILE'       --driver=docker       --force       --cpus=max       --memory=max       --listen-address=0.0.0.0       --apiserver-port=6443       --ports=6443:6443       --apiserver-ips='$SERVER_IP'       --wait=all       --wait-timeout=5m >/var/log/minikube-bootstrap.log 2>&1"
    t_api="$(now_ms)"
    # Flatten embeds CA/client certs as inline base64 *-data for split_kubeconfig.
    remote_sudo "$SERVER_IP" "minikube --profile='$MINIKUBE_PROFILE' kubectl -- config view --flatten --raw" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "Minikube node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "minikube start --driver=docker --wait=all"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "minikube version --short" | tr -d '')"
    jq -n --arg v "$ver"       '{stack: "minikube", category: "dev", distro_version: ("Minikube " + $v), datastore: "etcd (kubeadm inside minikube Docker container)", cni: "kindnet (Minikube Docker default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "minikube delete --profile='$MINIKUBE_PROFILE' >/dev/null 2>&1 || true"
    ;;
  *) die "usage: minikube.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

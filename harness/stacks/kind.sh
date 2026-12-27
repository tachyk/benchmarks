#!/usr/bin/env bash
# Kind (Kubernetes IN Docker) single-node dev cluster exposed on SERVER_IP:6443.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

KIND_VERSION="${KIND_VERSION:-v0.33.0}"
KIND_CLUSTER_NAME="${KIND_CLUSTER_NAME:-bench}"

case "$action" in
  prepare)
    base_packages
    prep_script="$STACK_DIR/kind-prepare.sh"
    cat >"$prep_script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq docker.io >/dev/null
systemctl enable --now docker
curl -fsSL "https://github.com/kubernetes-sigs/kind/releases/download/${KIND_VERSION}/kind-linux-amd64" -o /usr/local/bin/kind
chmod 0755 /usr/local/bin/kind
kind_img="\$(kind version | grep -oE 'kindest/node:[^ )]+' || true)"
if [[ -n "\$kind_img" ]]; then
  docker pull "\$kind_img" >/dev/null 2>&1 || true
fi
EOF
    copy_to "$prep_script" "$SERVER_IP" /tmp/kind-prepare.sh
    remote_sudo "$SERVER_IP" "bash /tmp/kind-prepare.sh"
    ;;
  bootstrap)
    cfg="$STACK_DIR/kind-config.yaml"
    cat >"$cfg" <<EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
networking:
  apiServerAddress: "0.0.0.0"
  apiServerPort: 6443
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: ClusterConfiguration
        apiServer:
          certSANs:
            - "$SERVER_IP"
            - "127.0.0.1"
            - "localhost"
EOF
    copy_to "$cfg" "$SERVER_IP" /tmp/kind-config.yaml
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "kind create cluster --name '$KIND_CLUSTER_NAME' --config /tmp/kind-config.yaml --wait 5m >/var/log/kind-bootstrap.log 2>&1"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "kind get kubeconfig --name '$KIND_CLUSTER_NAME'" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "Kind node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "kind create cluster --wait 5m (Docker)"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "kind version" | tr -d '\r')"
    jq -n --arg v "$ver" \
      '{stack: "kind", category: "dev", distro_version: $v, datastore: "etcd (static pod inside kind Docker container)", cni: "kindnet (Kind default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "kind delete cluster --name '$KIND_CLUSTER_NAME' >/dev/null 2>&1 || true"
    ;;
  *) die "usage: kind.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

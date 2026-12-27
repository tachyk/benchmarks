#!/usr/bin/env bash
# KubeKey (KubeSphere) single-node bare-metal Kubernetes deployment (v4.x).
# Default datastore: etcd; default CNI: Calico; runtime: containerd.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

KUBEKEY_VERSION="${KUBEKEY_VERSION:-v4.0.10}"
KUBEKEY_K8S_VERSION="${KUBEKEY_K8S_VERSION:-v1.37.0}"

case "$action" in
  prepare)
    base_packages
    prep_script="$STACK_DIR/kubekey-prepare.sh"
    cat >"$prep_script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq socat conntrack ebtables ipset openssl tar >/dev/null
rm -rf /opt/kubekey
mkdir -p /opt/kubekey
curl -fsSL "https://github.com/kubesphere/kubekey/releases/download/${KUBEKEY_VERSION}/kubekey-${KUBEKEY_VERSION}-linux-amd64.tar.gz" \
  | tar -xz -C /opt/kubekey
install -m 0755 /opt/kubekey/kk /usr/local/bin/kk

cat >/opt/kubekey/inventory.yaml <<INV
apiVersion: kubekey.kubesphere.io/v1
kind: Inventory
metadata:
  name: bench
spec:
  hosts:
    localhost:
      connector:
        type: local
      internal_ipv4: ${SERVER_IP}
  groups:
    k8s_cluster:
      groups:
        - kube_control_plane
        - kube_worker
    kube_control_plane:
      hosts:
        - localhost
    kube_worker:
      hosts:
        - localhost
    etcd:
      hosts:
        - localhost
INV

cd /opt/kubekey
kk create config --with-kubernetes "${KUBEKEY_K8S_VERSION}" -o /opt/kubekey >/var/log/kubekey-prepare.log 2>&1
cfg_file="/opt/kubekey/config-${KUBEKEY_K8S_VERSION}.yaml"
if [[ ! -f "\$cfg_file" ]]; then
  cfg_file="\$(find /opt/kubekey -maxdepth 1 -name 'config-*.yaml' | head -n1)"
fi
cp "\$cfg_file" /opt/kubekey/config.yaml
python3 - /opt/kubekey/config.yaml "${SERVER_IP}" <<'PY'
import sys
path, ip = sys.argv[1], sys.argv[2]
text = open(path).read()
if ip not in text:
    if "cert_sans:" in text:
        text = text.replace("cert_sans:", f"cert_sans:\n    - {ip}\n    - 127.0.0.1", 1)
    else:
        text += f"\nkubernetes:\n  cert_sans:\n    - {ip}\n    - 127.0.0.1\n"
    open(path, "w").write(text)
PY
EOF
    copy_to "$prep_script" "$SERVER_IP" /tmp/kubekey-prepare.sh
    remote_sudo "$SERVER_IP" "bash /tmp/kubekey-prepare.sh"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "cd /opt/kubekey && kk create cluster -i /opt/kubekey/inventory.yaml -c /opt/kubekey/config.yaml >/var/log/kubekey-bootstrap.log 2>&1" \
      || { remote_sudo "$SERVER_IP" "tail -n 50 /var/log/kubekey-bootstrap.log" >&2 || true; die "kubekey create cluster failed"; }
    wait_api_health /etc/kubernetes/admin.conf || die "kubekey API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/kubernetes/admin.conf" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    "$METAL_ROOT/vendor/kubectl" --kubeconfig "$STACK_DIR/kubeconfig" taint nodes --all node-role.kubernetes.io/control-plane- >/dev/null 2>&1 || true
    wait_nodes_ready 1 || die "kubekey node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "kk create cluster (includes containerd, etcd, kubeadm, Calico)"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "kk version 2>/dev/null | head -n1 || echo '$KUBEKEY_VERSION'" | tr -d '\r')"
    jq -n --arg v "$ver" --arg kv "$KUBEKEY_K8S_VERSION" \
      '{stack: "kubekey", category: "production", distro_version: ("KubeKey " + $v + " (KubeSphere)"), requested_k8s_version: $kv, datastore: "etcd (KubeKey default)", cni: "Calico (KubeKey default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "cd /opt/kubekey && kk delete cluster -i /opt/kubekey/inventory.yaml -c /opt/kubekey/config.yaml --all --with-data >/dev/null 2>&1 || true"
    ;;
  *) die "usage: kubekey.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

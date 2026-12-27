#!/usr/bin/env bash
# KubeEdge (cloudcore + edgecore) on a single bare-metal node.
#
# Single-node co-location design:
#   KubeEdge extends a Kubernetes control plane (kubeadm + Flannel) with
#   cloudcore (cloud side) and edgecore (edge node agent). Because kubelet
#   manages the control-plane static pods on port 10250, edgecore is started on
#   the same host with:
#     - hostnameOverride = "00-edge-<hostname>" (lexicographically first so
#       run-bench.sh selects the KubeEdge edge node as items[0] for pod bursts)
#     - tailoredKubeletConfig.port = 10350 and healthzPort = 10348 to avoid
#       colliding with host kubelet on 10250/10248
#   The kubeadm control-plane node stays tainted NoSchedule so every benchmark
#   pod schedules through cloudcore -> edgecore.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

KUBEEDGE_VERSION="${KUBEEDGE_VERSION:-1.23.1}"
KUBEEDGE_K8S_MINOR="${KUBEEDGE_K8S_MINOR:-v1.34}"
KUBEEDGE_K8S_VERSION="${KUBEEDGE_K8S_VERSION:-v1.34.2}"

case "$action" in
  prepare)
    prep_script="$STACK_DIR/kubeedge-prepare.sh"
    cat >"$prep_script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
swapoff -a || true
modprobe overlay || true
modprobe br_netfilter || true
cat >/etc/sysctl.d/99-k8s.conf <<SYSCTL
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
SYSCTL
sysctl --system >/dev/null 2>&1 || true
apt-get update -qq
apt-get install -y -qq apt-transport-https ca-certificates curl gpg containerd jq python3 conntrack >/dev/null
mkdir -p /etc/containerd /etc/apt/keyrings
containerd config default >/etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/g' /etc/containerd/config.toml
sed -i 's|sandbox_image = ".*"|sandbox_image = "registry.k8s.io/pause:3.10"|g' /etc/containerd/config.toml
systemctl restart containerd
systemctl enable containerd >/dev/null 2>&1

curl -fsSL "https://pkgs.k8s.io/core:/stable:/${KUBEEDGE_K8S_MINOR}/deb/Release.key" | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${KUBEEDGE_K8S_MINOR}/deb/ /" >/etc/apt/sources.list.d/kubernetes.list
apt-get update -qq
apt-get install -y -qq kubelet kubeadm kubectl >/dev/null
kubeadm config images pull --kubernetes-version="${KUBEEDGE_K8S_VERSION}" >/dev/null 2>&1
ctr -n k8s.io images pull registry.k8s.io/pause:3.10 >/dev/null 2>&1
curl -fsSL https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml -o /root/kube-flannel.yml

curl -fsSL "https://github.com/kubeedge/kubeedge/releases/download/v${KUBEEDGE_VERSION}/keadm-v${KUBEEDGE_VERSION}-linux-amd64.tar.gz" \
  | tar -xz -C /tmp
install -m 0755 "/tmp/keadm-v${KUBEEDGE_VERSION}-linux-amd64/keadm/keadm" /usr/local/bin/keadm
rm -rf "/tmp/keadm-v${KUBEEDGE_VERSION}-linux-amd64"
EOF
    copy_to "$prep_script" "$SERVER_IP" /tmp/kubeedge-prepare.sh
    remote_sudo "$SERVER_IP" "bash /tmp/kubeedge-prepare.sh"
    ;;
  bootstrap)
    host="$(node_name)"
    edge_node="00-edge-$host"
    join_script="$STACK_DIR/kubeedge-join.sh"
    cat >"$join_script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
kubectl --kubeconfig /etc/kubernetes/admin.conf -n kubeedge rollout status deployment/cloudcore --timeout=300s >/dev/null
token="\$(keadm gettoken --kube-config=/etc/kubernetes/admin.conf | tr -d '\r')"
keadm join --cloudcore-ipport="${SERVER_IP}:10000" --kubeedge-version="${KUBEEDGE_VERSION}" --token="\$token" --edgenode-name="${edge_node}" --cgroupdriver=systemd --remote-runtime-endpoint=unix:///run/containerd/containerd.sock >/var/log/kubeedge-edgecore.log 2>&1 || true
python3 - /etc/kubeedge/config/edgecore.yaml <<'PY'
import re, sys
path = sys.argv[1]
txt = open(path).read()
txt = re.sub(r'(?m)^(\s*port:\s*)10250\b', r'\g<1>10350', txt)
txt = re.sub(r'(?m)^(\s*healthzPort:\s*)10248\b', r'\g<1>10348', txt)
if 'port: 10350' not in txt and 'tailoredKubeletConfig:' in txt:
    txt = txt.replace('tailoredKubeletConfig:', 'tailoredKubeletConfig:\n      port: 10350\n      healthzPort: 10348', 1)
open(path, 'w').write(txt)
PY
systemctl restart edgecore
EOF
    copy_to "$join_script" "$SERVER_IP" /tmp/kubeedge-join.sh

    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "set -euo pipefail
kubeadm init --kubernetes-version='$KUBEEDGE_K8S_VERSION' --pod-network-cidr=10.244.0.0/16 --apiserver-advertise-address='$SERVER_IP' --apiserver-cert-extra-sans='$SERVER_IP,127.0.0.1' >/var/log/kubeedge-kubeadm.log 2>&1
mkdir -p /root/.kube
cp /etc/kubernetes/admin.conf /root/.kube/config
kubectl --kubeconfig /etc/kubernetes/admin.conf apply -f /root/kube-flannel.yml >/dev/null
keadm init --advertise-address='$SERVER_IP' --kubeedge-version='$KUBEEDGE_VERSION' --kube-config=/etc/kubernetes/admin.conf >/var/log/kubeedge-cloudcore.log 2>&1
"
    wait_api_health /etc/kubernetes/admin.conf || die "KubeEdge control-plane API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/kubernetes/admin.conf" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443

    remote_sudo "$SERVER_IP" "bash /tmp/kubeedge-join.sh"
    wait_nodes_ready 2 || die "KubeEdge cloud + edge nodes did not both become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "kubeadm + cloudcore + co-located edgecore ($edge_node)"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler cloudcore edgecore"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "keadm version 2>/dev/null | head -n1 || echo 'v$KUBEEDGE_VERSION'" | tr -d '\r')"
    jq -n --arg v "$ver" \
      '{stack: "kubeedge", category: "edge", distro_version: ("KubeEdge " + $v), datastore: "etcd (kubeadm control plane) + SQLite (edgecore metamgr)", cni: "Flannel (host CNI)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "keadm reset --force >/dev/null 2>&1 || true; kubeadm reset -f >/dev/null 2>&1 || true"
    ;;
  *) die "usage: kubeedge.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

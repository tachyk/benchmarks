#!/usr/bin/env bash
# Vanilla Kubernetes via kubeadm (etcd static pod, Flannel).
# Single node: the control-plane taint is removed so the 80-pod burst can land.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    remote_sudo "$SERVER_IP" "set -euo pipefail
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
sed -i 's|sandbox_image = \".*\"|sandbox_image = \"registry.k8s.io/pause:3.10\"|g' /etc/containerd/config.toml
systemctl restart containerd
systemctl enable containerd >/dev/null 2>&1
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.38/deb/Release.key | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.38/deb/ /' >/etc/apt/sources.list.d/kubernetes.list
apt-get update -qq
apt-get install -y -qq kubelet kubeadm kubectl >/dev/null
kubeadm config images pull --kubernetes-version=$KUBEADM_VERSION >/dev/null 2>&1
ctr -n k8s.io images pull registry.k8s.io/pause:3.10 >/dev/null 2>&1
curl -fsSL https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml -o /root/kube-flannel.yml
"
    ;;
  bootstrap)
    ip_pub="$(remote_sudo "$SERVER_IP" "curl -4 -s --max-time 5 https://api.ipify.org || hostname -I | awk '{print \$1}'" | tr -d '\r')"
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "kubeadm init --kubernetes-version=$KUBEADM_VERSION --pod-network-cidr=10.244.0.0/16 --apiserver-advertise-address=$ip_pub --apiserver-cert-extra-sans=$ip_pub,127.0.0.1 >/tmp/kubeadm_init.log 2>&1 && mkdir -p /root/.kube && cp /etc/kubernetes/admin.conf /root/.kube/config && kubectl --kubeconfig /etc/kubernetes/admin.conf apply -f /root/kube-flannel.yml >/dev/null && kubectl --kubeconfig /etc/kubernetes/admin.conf taint nodes --all node-role.kubernetes.io/control-plane- >/dev/null || { tail -n 40 /tmp/kubeadm_init.log; exit 1; }"
    wait_api_health /etc/kubernetes/admin.conf || die "kubeadm API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/kubernetes/admin.conf" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "kubeadm node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "includes Flannel apply and control-plane untaint"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "kubeadm version -o short" | tr -d '\r')"
    ctd="$(remote_sudo "$SERVER_IP" "containerd --version" | tr -d '\r')"
    jq -n --arg v "$ver" --arg c "$ctd" '{stack: "kubeadm", distro_version: ("Vanilla Kubernetes " + $v + " (kubeadm)"), containerd: $c, datastore: "etcd (static pod, local disk)", cni: "Flannel (latest)", api_port: 6443}'
    ;;
  *) die "usage: kubeadm.sh prepare|bootstrap|sample|meta" ;;
esac

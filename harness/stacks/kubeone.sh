#!/usr/bin/env bash
# Kubermatic KubeOne v1.15.2 installing Kubernetes with kubeadm on one static host.
# As in the published run, kubeone apply installs OS packages, containerd,
# kubeadm, etcd and Canal, so the bootstrap timer includes package installation.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"
K1_DIR="$STACK_DIR/kubeone-run"

case "$action" in
  prepare)
    base_packages
    # KubeOne connects over SSH as root. Allow root login with the harness key.
    remote_sudo "$SERVER_IP" "install -d -m 700 /root/.ssh && cat /home/$SSH_USER/.ssh/authorized_keys >/root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && sed -i 's/^#\\?PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config && systemctl reload ssh || systemctl reload sshd"
    mkdir -p "$K1_DIR"
    host="$(node_name)"
    cat >"$K1_DIR/kubeone.yaml" <<EOF
apiVersion: kubeone.k8c.io/v1beta2
kind: KubeOneCluster
name: bench-metal-kubeone
versions:
  kubernetes: "$KUBEONE_K8S_VERSION"
cloudProvider:
  none: {}
clusterNetwork:
  cni:
    canal: {}
apiEndpoint:
  host: "$SERVER_IP"
  port: 6443
controlPlane:
  hosts:
    - publicAddress: "$SERVER_IP"
      privateAddress: "$SERVER_IP"
      hostname: "$host"
      sshUsername: "root"
      sshPrivateKeyFile: "$SSH_PRIVATE_KEY"
      taints: []
machineController:
  deploy: false
EOF
    ;;
  bootstrap)
    t0="$(now_ms)"
    if ! "$METAL_ROOT/vendor/kubeone" apply -m "$K1_DIR/kubeone.yaml" -y >"$STACK_DIR/kubeone-apply.log" 2>&1; then
      tail -n 40 "$STACK_DIR/kubeone-apply.log" >&2
      die "kubeone apply failed"
    fi
    t_api="$(now_ms)"
    (cd "$K1_DIR" && "$METAL_ROOT/vendor/kubeone" kubeconfig -m kubeone.yaml >"$STACK_DIR/kubeconfig.raw")
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    # Make sure the single control-plane node accepts workloads.
    "$METAL_ROOT/vendor/kubectl" --kubeconfig "$STACK_DIR/kubeconfig" taint nodes --all node-role.kubernetes.io/control-plane- >/dev/null 2>&1 || true
    wait_nodes_ready 1 || die "KubeOne node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "kubeone apply includes package install, kubeadm init and Canal"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$("$METAL_ROOT/vendor/kubeone" version | jq -r '.kubeone.gitVersion')"
    jq -n --arg v "$ver" '{stack: "kubeone", distro_version: ("Kubermatic KubeOne " + $v), datastore: "etcd (kubeadm static pod, local disk)", cni: "Canal (Calico + Flannel, KubeOne default)", api_port: 6443}'
    ;;
  *) die "usage: kubeone.sh prepare|bootstrap|sample|meta" ;;
esac

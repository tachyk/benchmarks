#!/usr/bin/env bash
# RKE2 single-node server (etcd, Canal).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "curl -sfL https://get.rke2.io | INSTALL_RKE2_VERSION='$RKE2_VERSION' INSTALL_RKE2_TYPE=server sh - >/var/log/rke2-install.log 2>&1"
    remote_sudo "$SERVER_IP" "mkdir -p /etc/rancher/rke2 && printf 'write-kubeconfig-mode: \"0644\"\ntls-san:\n  - 127.0.0.1\n' >/etc/rancher/rke2/config.yaml"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "systemctl enable --now rke2-server.service"
    # rke2.yaml appears once the server is up. Authenticated check through
    # the admin kubeconfig, bounded by API_HEALTH_TIMEOUT_S.
    wait_api_health /etc/rancher/rke2/rke2.yaml || die "RKE2 API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/rancher/rke2/rke2.yaml" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "RKE2 node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "rke2 --version | head -n1" | tr -d '\r')"
    jq -n --arg v "$ver" '{stack: "rke2", distro_version: $v, datastore: "etcd (static pod, local disk)", cni: "Canal (Calico + Flannel, RKE2 default)", api_port: 6443}'
    ;;
  *) die "usage: rke2.sh prepare|bootstrap|sample|meta" ;;
esac

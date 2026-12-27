#!/usr/bin/env bash
# k0s single-node controller with --enable-worker (etcd, kube-router).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "curl -sSLf https://get.k0s.sh | K0S_VERSION='$K0S_VERSION' sh - >/var/log/k0s-install.log 2>&1"
    remote_sudo "$SERVER_IP" "mkdir -p /etc/k0s && cat >/etc/k0s/k0s.yaml <<EOF
apiVersion: k0s.k0sproject.io/v1beta1
kind: ClusterConfig
metadata:
  name: k0s-bench
spec:
  api:
    sans:
      - 127.0.0.1
      - $SERVER_IP
EOF"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "k0s install controller --single -c /etc/k0s/k0s.yaml && k0s start"
    wait_api_health /var/lib/k0s/pki/admin.conf || die "k0s API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "k0s kubeconfig admin" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "k0s node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kine kube-controller-manager kube-scheduler konnectivity-server"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "k0s version" | tr -d '\r')"
    jq -n --arg v "$ver" '{stack: "k0s", distro_version: ("k0s " + $v), datastore: "etcd (k0s managed, local disk)", cni: "Kube-Router (k0s default)", api_port: 6443}'
    ;;
  *) die "usage: k0s.sh prepare|bootstrap|sample|meta" ;;
esac

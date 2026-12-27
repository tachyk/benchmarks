#!/usr/bin/env bash
# k3s single-node server (embedded SQLite via Kine, Flannel).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION='$K3S_VERSION' INSTALL_K3S_SKIP_START=true INSTALL_K3S_EXEC='server --write-kubeconfig-mode 644 --tls-san 127.0.0.1 --tls-san "$SERVER_IP"' sh - >/var/log/k3s-install.log 2>&1"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "systemctl start k3s"
    wait_api_health /etc/rancher/k3s/k3s.yaml || die "k3s API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/rancher/k3s/k3s.yaml" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "k3s node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")"
    ;;
  sample)
    sample_linux "k3s-server"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "k3s --version | head -n1" | tr -d '\r')"
    jq -n --arg v "$ver" '{stack: "k3s", distro_version: $v, datastore: "SQLite (embedded via Kine, default)", cni: "Flannel (k3s embedded default)", api_port: 6443}'
    ;;
  *) die "usage: k3s.sh prepare|bootstrap|sample|meta" ;;
esac

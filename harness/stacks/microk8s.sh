#!/usr/bin/env bash
# MicroK8s single node (dqlite, Calico). API on port 16443.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "snap install microk8s --classic --channel='$MICROK8S_CHANNEL' >/var/log/microk8s-install.log 2>&1"
    remote_sudo "$SERVER_IP" "microk8s status --wait-ready --timeout 300 >/dev/null"
    # Stop before the timed bootstrap, same as the published run.
    remote_sudo "$SERVER_IP" "microk8s stop"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "microk8s start && microk8s status --wait-ready --timeout 300 >/dev/null"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "microk8s config" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 16443
    wait_nodes_ready 1 || die "MicroK8s node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "microk8s start + status --wait-ready"
    ;;
  sample)
    sample_linux "kubelite k8s-dqlite"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "microk8s version" | tr -d '\r')"
    jq -n --arg v "$ver" '{stack: "microk8s", distro_version: ("MicroK8s " + $v), datastore: "Dqlite (k8s-dqlite HA SQLite, default)", cni: "Calico (MicroK8s default)", api_port: 16443}'
    ;;
  *) die "usage: microk8s.sh prepare|bootstrap|sample|meta" ;;
esac

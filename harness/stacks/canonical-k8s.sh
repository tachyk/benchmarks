#!/usr/bin/env bash
# Canonical Kubernetes (k8s snap) single-node cluster.
# Default datastore: etcd; default CNI: Cilium. API on port 6443.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

CANONICAL_K8S_CHANNEL="${CANONICAL_K8S_CHANNEL:-1.36-classic/stable}"

case "$action" in
  prepare)
    base_packages
    remote_sudo "$SERVER_IP" "snap install k8s --classic --channel='$CANONICAL_K8S_CHANNEL' >/var/log/canonical-k8s-install.log 2>&1"
    ;;
  bootstrap)
    bootstrap_cfg="$STACK_DIR/k8s-bootstrap.yaml"
    cat >"$bootstrap_cfg" <<EOF
cluster-config:
  network:
    enabled: true
  dns:
    enabled: true
  local-storage:
    enabled: false
  ingress:
    enabled: false
  load-balancer:
    enabled: false
  gateway:
    enabled: false
  metrics-server:
    enabled: false
pod-cidr: 10.244.0.0/16
service-cidr: 10.152.183.0/24
secure-port: 6443
extra-sans:
  - "$SERVER_IP"
  - "127.0.0.1"
EOF
    copy_to "$bootstrap_cfg" "$SERVER_IP" /tmp/k8s-bootstrap.yaml
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "k8s bootstrap --file /tmp/k8s-bootstrap.yaml >/var/log/canonical-k8s-bootstrap.log 2>&1 && k8s status --wait-ready --timeout 5m >/dev/null"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "k8s config" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    wait_nodes_ready 1 || die "Canonical k8s node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "k8s bootstrap + k8s status --wait-ready"
    ;;
  sample)
    sample_linux "k8sd kube-apiserver kube-controller-manager kube-scheduler etcd k8s-dqlite"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "snap list k8s --unicode=never | awk 'NR==2 {print $2}'" | tr -d '')"
    jq -n --arg v "$ver" --arg ch "$CANONICAL_K8S_CHANNEL"       '{stack: "canonical-k8s", category: "production", distro_version: ("Canonical Kubernetes " + $v + " (" + $ch + ")"), datastore: "etcd (Canonical k8s default)", cni: "Cilium (Canonical k8s default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "snap remove --purge k8s >/dev/null 2>&1 || true"
    ;;
  *) die "usage: canonical-k8s.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

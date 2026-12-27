#!/usr/bin/env bash
# Kubespray (kubernetes-sigs/kubespray) Ansible-based single-node Kubernetes.
# Default datastore: etcd (host/systemd); default CNI: Calico; runtime: containerd.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

KUBESPRAY_VERSION="${KUBESPRAY_VERSION:-v2.32.0}"

case "$action" in
  prepare)
    base_packages
    host="$(node_name)"
    prep_script="$STACK_DIR/kubespray-prepare.sh"
    cat >"$prep_script" <<EOF
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq python3-venv python3-pip git rsync sshpass >/dev/null
if [[ ! -f /root/.ssh/id_ed25519 ]]; then
  install -d -m 700 /root/.ssh
  ssh-keygen -t ed25519 -N '' -f /root/.ssh/id_ed25519 >/dev/null
fi
pub="\$(cat /root/.ssh/id_ed25519.pub)"
grep -qxF "\$pub" /root/.ssh/authorized_keys 2>/dev/null || echo "\$pub" >>/root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
systemctl reload ssh || systemctl reload sshd

rm -rf /opt/kubespray /opt/kubespray-venv
mkdir -p /opt/kubespray
curl -fsSL "https://github.com/kubernetes-sigs/kubespray/archive/refs/tags/${KUBESPRAY_VERSION}.tar.gz" \
  | tar -xz --strip-components=1 -C /opt/kubespray
python3 -m venv /opt/kubespray-venv
/opt/kubespray-venv/bin/pip install --upgrade pip >/var/log/kubespray-prepare.log 2>&1
/opt/kubespray-venv/bin/pip install -r /opt/kubespray/requirements.txt >>/var/log/kubespray-prepare.log 2>&1

cp -rfp /opt/kubespray/inventory/sample /opt/kubespray/inventory/bench
cat >/opt/kubespray/inventory/bench/hosts.yaml <<HOSTS
all:
  hosts:
    ${host}:
      ansible_host: ${SERVER_IP}
      ip: ${SERVER_IP}
      access_ip: ${SERVER_IP}
      ansible_user: root
      ansible_ssh_private_key_file: /root/.ssh/id_ed25519
      ansible_ssh_common_args: '-o StrictHostKeyChecking=no'
  children:
    kube_control_plane:
      hosts:
        ${host}:
    kube_node:
      hosts:
        ${host}:
    etcd:
      hosts:
        ${host}:
    k8s_cluster:
      children:
        kube_control_plane:
        kube_node:
    calico_rr:
      hosts: {}
HOSTS

cat >/opt/kubespray/inventory/bench/group_vars/k8s_cluster/99-bench.yml <<VARS
supplementary_addresses_in_ssl_keys:
  - ${SERVER_IP}
  - 127.0.0.1
kube_network_plugin: calico
container_manager: containerd
kubeconfig_localhost: false
VARS
EOF
    copy_to "$prep_script" "$SERVER_IP" /tmp/kubespray-prepare.sh
    remote_sudo "$SERVER_IP" "bash /tmp/kubespray-prepare.sh"
    ;;
  bootstrap)
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "cd /opt/kubespray && ANSIBLE_HOST_KEY_CHECKING=False /opt/kubespray-venv/bin/ansible-playbook -i inventory/bench/hosts.yaml --become --become-user=root cluster.yml >/var/log/kubespray-bootstrap.log 2>&1" \
      || { remote_sudo "$SERVER_IP" "tail -n 50 /var/log/kubespray-bootstrap.log" >&2 || true; die "kubespray playbook failed"; }
    wait_api_health /etc/kubernetes/admin.conf || die "kubespray API did not become healthy"
    t_api="$(now_ms)"
    remote_sudo "$SERVER_IP" "cat /etc/kubernetes/admin.conf" >"$STACK_DIR/kubeconfig.raw"
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    "$METAL_ROOT/vendor/kubectl" --kubeconfig "$STACK_DIR/kubeconfig" taint nodes --all node-role.kubernetes.io/control-plane- >/dev/null 2>&1 || true
    wait_nodes_ready 1 || die "kubespray node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "ansible-playbook cluster.yml (includes containerd, etcd, kubeadm, Calico)"
    ;;
  sample)
    sample_linux "kube-apiserver etcd kube-controller-manager kube-scheduler"
    ;;
  meta)
    jq -n --arg v "$KUBESPRAY_VERSION" \
      '{stack: "kubespray", category: "production", distro_version: ("Kubespray " + $v), datastore: "etcd (host systemd, Kubespray default)", cni: "Calico (Kubespray default)", api_port: 6443}'
    ;;
  teardown)
    remote_sudo "$SERVER_IP" "cd /opt/kubespray && ANSIBLE_HOST_KEY_CHECKING=False /opt/kubespray-venv/bin/ansible-playbook -i inventory/bench/hosts.yaml --become --become-user=root reset.yml -e reset_confirmation=yes >/dev/null 2>&1 || true"
    ;;
  *) die "usage: kubespray.sh prepare|bootstrap|sample|meta|teardown" ;;
esac

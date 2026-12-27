#!/usr/bin/env bash
# Talos Linux on Elastic Metal.
#
# Scaleway does not offer a Talos OS image and does not offer custom iPXE for
# Elastic Metal. The OS list only has distribution images plus "Custom install
# via Remote access" (manual BMC console). So Talos is installed from the
# Scaleway rescue system:
#   1. POST /reboot {"boot_type":"rescue","ssh_key_ids":[...]}
#   2. In rescue, write the official metal image to the system disk:
#      zstd -dc metal-amd64.raw.zst | dd of=/dev/<disk> bs=4M conv=fsync
#   3. POST /reboot {"boot_type":"normal"} so the machine boots from disk into
#      Talos maintenance mode.
#   4. talosctl gen config / apply-config / bootstrap from the harness host.
#
# Scaleway Elastic Metal rescue boots Ubuntu live and logs in as user "rescue".
# GET /baremetal/v1/zones/{zone}/servers/{id} reports boot_type=rescue and
# rescue_server.user="rescue". The harness SSH key is installed for that user
# when the rescue reboot is requested with ssh_key_ids. root, ubuntu and admin
# reject the key (Permission denied). If key login fails, fall back to the
# rescue_server password via sshpass and the SSHPASS environment variable.
# The password is never printed or written to disk.
#
# Disk encryption: Talos enables etcd encryption by default, same as the
# published run. The disk written here is the whole system disk.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

: "${SERVER_ID:?SERVER_ID is required for Talos}"
: "${SERVER_ZONE:?SERVER_ZONE is required for Talos}"

TALOSCTL="$METAL_ROOT/vendor/talosctl"
TALOS_DIR="$STACK_DIR/talos-out"
IMAGE_URL="https://github.com/siderolabs/talos/releases/download/${TALOS_VERSION}/metal-amd64.raw.zst"

reboot_with() {
  local boot="$1" key="${SCW_SSH_KEY_ID:-}"
  if [[ -z "$key" && -f "$METAL_ROOT/state/ssh-key-id" ]]; then
    key="$(cat "$METAL_ROOT/state/ssh-key-id")"
  fi
  local body
  body="$(jq -n --arg b "$boot" --arg k "$key" '{boot_type: $b} + (if $k == "" then {} else {ssh_key_ids: [$k]} end)')"
  scw_api POST "/baremetal/v1/zones/$SERVER_ZONE/servers/$SERVER_ID/reboot" "$body" >/dev/null
}

# Read rescue_server.user from the server object. The password stays in a
# shell variable and is never printed.
load_rescue_credentials() {
  local resp
  resp="$(scw_api GET "/baremetal/v1/zones/$SERVER_ZONE/servers/$SERVER_ID")" || return 1
  RESCUE_API_USER="$(jq -r '.rescue_server.user // empty' <<<"$resp")"
  RESCUE_API_PASSWORD="$(jq -r '.rescue_server.password // empty' <<<"$resp")"
  [[ -n "$RESCUE_API_USER" ]]
}

rescue_key_ok() {
  local u="$1"
  # shellcheck disable=SC2046
  ssh $(ssh_opts) -o IdentitiesOnly=yes "$u@$SERVER_IP" 'test -f /etc/os-release && ! grep -qi talos /etc/os-release' >/dev/null 2>&1
}

rescue_password_ok() {
  local u="$1"
  [[ -n "${RESCUE_API_PASSWORD:-}" ]] || return 1
  command -v sshpass >/dev/null 2>&1 || return 1
  SSHPASS="$RESCUE_API_PASSWORD" sshpass -e ssh -i "$SSH_PRIVATE_KEY" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -o ConnectTimeout=10 -o PreferredAuthentications=password -o PubkeyAuthentication=no \
    "$u@$SERVER_IP" 'test -f /etc/os-release && ! grep -qi talos /etc/os-release' >/dev/null 2>&1
}

wait_rescue_ssh() {
  local deadline=$((SECONDS + SSH_TIMEOUT_S)) u
  local -a users=()
  load_rescue_credentials || true
  if [[ -n "${RESCUE_API_USER:-}" ]]; then
    users+=("$RESCUE_API_USER")
  fi
  for u in rescue root ubuntu admin; do
    [[ " ${users[*]} " == *" $u "* ]] || users+=("$u")
  done
  while (( SECONDS < deadline )); do
    for u in "${users[@]}"; do
      if rescue_key_ok "$u"; then
              echo "$u"
        return 0
      fi
    done
    if [[ -n "${RESCUE_API_USER:-}" ]] && rescue_password_ok "$RESCUE_API_USER"; then
      echo "$RESCUE_API_USER"
      return 0
    fi
    sleep 10
  done
  return 1
}

case "$action" in
  prepare)
    log "booting $SERVER_ID into Scaleway rescue"
    reboot_with rescue
    sleep 30
    wait_server_ready "$SERVER_ZONE" "$SERVER_ID" >/dev/null || die "server did not return to ready in rescue"
    rescue_user="$(wait_rescue_ssh)" || die "could not log in to the rescue system as rescue, root, ubuntu or admin (harness key, or rescue_server password via sshpass)."
    echo "$rescue_user" >"$STACK_DIR/rescue-user"
    log "rescue SSH is up as $rescue_user"

    remote "$rescue_user@$SERVER_IP" "sudo -n true 2>/dev/null || test \"\$(id -u)\" = 0" || die "rescue user cannot become root"
    remote "$rescue_user@$SERVER_IP" "lsblk -d -o NAME,MODEL,SIZE,ROTA,TRAN,TYPE" | tee "$STACK_DIR/rescue-disks.txt" >&2

    # System disk: first whole disk that is not removable media, ordered by kernel name.
    disk="$(remote "$rescue_user@$SERVER_IP" "lsblk -d -n -o NAME,TYPE | awk '\$2 == \"disk\" && \$1 !~ /^(loop|sr|fd)/ { print \"/dev/\" \$1; exit }'" | tr -d '\r')"
    [[ -n "$disk" ]] || die "could not identify the system disk in rescue"
    echo "$disk" >"$STACK_DIR/talos-disk"
    log "writing Talos $TALOS_VERSION metal image to $disk"
    # Ubuntu RAID1 is assembled read-only in rescue. Stop it so the target disk accepts the image.
    remote "$rescue_user@$SERVER_IP" "sudo -n mdadm --stop --scan >/dev/null 2>&1 || true; sudo -n mdadm --stop /dev/md126 /dev/md127 /dev/md0 /dev/md1 >/dev/null 2>&1 || true"

    remote "$rescue_user@$SERVER_IP" "set -euo pipefail
SUDO=\$(test \"\$(id -u)\" = 0 && echo || echo sudo)
\$SUDO apt-get update -qq >/dev/null 2>&1 || true
command -v zstd >/dev/null || \$SUDO apt-get install -y -qq zstd >/dev/null
curl -fsSL '$IMAGE_URL' -o /tmp/metal-amd64.raw.zst
zstd -dc /tmp/metal-amd64.raw.zst | \$SUDO dd of='$disk' bs=4M conv=fsync status=none
\$SUDO sync
\$SUDO wipefs -n '$disk' || true
"
    log "Talos image written, rebooting from disk"
    reboot_with normal
    sleep 30
    wait_server_ready "$SERVER_ZONE" "$SERVER_ID" >/dev/null || die "server did not return to ready after Talos flash"

    # Talos maintenance mode API on port 50000.
    deadline=$((SECONDS + 900))
    until "$TALOSCTL" -n "$SERVER_IP" version --insecure >/dev/null 2>&1; do
      (( SECONDS < deadline )) || die "Talos maintenance API did not come up on $SERVER_IP:50000"
      sleep 5
    done
    "$TALOSCTL" -n "$SERVER_IP" version --insecure | tee "$STACK_DIR/talos-maintenance-version.txt" >&2
    "$TALOSCTL" -n "$SERVER_IP" get disks --insecure | tee "$STACK_DIR/talos-disks.txt" >&2 || true

    rm -rf "$TALOS_DIR"
    mkdir -p "$TALOS_DIR"
    # Talos 1.15 already defaults to Flannel and allows scheduling on control planes.
    # A v1alpha1 cluster patch conflicts with the generated multi-document config.
    "$TALOSCTL" gen config bench-metal "https://$SERVER_IP:6443" \
      --output-dir "$TALOS_DIR" --with-docs=false --with-examples=false \
      --additional-sans "$SERVER_IP" --additional-sans 127.0.0.1 >/dev/null
    log "Talos machine config generated"
    ;;
  bootstrap)
    t0="$(now_ms)"
    "$TALOSCTL" apply-config --insecure -n "$SERVER_IP" --file "$TALOS_DIR/controlplane.yaml"
    bootstrapped=0
    deadline=$((SECONDS + 600))
    while (( SECONDS < deadline )); do
      if "$TALOSCTL" --talosconfig "$TALOS_DIR/talosconfig" -e "$SERVER_IP" -n "$SERVER_IP" bootstrap >/dev/null 2>&1; then
        bootstrapped=1
        break
      fi
      sleep 2
    done
    [[ "$bootstrapped" -eq 1 ]] || die "talosctl bootstrap timed out"

    deadline=$((SECONDS + 600))
    until "$TALOSCTL" --talosconfig "$TALOS_DIR/talosconfig" -e "$SERVER_IP" -n "$SERVER_IP" kubeconfig "$STACK_DIR/kubeconfig.raw" --force >/dev/null 2>&1; do
      (( SECONDS < deadline )) || die "could not fetch Talos kubeconfig"
      sleep 2
    done
    split_kubeconfig "$STACK_DIR/kubeconfig.raw" 6443
    deadline=$((SECONDS + 600))
    until "$METAL_ROOT/vendor/kubectl" --kubeconfig "$STACK_DIR/kubeconfig" get --raw=/healthz 2>/dev/null | grep -qx ok; do
      (( SECONDS < deadline )) || die "Talos Kubernetes API did not become healthy"
      sleep 1
    done
    t_api="$(now_ms)"
    wait_nodes_ready 1 || die "Talos node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")" "apply-config + bootstrap to 1 Ready node; image flash is outside the timer"
    ;;
  sample)
    python3 "$METAL_ROOT/stacks/sample_talos.py" "$TALOSCTL" "$TALOS_DIR/talosconfig" "$SERVER_IP"
    ;;
  meta)
    ver="$("$TALOSCTL" --talosconfig "$TALOS_DIR/talosconfig" -e "$SERVER_IP" -n "$SERVER_IP" version 2>/dev/null | awk '/Tag:/ { print $2; exit }' || true)"
    jq -n --arg v "${ver:-$TALOS_VERSION}" --arg d "$(cat "$STACK_DIR/talos-disk" 2>/dev/null || true)" \
      '{stack: "talos", distro_version: ("Talos Linux " + $v), datastore: "etcd (encrypted, local disk)", cni: "Flannel (Talos default)", api_port: 6443, install_disk: $d, install_method: "Scaleway rescue boot + dd of metal-amd64.raw.zst"}'
    ;;
  *) die "usage: talos.sh prepare|bootstrap|sample|meta" ;;
esac

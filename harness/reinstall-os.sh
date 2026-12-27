#!/usr/bin/env bash
# Reinstall Ubuntu 24.04 on an existing bench-metal server so the next stack
# starts from a virgin OS with no leftover packages, containers or disks state.
#
# Usage: reinstall-os.sh --suffix NAME [--os-id ID] [--execute]
#
# Talos overwrites the disk with its own image, so the Ubuntu reinstall after
# Talos is also what returns the machine to a normal Linux install.
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

suffix="seq"
execute=0
os_id=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --suffix) suffix="$2"; shift 2 ;;
    --os-id) os_id="$2"; shift 2 ;;
    --dry-run) execute=0; shift ;;
    --execute) execute=1; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done
os_id="${os_id:-$SCW_OS_ID}"
require_secret
require_cmds curl jq ssh
load_state "$suffix"

[[ "$SERVER_NAME" == bench-metal-* ]] || die "refusing to reinstall $SERVER_NAME: not a bench-metal server"

body="$(jq -n --arg os "$os_id" --arg h "$SERVER_NAME" --arg key "${SCW_SSH_KEY_ID:-}" \
  '{os_id: $os, hostname: $h} + (if $key == "" then {} else {ssh_key_ids: [$key]} end)')"

if [[ "$execute" -ne 1 ]]; then
  log "dry-run: would POST /baremetal/v1/zones/$SERVER_ZONE/servers/$SERVER_ID/install with:"
  echo "$body" >&2
  exit 0
fi

# If the key id was not configured, look up the harness key uploaded earlier.
if [[ -z "${SCW_SSH_KEY_ID:-}" && -f "$METAL_ROOT/state/ssh-key-id" ]]; then
  SCW_SSH_KEY_ID="$(cat "$METAL_ROOT/state/ssh-key-id")"
  body="$(jq -n --arg os "$os_id" --arg h "$SERVER_NAME" --arg key "$SCW_SSH_KEY_ID" \
    '{os_id: $os, hostname: $h, ssh_key_ids: [$key]}')"
fi
if [[ -z "${SCW_SSH_KEY_ID:-}" ]]; then
  die "no SSH key id known for reinstall (set SCW_SSH_KEY_ID)"
fi

log "reinstalling $SERVER_NAME ($SERVER_ID) with OS $os_id"
old_boot_id="$(remote "$SSH_USER@$SERVER_IP" cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d '\r' || true)"
log "boot id before reinstall: ${old_boot_id:-unknown}"
scw_api POST "/baremetal/v1/zones/$SERVER_ZONE/servers/$SERVER_ID/install" "$body" >/dev/null
# The install request is asynchronous: for a while the server still reports
# status=ready with install.status=to_install and the old OS still answers SSH.
# Returning as soon as status is "ready" would hand the next stack the old OS,
# which then disappears mid-prepare (seen on Batch 2 k3s). Wait until the
# install has started and finished, and until the boot id has changed.
sleep 30
deadline=$((SECONDS + INSTALL_TIMEOUT_S))
seen_installing=0
while (( SECONDS < deadline )); do
  resp="$(scw_api GET "/baremetal/v1/zones/$SERVER_ZONE/servers/$SERVER_ID")" || { sleep 15; continue; }
  status="$(jq -r '.status' <<<"$resp")"
  install_status="$(jq -r '.install.status // "unknown"' <<<"$resp")"
  if [[ "$status" != "ready" || "$install_status" == "installing" ]]; then
    seen_installing=1
    log "server $SERVER_ID reinstall in progress: status=$status install=$install_status"
    break
  fi
  sleep 10
done
[[ "$seen_installing" -eq 1 ]] || log "warning: reinstall of $SERVER_ID was not observed leaving the ready state; relying on boot id check"
resp="$(wait_server_ready "$SERVER_ZONE" "$SERVER_ID")" || die "reinstall of $SERVER_ID failed"
ip="$(server_ipv4 <<<"$resp")"
[[ -n "$ip" ]] || die "server $SERVER_ID has no IPv4 after reinstall"
save_state "$suffix" "$SERVER_ID" "$SERVER_ZONE" "$ip" "$SERVER_NAME"

# Host keys change after a reinstall; known_hosts is disabled, so just wait.
wait_ssh "$ip" || die "SSH did not come back on $ip after reinstall"
if [[ -n "$old_boot_id" ]]; then
  boot_deadline=$((SECONDS + SSH_TIMEOUT_S))
  while :; do
    new_boot_id="$(remote "$SSH_USER@$ip" cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d '\r' || true)"
    if [[ -n "$new_boot_id" && "$new_boot_id" != "$old_boot_id" ]]; then
      log "boot id after reinstall: $new_boot_id (changed)"
      break
    fi
    if (( SECONDS >= boot_deadline )); then
      die "reinstall of $SERVER_ID: boot id did not change (still $new_boot_id); old OS still running"
    fi
    log "boot id still ${new_boot_id:-unreachable}; waiting for the reinstalled OS"
    sleep 15
    wait_ssh "$ip" || true
  done
fi
remote_sudo "$ip" "cloud-init status --wait >/dev/null 2>&1 || true"
log "reinstall complete, SSH is up on $ip"

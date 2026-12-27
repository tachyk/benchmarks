#!/usr/bin/env bash
# Provision one hourly Scaleway Elastic Metal server named bench-metal-<suffix>,
# wait until the OS is installed and SSH answers, then record hardware facts.
#
# Usage: provision-metal.sh [--suffix NAME] [--dry-run] [--execute]
#
# Without --execute the script only performs read-only checks and prints the
# request it would send. Creating a server costs money, so --execute is required.
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

suffix="seq"
execute=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --suffix) suffix="$2"; shift 2 ;;
    --dry-run) execute=0; shift ;;
    --execute) execute=1; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ "$suffix" =~ ^[a-z0-9-]+$ ]] || die "suffix must match [a-z0-9-]+"

require_secret
require_cmds curl jq ssh ssh-keygen

server_name="${METAL_TAG_PREFIX}${suffix}"
state_name="$suffix"

ensure_ssh_key() {
  mkdir -p "$(dirname "$SSH_PRIVATE_KEY")"
  if [[ ! -f "$SSH_PRIVATE_KEY" ]]; then
    ssh-keygen -q -t ed25519 -N "" -C "bench-metal" -f "$SSH_PRIVATE_KEY"
    log "created local SSH key $SSH_PRIVATE_KEY"
  fi
  if [[ -n "$SCW_SSH_KEY_ID" ]]; then
    return 0
  fi
  # Reuse a previously uploaded harness key if it is still present.
  local keys
  keys="$(scw_api GET "/iam/v1alpha1/ssh-keys?project_id=$SCW_PROJECT_ID&page_size=100")"
  SCW_SSH_KEY_ID="$(jq -r '.ssh_keys[]? | select(.name == "bench-metal") | .id' <<<"$keys" | head -n1)"
  if [[ -n "$SCW_SSH_KEY_ID" ]]; then
    log "using existing IAM SSH key bench-metal ($SCW_SSH_KEY_ID)"
    return 0
  fi
  if [[ "$execute" -ne 1 ]]; then
    log "dry-run: would upload $SSH_PRIVATE_KEY.pub to IAM as bench-metal"
    SCW_SSH_KEY_ID="<uploaded-at-launch>"
    return 0
  fi
  local body resp
  body="$(jq -n --arg k "$(cat "$SSH_PRIVATE_KEY.pub")" --arg p "$SCW_PROJECT_ID" \
    '{name: "bench-metal", public_key: $k, project_id: $p}')"
  resp="$(scw_api POST "/iam/v1alpha1/ssh-keys" "$body")"
  SCW_SSH_KEY_ID="$(jq -r '.id' <<<"$resp")"
  echo "$SCW_SSH_KEY_ID" >"$METAL_ROOT/state/ssh-key-id"
  log "uploaded IAM SSH key bench-metal ($SCW_SSH_KEY_ID)"
}

check_offer() {
  local offer stock period price fee
  offer="$(scw_api GET "/baremetal/v1/zones/$SCW_ZONE/offers/$SCW_OFFER_ID")"
  stock="$(jq -r '.stock' <<<"$offer")"
  period="$(jq -r '.subscription_period' <<<"$offer")"
  price="$(jq -r '(.price_per_hour.units + .price_per_hour.nanos / 1e9)' <<<"$offer")"
  fee="$(jq -r 'if .fee then (.fee.units + .fee.nanos / 1e9) else 0 end' <<<"$offer")"
  log "offer $(jq -r '.name' <<<"$offer") in $SCW_ZONE: stock=$stock period=$period price=$price EUR/h setup_fee=$fee EUR"
  [[ "$period" == "hourly" ]] || die "offer is not hourly"
  if [[ "$stock" != "available" ]]; then
    if [[ "$execute" -eq 1 ]]; then
      die "offer stock is '$stock', not ordering"
    fi
    log "warning: offer stock is '$stock'"
  fi
  if jq -e --arg os "$SCW_OS_ID" '.incompatible_os_ids | index($os)' <<<"$offer" >/dev/null; then
    die "OS $SCW_OS_ID is incompatible with this offer"
  fi
}

ensure_ssh_key
check_offer

existing="$(list_bench_servers | awk -v n="$server_name" '$3 == n')"
if [[ -n "$existing" ]]; then
  die "a server named $server_name already exists: $existing"
fi

body="$(jq -n \
  --arg offer "$SCW_OFFER_ID" --arg project "$SCW_PROJECT_ID" --arg name "$server_name" \
  --arg os "$SCW_OS_ID" --arg key "$SCW_SSH_KEY_ID" \
  '{offer_id: $offer, project_id: $project, name: $name,
    description: "tachyk bare-metal benchmark",
    tags: ["bench-metal", $name],
    install: {os_id: $os, hostname: $name, ssh_key_ids: [$key]}}')"

if [[ "$execute" -ne 1 ]]; then
  log "dry-run: would POST /baremetal/v1/zones/$SCW_ZONE/servers with:"
  echo "$body" >&2
  exit 0
fi

log "creating $server_name in $SCW_ZONE"
resp="$(scw_api POST "/baremetal/v1/zones/$SCW_ZONE/servers" "$body")"
id="$(jq -r '.id' <<<"$resp")"
[[ -n "$id" && "$id" != "null" ]] || die "create response has no id"
save_state "$state_name" "$id" "$SCW_ZONE" "" "$server_name"
log "created server $id"

resp="$(wait_server_ready "$SCW_ZONE" "$id")" || die "server $id did not become ready"
ip="$(server_ipv4 <<<"$resp")"
[[ -n "$ip" ]] || die "server $id has no IPv4 address"
save_state "$state_name" "$id" "$SCW_ZONE" "$ip" "$server_name"
log "server $id ready at $ip, waiting for SSH as $SSH_USER"

wait_ssh "$ip" || die "SSH did not become available on $ip"
remote_sudo "$ip" "cloud-init status --wait >/dev/null 2>&1 || true"
log "SSH is up on $ip"

mkdir -p "$METAL_ROOT/state"
remote_sudo "$ip" "uname -a; lscpu | grep -E 'Model name|^CPU\\(s\\)|Thread|Socket|NUMA node0'; free -h | head -n2; lsblk -d -o NAME,MODEL,SIZE,ROTA,TRAN; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true" \
  | tee "$METAL_ROOT/state/$state_name-hardware.txt" >&2
echo "$ip"

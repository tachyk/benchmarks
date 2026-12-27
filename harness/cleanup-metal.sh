#!/usr/bin/env bash
# Delete every Elastic Metal server named bench-metal-* in the project, in all
# zones, and verify that none remain. Also removes the IAM SSH key named
# bench-metal if this harness uploaded it. Nothing else is touched.
#
# Usage: cleanup-metal.sh [--dry-run] [--execute]
set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
load_config

execute=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) execute=0; shift ;;
    --execute) execute=1; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done
require_secret
require_cmds curl jq

before_all="$(count_all_servers)"
mapfile -t targets < <(list_bench_servers)
log "Elastic Metal servers in project: $before_all total, ${#targets[@]} named bench-metal-*"
for row in "${targets[@]}"; do
  [[ -n "$row" ]] && log "  $row"
done

if [[ "$execute" -ne 1 ]]; then
  log "dry-run: no server deleted"
  exit 0
fi

for row in "${targets[@]}"; do
  [[ -n "$row" ]] || continue
  IFS=$'\t' read -r zone id name status <<<"$row"
  [[ "$name" == bench-metal-* ]] || continue
  log "deleting $name ($id) in $zone, status=$status"
  scw_api DELETE "/baremetal/v1/zones/$zone/servers/$id" >/dev/null || log "delete request for $id failed, will re-check"
done

# Wait until the deleted servers disappear from the inventory.
deadline=$((SECONDS + 1800))
while (( SECONDS < deadline )); do
  remaining="$(list_bench_servers | grep -c . || true)"
  [[ "$remaining" -eq 0 ]] && break
  log "waiting for deletion, $remaining bench-metal-* server(s) still listed"
  sleep 20
done

if [[ -f "$METAL_ROOT/state/ssh-key-id" ]]; then
  key_id="$(cat "$METAL_ROOT/state/ssh-key-id")"
  if scw_api DELETE "/iam/v1alpha1/ssh-keys/$key_id" >/dev/null; then
    log "deleted harness IAM SSH key $key_id"
    rm -f "$METAL_ROOT/state/ssh-key-id"
  else
    log "could not delete harness IAM SSH key $key_id"
  fi
fi

left="$(list_bench_servers | grep -c . || true)"
after_all="$(count_all_servers)"
log "remaining bench-metal-* servers: $left; all Elastic Metal servers in project: $after_all"
mkdir -p "$METAL_ROOT/results"
{
  echo "checked_at=$(date -Iseconds)"
  echo "bench_metal_servers_remaining=$left"
  echo "all_elastic_metal_servers=$after_all"
  for z in "${METAL_ZONES[@]}"; do
    n="$(scw_api GET "/baremetal/v1/zones/$z/servers?project_id=$SCW_PROJECT_ID&page_size=100" | jq '.servers | length')"
    echo "zone_$z=$n"
  done
} >"$METAL_ROOT/results/cleanup-latest.txt"
[[ "$left" -eq 0 ]] || die "bench-metal servers still present"

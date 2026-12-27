#!/usr/bin/env bash
# Shared helpers for the Scaleway Elastic Metal benchmark harness.
# Sourced by the top-level scripts. Never prints the Scaleway secret key.

METAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCW_API="https://api.scaleway.com"
METAL_ZONES=(fr-par-1 fr-par-2 nl-ams-1 nl-ams-2 pl-waw-2 pl-waw-3)
METAL_TAG_PREFIX="bench-metal-"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*" >&2
}

die() {
  log "ERROR: $*"
  exit 1
}

load_config() {
  local cfg="${CONFIG_FILE:-$METAL_ROOT/config.env}"
  if [[ -f "$cfg" ]]; then
    # shellcheck disable=SC1090
    set -a; source "$cfg"; set +a
  fi
  SCW_PROJECT_ID="${SCW_PROJECT_ID:-}"
  SCW_ZONE="${SCW_ZONE:-fr-par-2}"
  SCW_OFFER_ID="${SCW_OFFER_ID:-ddaf8ba6-b2b2-4279-8af3-51930fb602f8}"
  SCW_OS_ID="${SCW_OS_ID:-7d1914e1-f4ab-47fc-bd8c-b3a23143e87a}"
  SCW_SSH_KEY_ID="${SCW_SSH_KEY_ID:-}"
  SSH_PRIVATE_KEY="${SSH_PRIVATE_KEY:-$METAL_ROOT/ssh/bench-metal}"
  SSH_USER="${SSH_USER:-ubuntu}"
  STACKS="${STACKS:-tachyk k3s k0s microk8s rke2 talos kubeadm kubeone}"
  TACHYK_BIN="${TACHYK_BIN:-$METAL_ROOT/.scratch/tachyk-target/release/tachyk}"
  TACHYK_LABEL="${TACHYK_LABEL:-tachyk v0.4.0-prep f0f46ab}"
  ITERATIONS="${ITERATIONS:-3}"
  LOADGEN_MODE="${LOADGEN_MODE:-local}"
  PODS="${PODS:-80}"
  K3S_VERSION="${K3S_VERSION:-v1.37.4+k3s1}"
  K0S_VERSION="${K0S_VERSION:-v1.37.4+k0s.0}"
  RKE2_VERSION="${RKE2_VERSION:-v1.37.4+rke2r1}"
  MICROK8S_CHANNEL="${MICROK8S_CHANNEL:-1.37/stable}"
  KUBEADM_VERSION="${KUBEADM_VERSION:-v1.38.0}"
  KUBEONE_K8S_VERSION="${KUBEONE_K8S_VERSION:-v1.37.4}"
  TALOS_VERSION="${TALOS_VERSION:-v1.15.0}"
  INSTALL_TIMEOUT_S="${INSTALL_TIMEOUT_S:-3600}"
  SSH_TIMEOUT_S="${SSH_TIMEOUT_S:-1800}"
}

require_secret() {
  [[ -n "${SCW_SECRET_KEY:-}" ]] || die "SCW_SECRET_KEY is not set"
  [[ -n "${SCW_PROJECT_ID:-}" ]] || die "SCW_PROJECT_ID is not set (see config.env.example)"
}

require_cmds() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die "missing required command: $c"
  done
}

# scw_api METHOD PATH [JSON_BODY]
# Prints the response body. Fails on HTTP >= 400. Read-only callers use GET.
scw_api() {
  local method="$1" path="$2" body="${3:-}"
  local out code
  out="$(mktemp)"
  if [[ -n "$body" ]]; then
    code="$(curl -sS -o "$out" -w '%{http_code}' -X "$method" \
      -H "X-Auth-Token: $SCW_SECRET_KEY" -H "Content-Type: application/json" \
      --data "$body" "$SCW_API$path")"
  else
    code="$(curl -sS -o "$out" -w '%{http_code}' -X "$method" \
      -H "X-Auth-Token: $SCW_SECRET_KEY" "$SCW_API$path")"
  fi
  if [[ "$code" -ge 400 ]]; then
    log "Scaleway API $method $path returned HTTP $code: $(head -c 400 "$out")"
    rm -f "$out"
    return 1
  fi
  cat "$out"
  rm -f "$out"
}

# List Elastic Metal servers in the project whose name starts with bench-metal-.
# Output: zone<TAB>id<TAB>name<TAB>status
list_bench_servers() {
  local z resp
  for z in "${METAL_ZONES[@]}"; do
    resp="$(scw_api GET "/baremetal/v1/zones/$z/servers?project_id=$SCW_PROJECT_ID&page_size=100")" || return 1
    jq -r --arg z "$z" --arg p "$METAL_TAG_PREFIX" \
      '.servers[]? | select(.name | startswith($p)) | [$z, .id, .name, .status] | @tsv' <<<"$resp"
  done
}

# Count all Elastic Metal servers in the project across zones.
count_all_servers() {
  local z resp total=0 n
  for z in "${METAL_ZONES[@]}"; do
    resp="$(scw_api GET "/baremetal/v1/zones/$z/servers?project_id=$SCW_PROJECT_ID&page_size=100")" || return 1
    n="$(jq '.servers | length' <<<"$resp")"
    total=$((total + n))
  done
  echo "$total"
}

state_file() {
  echo "$METAL_ROOT/state/${1:-default}.env"
}

save_state() {
  local name="$1" id="$2" zone="$3" ip="$4" server_name="$5"
  mkdir -p "$METAL_ROOT/state"
  cat >"$(state_file "$name")" <<EOF
SERVER_ID=$id
SERVER_ZONE=$zone
SERVER_IP=$ip
SERVER_NAME=$server_name
EOF
}

load_state() {
  local f
  f="$(state_file "${1:-default}")"
  [[ -f "$f" ]] || die "no server state at $f (run provision-metal.sh first)"
  # shellcheck disable=SC1090
  source "$f"
}

ssh_opts() {
  echo "-i $SSH_PRIVATE_KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 -o BatchMode=yes"
}

# remote USER@IP COMMAND
remote() {
  local target="$1"; shift
  # shellcheck disable=SC2046
  ssh $(ssh_opts) "$target" "$@"
}

remote_sudo() {
  local ip="$1"; shift
  if [[ "$SSH_USER" == "root" ]]; then
    remote "root@$ip" "$@"
  else
    remote "$SSH_USER@$ip" "sudo -n bash -c $(printf '%q' "$*")"
  fi
}

copy_to() {
  local src="$1" ip="$2" dst="$3"
  # shellcheck disable=SC2046
  scp -q $(ssh_opts) "$src" "$SSH_USER@$ip:$dst"
}

copy_from() {
  local ip="$1" src="$2" dst="$3"
  # shellcheck disable=SC2046
  scp -q $(ssh_opts) "$SSH_USER@$ip:$src" "$dst"
}

wait_ssh() {
  local ip="$1" user="${2:-$SSH_USER}" deadline
  deadline=$((SECONDS + SSH_TIMEOUT_S))
  while (( SECONDS < deadline )); do
    # shellcheck disable=SC2046
    if ssh $(ssh_opts) "$user@$ip" true >/dev/null 2>&1; then
      return 0
    fi
    sleep 10
  done
  return 1
}

server_ipv4() {
  jq -r '[.ips[]? | select(.version == "IPv4")][0].address // empty'
}

# Wait until the server reports status "ready" and install status "installed".
wait_server_ready() {
  local zone="$1" id="$2" deadline resp status install_status
  deadline=$((SECONDS + INSTALL_TIMEOUT_S))
  while (( SECONDS < deadline )); do
    resp="$(scw_api GET "/baremetal/v1/zones/$zone/servers/$id")" || { sleep 15; continue; }
    status="$(jq -r '.status' <<<"$resp")"
    install_status="$(jq -r '.install.status // "unknown"' <<<"$resp")"
    log "server $id status=$status install=$install_status"
    if [[ "$status" == "ready" ]]; then
      echo "$resp"
      return 0
    fi
    if [[ "$status" == "error" ]]; then
      log "server entered error state"
      return 1
    fi
    sleep 20
  done
  log "timed out waiting for server $id"
  return 1
}

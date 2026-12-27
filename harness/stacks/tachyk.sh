#!/usr/bin/env bash
# tachyk single node: serve (API, scheduler, store) + local agent + net.
# HTTPS with rustls TLS 1.3 and client-certificate mTLS on the Kubernetes
# listener (--k8s-tls-client-ca), matching the published 8c00edd run.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
action="${1:-}"

case "$action" in
  prepare)
    [[ -x "$TACHYK_BIN" ]] || die "tachyk binary not found: $TACHYK_BIN"
    remote_sudo "$SERVER_IP" "export DEBIAN_FRONTEND=noninteractive; apt-get update -qq && apt-get install -y -qq crun curl jq iproute2 iptables conntrack socat ca-certificates openssl python3 >/dev/null"
    put_root "$TACHYK_BIN" /usr/local/bin/tachyk
    ip_pub="$SERVER_IP"
    remote_sudo "$SERVER_IP" "set -euo pipefail
mkdir -p /etc/tachyk/certs
cd /etc/tachyk/certs
openssl ecparam -name prime256v1 -genkey -noout -out ca.key
openssl req -x509 -new -key ca.key -sha256 -days 30 -subj '/CN=tachyk-ca' -out ca.crt
openssl ecparam -name prime256v1 -genkey -noout -out server.key
openssl req -new -key server.key -subj '/CN=tachyk-apiserver' -out server.csr
printf 'subjectAltName=IP:$ip_pub,IP:127.0.0.1,DNS:localhost\nextendedKeyUsage=serverAuth\n' >ext.cnf
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days 30 -sha256 -extfile ext.cnf
openssl ecparam -name prime256v1 -genkey -noout -out client.key
openssl req -new -key client.key -subj '/CN=admin/O=system:masters' -out client.csr
printf 'extendedKeyUsage=clientAuth\n' >cli_ext.cnf
openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out client.crt -days 30 -sha256 -extfile cli_ext.cnf
chmod 644 /etc/tachyk/certs/*.crt
"
    for f in ca.crt client.crt client.key; do
      remote_sudo "$SERVER_IP" "cat /etc/tachyk/certs/$f" >"$STACK_DIR/$f"
    done
    chmod 600 "$STACK_DIR/client.key"
    cat >"$STACK_DIR/kubeconfig" <<EOF
apiVersion: v1
kind: Config
clusters:
- cluster:
    server: https://$SERVER_IP:6443
    certificate-authority-data: $(base64 -w0 "$STACK_DIR/ca.crt")
  name: tachyk
contexts:
- context:
    cluster: tachyk
    user: admin
  name: tachyk
current-context: tachyk
users:
- name: admin
  user:
    client-certificate-data: $(base64 -w0 "$STACK_DIR/client.crt")
    client-key-data: $(base64 -w0 "$STACK_DIR/client.key")
    token: tachyk-admin
EOF
    echo 6443 >"$STACK_DIR/api-port"
    echo tachyk-admin >"$STACK_DIR/token"
    ;;
  bootstrap)
    node="$(node_name)"
    t0="$(now_ms)"
    remote_sudo "$SERVER_IP" "set -euo pipefail
mkdir -p /var/lib/tachyk-data /var/lib/tachyk-pods /var/log/tachyk
pkill -x tachyk || true
nohup /usr/local/bin/tachyk serve \
  --data-dir /var/lib/tachyk-data \
  --listen 0.0.0.0:7443 \
  --k8s-http 0.0.0.0:6443 \
  --tls-cert /etc/tachyk/certs/server.crt \
  --tls-key /etc/tachyk/certs/server.key \
  --k8s-tls-client-ca /etc/tachyk/certs/ca.crt \
  --k8s-token tachyk-admin=admin \
  --scheduler >/var/log/tachyk/serve.log 2>&1 &
for i in \$(seq 1 300); do
  if curl -sf --cacert /etc/tachyk/certs/ca.crt --cert /etc/tachyk/certs/client.crt --key /etc/tachyk/certs/client.key https://127.0.0.1:6443/healthz >/dev/null 2>&1; then break; fi
  sleep 0.1
done
curl -sf --cacert /etc/tachyk/certs/ca.crt --cert /etc/tachyk/certs/client.crt --key /etc/tachyk/certs/client.key https://127.0.0.1:6443/healthz >/dev/null
nohup /usr/local/bin/tachyk agent --addr 127.0.0.1:7443 --node $node --work-dir /var/lib/tachyk-pods >/var/log/tachyk/agent.log 2>&1 &
nohup /usr/local/bin/tachyk net --addr 127.0.0.1:7443 >/var/log/tachyk/net.log 2>&1 &
"
    t_api="$(now_ms)"
    wait_nodes_ready 1 || die "tachyk node did not become Ready"
    t_nodes="$(now_ms)"
    write_bootstrap "$(elapsed_s "$t0" "$t_api")" "$(elapsed_s "$t0" "$t_nodes")"
    ;;
  sample)
    if ! remote "$SSH_USER@$SERVER_IP" "test -x /tmp/sample_tachyk.py" >/dev/null 2>&1; then
      copy_to "$METAL_ROOT/stacks/sample_tachyk.py" "$SERVER_IP" /tmp/sample_tachyk.py
      remote "$SSH_USER@$SERVER_IP" "chmod 755 /tmp/sample_tachyk.py"
    fi
    remote_sudo "$SERVER_IP" "python3 /tmp/sample_tachyk.py"
    ;;
  meta)
    ver="$(remote_sudo "$SERVER_IP" "/usr/local/bin/tachyk --version" | tr -d '\r')"
    sum="$(sha256sum "$TACHYK_BIN" | awk '{print $1}')"
    runtime="$(remote_sudo "$SERVER_IP" "crun --version | head -n1" | tr -d '\r')"
    jq -n --arg v "$ver" --arg l "$TACHYK_LABEL" --arg s "$sum" --arg r "$runtime" \
      '{stack: "tachyk", distro_version: $l, binary_version: $v, binary_sha256: $s, runtime: $r, datastore: "In-memory MVCC + io_uring Async WAL", cni: "tachyk-net (in-memory DNS + L4 proxy)", api_port: 6443, api_protocol: "HTTPS (rustls TLS 1.3 + HTTP/2, client-cert mTLS via --k8s-tls-client-ca)"}'
    ;;
  *) die "usage: tachyk.sh prepare|bootstrap|sample|meta" ;;
esac

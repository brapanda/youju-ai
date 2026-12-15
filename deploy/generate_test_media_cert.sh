#!/usr/bin/env bash
# Generate a local CA and a server certificate for the test-only HTTPS media
# server. This is not a production certificate and must never be used publicly.
#
# Usage:
#   ./deploy/generate_test_media_cert.sh
#   ./deploy/generate_test_media_cert.sh --force
#
# Override SANs when the LAN address changes:
#   YOUJU_TEST_MEDIA_EXTRA_IPS="10.0.0.99,192.168.1.50" ./deploy/generate_test_media_cert.sh --force
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
TLS_DIR="${YOUJU_TEST_TLS_DIR:-$PROJECT_DIR/test-media-tls}"
CA_KEY="$TLS_DIR/youju-test-ca.key"
CA_CERT="$TLS_DIR/youju-test-ca.crt"
SERVER_KEY="$TLS_DIR/server.key"
SERVER_CERT="$TLS_DIR/server.crt"
DAYS="${YOUJU_TEST_TLS_DAYS:-825}"

force=0
if [[ "${1:-}" == "--force" ]]; then
  force=1
fi

if [[ -s "$CA_CERT" && -s "$CA_KEY" && -s "$SERVER_CERT" && -s "$SERVER_KEY" && "$force" -eq 0 ]]; then
  echo "TLS files already exist: $TLS_DIR"
  echo "Use --force to regenerate."
  exit 0
fi

mkdir -p "$TLS_DIR"
chmod 700 "$TLS_DIR"

sans="DNS:localhost,IP:127.0.0.1,IP:10.0.0.82,IP:192.168.50.166"
add_san() {
  local value="$1"
  [[ -z "$value" ]] && return
  case ",$sans," in
    *",$value,"*) ;;
    *) sans="$sans,$value" ;;
  esac
}

# Add the machine's current IPv4 addresses so LAN access does not depend on a
# hard-coded address.
for ip in $(hostname -I 2>/dev/null || true); do
  if [[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    add_san "IP:$ip"
  fi
done
if [[ -n "${YOUJU_TEST_MEDIA_EXTRA_IPS:-}" ]]; then
  IFS=',' read -r -a extra_ips <<<"${YOUJU_TEST_MEDIA_EXTRA_IPS}"
  for ip in "${extra_ips[@]}"; do
    ip="$(echo "$ip" | xargs)"
    [[ -n "$ip" ]] && add_san "IP:$ip"
  done
fi

if [[ "$force" -eq 1 || ! -s "$CA_KEY" || ! -s "$CA_CERT" ]]; then
  openssl genrsa -out "$CA_KEY" 2048
  openssl req -x509 -new -nodes -key "$CA_KEY" -sha256 -days "$DAYS" \
    -out "$CA_CERT" \
    -subj "/CN=Youju Test Media CA" \
    -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign"
fi

openssl genrsa -out "$SERVER_KEY" 2048
openssl req -new -key "$SERVER_KEY" -out "$TLS_DIR/server.csr" \
  -subj "/CN=youju-test-media"

cat >"$TLS_DIR/server.ext" <<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=$sans
EOF

openssl x509 -req -in "$TLS_DIR/server.csr" \
  -CA "$CA_CERT" -CAkey "$CA_KEY" -CAcreateserial \
  -out "$SERVER_CERT" -days "$DAYS" -sha256 \
  -extfile "$TLS_DIR/server.ext"

rm -f "$TLS_DIR/server.csr" "$TLS_DIR/server.ext" "$TLS_DIR/youju-test-ca.srl"
chmod 600 "$CA_KEY" "$SERVER_KEY"
chmod 644 "$CA_CERT" "$SERVER_CERT"

echo "tls_dir=$TLS_DIR"
echo "ca_cert=$CA_CERT"
echo "server_cert=$SERVER_CERT"
echo "san=$sans"
openssl x509 -in "$SERVER_CERT" -noout -subject -issuer -dates

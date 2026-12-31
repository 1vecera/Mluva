#!/bin/sh
# HTTPS with a certificate this run trusts: accepted for `localhost`, refused for another name.
set -eu
cd "$(dirname "$(readlink -f "$0")")/../.."
MLUVA_TEST_TLS=$(mktemp -d); trap 'rm -rf "$MLUVA_TEST_TLS"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=localhost -addext subjectAltName=DNS:localhost -days 1 \
  -out "$MLUVA_TEST_TLS/cert.pem" -keyout "$MLUVA_TEST_TLS/key.pem" 2>/dev/null
export MLUVA_TEST_TLS SSL_CERT_FILE="$MLUVA_TEST_TLS/cert.pem"
for host in localhost 127.0.0.1; do
  MLUVA_TEST_TLS_HOST=$host tools/blood test speech -k "TLS needs"
done

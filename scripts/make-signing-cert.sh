#!/bin/bash
# Creates a self-signed code-signing identity "Perch Local Signing" in the login keychain (once).
# A stable identity keeps macOS privacy permissions from resetting on every rebuild.
set -euo pipefail
NAME="Perch Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Identity '$NAME' already exists."
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -subj "/CN=$NAME" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
PASS=$(uuidgen)
# macOS `security` only reads the legacy PKCS#12 encoding (3DES + SHA-1 MAC); OpenSSL 3 defaults to AES/SHA-256.
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/perch.p12" -passout "pass:$PASS" \
  -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1
security import "$TMP/perch.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
cp "$TMP/cert.pem" "$HOME/Library/Application Support/perch-signing-cert.pem" 2>/dev/null || true
echo "Created '$NAME'."

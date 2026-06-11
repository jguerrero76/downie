#!/usr/bin/env bash
set -euo pipefail

SIGN_IDENTITY="${COPYPASTE_SIGN_IDENTITY:-CopyPaste Local Code Signing}"
KEYCHAIN_PATH="${COPYPASTE_SIGN_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/copy-signing.XXXXXX")"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

identity_exists() {
  /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -F "\"$SIGN_IDENTITY\"" >/dev/null
}

if identity_exists; then
  echo "$SIGN_IDENTITY"
  exit 0
fi

cat >"$TMP_DIR/openssl.cnf" <<EOF
[ req ]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn
x509_extensions = v3_req

[ dn ]
CN = $SIGN_IDENTITY
O = Local Development
OU = Local Code Signing

[ v3_req ]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
EOF

/usr/bin/openssl req \
  -new \
  -newkey rsa:2048 \
  -nodes \
  -x509 \
  -days 3650 \
  -keyout "$TMP_DIR/signing-key.pem" \
  -out "$TMP_DIR/signing-cert.pem" \
  -config "$TMP_DIR/openssl.cnf" >/dev/null 2>&1

/usr/bin/openssl pkcs12 \
  -export \
  -out "$TMP_DIR/signing-identity.p12" \
  -inkey "$TMP_DIR/signing-key.pem" \
  -in "$TMP_DIR/signing-cert.pem" \
  -passout pass: >/dev/null 2>&1

/usr/bin/security import "$TMP_DIR/signing-identity.p12" \
  -k "$KEYCHAIN_PATH" \
  -P "" \
  -A \
  -T /usr/bin/codesign \
  -T /usr/bin/security >/dev/null

/usr/bin/security add-trusted-cert \
  -d \
  -r trustRoot \
  -k "$KEYCHAIN_PATH" \
  "$TMP_DIR/signing-cert.pem" >/dev/null 2>&1 || true

if identity_exists; then
  echo "$SIGN_IDENTITY"
  exit 0
fi

echo "No se pudo crear la identidad local de firma: $SIGN_IDENTITY" >&2
exit 1

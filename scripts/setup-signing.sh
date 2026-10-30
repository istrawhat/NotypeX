#!/usr/bin/env bash
# One-time setup: creates a local self-signed code-signing certificate ("Echo Local Signing")
# in your login keychain. Builds signed with it keep the same identity, so macOS remembers
# Echo's Microphone and Accessibility permissions across rebuilds.
#
# macOS will ask for your password to trust the certificate for code signing.
set -euo pipefail

NAME="Echo Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OPENSSL=/usr/bin/openssl # LibreSSL: its .p12 files import cleanly into the keychain

if security find-identity -p codesigning | grep -q "$NAME"; then
    echo "\"$NAME\" already exists. Nothing to do."
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
EOF

"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
"$OPENSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
    -out "$TMP/echo.p12" -passout pass:echo
security import "$TMP/echo.p12" -k "$KEYCHAIN" -P echo -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP/cert.pem"

# Let codesign use the key without a password prompt on every build.
# (Asks for your Mac login password once, here in the terminal.)
echo "Allowing codesign to use the key without prompting (enter your Mac login password):"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -l "$NAME" "$KEYCHAIN" >/dev/null ||
    echo "Skipped. If macOS asks during builds, click \"Always Allow\"."

echo "Created \"$NAME\". Now run ./scripts/install.sh and grant permissions one last time."

#!/usr/bin/env bash
set -euo pipefail

# Generates a private Android release keystore and a local key.properties file.
# Run once per signing identity, back up the .jks and passwords offline, and
# never commit either file.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEYSTORE="${1:-$ROOT/android/gotit-release.jks}"
PROPERTIES="$ROOT/android/key.properties"

if [[ -e "$KEYSTORE" || -e "$PROPERTIES" ]]; then
  echo "Refusing to overwrite existing signing material." >&2
  echo "Move $KEYSTORE and $PROPERTIES out of the way first." >&2
  exit 1
fi

read -r -s -p "Keystore password: " STORE_PASSWORD
echo
read -r -s -p "Key password (press Enter to reuse): " KEY_PASSWORD
echo
if [[ -z "$KEY_PASSWORD" ]]; then
  KEY_PASSWORD="$STORE_PASSWORD"
fi
read -r -p "Key alias [gotit-release]: " KEY_ALIAS
KEY_ALIAS="${KEY_ALIAS:-gotit-release}"

keytool -genkeypair \
  -v \
  -keystore "$KEYSTORE" \
  -storetype JKS \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -alias "$KEY_ALIAS" \
  -storepass "$STORE_PASSWORD" \
  -keypass "$KEY_PASSWORD" \
  -dname "CN=GotIt, OU=Engineering, O=GotIt, L=Unknown, ST=Unknown, C=CN"

umask 077
cat > "$PROPERTIES" <<EOF
storePassword=$STORE_PASSWORD
keyPassword=$KEY_PASSWORD
keyAlias=$KEY_ALIAS
storeFile=$KEYSTORE
EOF

echo "Created $KEYSTORE and $PROPERTIES"
echo "Back up both files and their passwords offline. They are git-ignored."

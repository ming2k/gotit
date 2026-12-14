#!/usr/bin/env bash
# Uploads Dart split debug information (ELF *.symbols files produced by
# `flutter build ... --split-debug-info=<dir>`) to Sentry so obfuscated release
# stack traces are symbolicated (ADR-0009).
#
# Usage:
#   tool/upload_symbols.sh <symbols-dir> [--required]
#
# Environment:
#   SENTRY_AUTH_TOKEN  token with project:releases scope (never commit it)
#   SENTRY_ORG         organization slug
#   SENTRY_PROJECT     project slug
#   SENTRY_URL         optional, for self-hosted Sentry
#
# Without credentials the upload is skipped with a warning, unless --required
# is given (release CI passes it whenever crash reporting is enabled, because
# unsymbolicated reports of an obfuscated build are unreadable).
#
# Uses `sentry-cli` from PATH, or the pinned npm package via npx.
set -euo pipefail

SENTRY_CLI_NPM_VERSION="2"

dir="${1:-}"
required=false
[ "${2:-}" = "--required" ] && required=true

if [ -z "$dir" ] || [[ "$dir" == --* ]]; then
  echo "usage: $0 <symbols-dir> [--required]" >&2
  exit 64
fi
if [ ! -d "$dir" ] || ! find "$dir" -name '*.symbols' -print -quit | grep -q .; then
  echo "no *.symbols files under $dir; build with --split-debug-info=$dir" >&2
  exit 66
fi

missing=()
for var in SENTRY_AUTH_TOKEN SENTRY_ORG SENTRY_PROJECT; do
  [ -n "${!var:-}" ] || missing+=("$var")
done
if [ "${#missing[@]}" -gt 0 ]; then
  if $required; then
    echo "cannot upload symbols: ${missing[*]} not set" >&2
    exit 78
  fi
  echo "warning: ${missing[*]} not set; skipping symbol upload" >&2
  exit 0
fi

if command -v sentry-cli >/dev/null 2>&1; then
  cli=(sentry-cli)
else
  cli=(npx --yes "@sentry/cli@${SENTRY_CLI_NPM_VERSION}")
fi

echo "Uploading debug files from $dir to $SENTRY_ORG/$SENTRY_PROJECT"
"${cli[@]}" debug-files upload \
  --org "$SENTRY_ORG" \
  --project "$SENTRY_PROJECT" \
  --wait \
  "$dir"

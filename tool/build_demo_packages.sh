#!/usr/bin/env bash
# Rebuilds the bundled demo .ezp packages from tool/demo_packages/<name>/ with
# the in-repo `ezp` toolchain (packages/ezp). Every source is validated before
# it is packed, and the output is byte-for-byte reproducible.
#
# Usage:
#   tool/build_demo_packages.sh           # rebuild assets/demo_packages/*.ezp
#   tool/build_demo_packages.sh --check   # exit 1 if any archive is stale (CI)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/tool/demo_packages"
OUT="$ROOT/assets/demo_packages"

check=()
case "${1:-}" in
  "") ;;
  --check) check=(--check) ;;
  *) echo "usage: $0 [--check]" >&2; exit 64 ;;
esac

cd "$ROOT"
mkdir -p "$OUT"

# ZIP stores DOS timestamps in local time, even for a fixed UTC instant.
# Use the same time zone when generating and checking the bundled fixtures.
export TZ=UTC

status=0
for dir in "$SRC"/*/; do
  name="$(basename "$dir")"
  dart run ezp pack "$dir" -o "$OUT/$name.ezp" "${check[@]}" || status=$?
done

# Archives without a source directory would ship unvalidated content.
for archive in "$OUT"/*.ezp; do
  name="$(basename "$archive" .ezp)"
  if [ ! -d "$SRC/$name" ]; then
    echo "orphan archive without source: $archive" >&2
    status=1
  fi
done

exit "$status"

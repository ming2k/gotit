#!/usr/bin/env bash
# Rebuilds the bundled demo .ezp packages from tool/demo_packages/<name>/.
# Each source directory must contain a valid v2 data.json (and optionally images/).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/tool/demo_packages"
OUT="$ROOT/assets/demo_packages"

mkdir -p "$OUT"

for dir in "$SRC"/*/; do
  name="$(basename "$dir")"
  target="$OUT/$name.ezp"
  rm -f "$target"

  entries=(data.json)
  if [ -d "$dir/images" ]; then
    entries+=(images)
  fi

  ( cd "$dir" && zip -q -r -X "$target" "${entries[@]}" )
  echo "built $name.ezp"
done

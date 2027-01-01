#!/usr/bin/env bash
# Build and validate a local candidate. This command never publishes software.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -ne 0 ]]; then echo "Usage: tool/prepare_release.sh" >&2; exit 64; fi
if [[ ! -s android/key.properties ]]; then
  echo "Configure the existing production signing key in android/key.properties." >&2
  exit 1
fi
version="$(awk '/^version:/ {print $2}' pubspec.yaml)"
tag="v${version%+*}"
revision="$(git rev-parse HEAD)"
tool/check_release_readiness.sh --tag "$tag"
export GOTIT_RELEASE_REVISION="$revision"
umask 077
mkdir -p build/releases
out="$(mktemp -d "$PWD/build/releases/$tag-${revision:0:10}.XXXXXXXX")"
mkdir "$out/github" "$out/private"
apk="gotit-$tag.apk"
aab="gotit-$tag.aab"

build_android() {
  local type="$1" symbols="$out/private/$1-symbols"
  mkdir "$symbols"
  flutter build "$type" --release --flavor prod -t lib/main_prod.dart \
    --obfuscate --split-debug-info="$symbols" \
    --extra-gen-snapshot-options="--save-obfuscation-map=$symbols/obfuscation.map.json"
  test -s "$symbols/obfuscation.map.json"
  # The next build overwrites R8's output, so retain each mapping now.
  cp build/app/outputs/mapping/prodRelease/mapping.txt "$symbols/r8-mapping.txt"
}

build_android apk
cp build/app/outputs/flutter-apk/app-prod-release.apk "$out/github/$apk"
tool/verify_release_apk.sh "$out/github/$apk" "$revision"
build_android appbundle
cp build/app/outputs/bundle/prodRelease/app-prod-release.aab "$out/private/$aab"
bundle="$out/private/$aab"
LC_ALL=C jarsigner -verify "$bundle" > "$out/private/verification.log"
grep -q '^jar verified\.' "$out/private/verification.log"
cert="$(LC_ALL=C keytool -printcert -jarfile "$bundle" | awk '/SHA256: / && !seen++ {print tolower($2)}' | tr -d :)"
[[ -n "$cert" && "$cert" == "$(cat tool/android-release.sha256)" ]] || {
  echo "Unexpected app bundle signing certificate" >&2
  exit 1
}

if [[ "$(git rev-parse HEAD)" != "$revision" || -n "$(git status --porcelain)" ]]; then
  echo "Source changed during the build. Discard this candidate." >&2
  exit 1
fi
(cd "$out/private" && sha256sum "$aab" > "$aab.sha256")
(cd "$out/github" && sha256sum "$apk" > "$apk.sha256")
printf '%s\n' "$revision" > "$out/commit.txt"
echo "Local candidate: $out"

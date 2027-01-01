#!/usr/bin/env bash
# Offline tests of the tag gate. No release, credentials, or network needed.
# Optionally exercise the real Android verifier with a signed candidate.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
mkdir "$fixture/tool" "$fixture/bin"
cp pubspec.yaml "$fixture/"
cp tool/publish_release.sh "$fixture/tool/"
version="$(awk '/^version:/ {print $2}' pubspec.yaml)"
tag="v${version%+*}"
export GH_REPO=example/fixture GITHUB_SHA GITHUB_REF="refs/tags/$tag" GITHUB_EVENT_NAME=push
export GIT_DIR
GIT_DIR="$(git rev-parse --absolute-git-dir)"
GITHUB_SHA="$(git rev-parse HEAD)"
unset GH_TOKEN GITHUB_TOKEN
export PATH="$fixture/bin:$PATH"
cd "$fixture"

# The standalone test uses a tiny fake APK. The real verifier is exercised
# locally after signing by supplying an absolute path to that APK.
if [[ $# -eq 1 && "$1" == /* && -f "$1" ]]; then
  cp "$OLDPWD"/tool/{verify_release_apk.sh,android-release.sha256} tool/
  ln -s "$1" payload
elif [[ $# -eq 0 ]]; then
  printf 'fixture' > payload
  cat > tool/verify_release_apk.sh <<'VERIFY'
#!/usr/bin/env bash
cmp "$1" payload && [[ "$2" == "$GITHUB_SHA" ]]
VERIFY
  chmod +x tool/verify_release_apk.sh
else
  echo "Expected no arguments or one absolute APK path." >&2
  exit 64
fi

name="gotit-$tag.apk"
hash="$(sha256sum payload | cut -d' ' -f1)"
printf '%s  %s\n' "$hash" "$name" > checksum
checksum_hash="$(sha256sum checksum | cut -d' ' -f1)"
jq -n --arg tag "$tag" --arg commit "$GITHUB_SHA" --arg name "$name" \
  --arg apk "$hash" --arg checksum "$checksum_hash" '
  [{id:7, tag_name:$tag, draft:true, prerelease:false, target_commitish:$commit,
    assets:[{id:12, name:($name+".sha256"), size:86, state:"uploaded", digest:("sha256:"+$checksum)},
            {id:11, name:$name, size:7, state:"uploaded", digest:("sha256:"+$apk)}]}]' > fixture.json

cat > bin/gh <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  'api --paginate repos/example/fixture/releases?per_page=100') cat release.json ;;
  'api -H Accept: application/octet-stream repos/example/fixture/releases/assets/11') cat payload ;;
  'api -H Accept: application/octet-stream repos/example/fixture/releases/assets/12') cat checksum ;;
  "api repos/example/fixture/commits/${GITHUB_REF##*/} --jq .sha") echo "${SIMULATED_REMOTE_SHA:-$GITHUB_SHA}" ;;
  'api --method PATCH repos/example/fixture/releases/7 -F draft=false --jq .html_url') echo published >> calls ;;
  *) echo "Unexpected gh invocation" >&2; exit 1 ;;
esac
MOCK
chmod +x bin/gh
[[ "$(command -v gh)" == "$fixture/bin/gh" ]]
reject() {
  jq "$1" fixture.json > release.json
  if tool/publish_release.sh >log 2>&1 || [[ -f calls ]]; then
    echo "Expected publication to be blocked: $1" >&2
    exit 1
  fi
}

GITHUB_EVENT_NAME=workflow_dispatch reject '.'
GITHUB_REF=refs/heads/main reject '.'
reject '[]'
reject '. + .'
reject '.[0].draft=false'
reject '.[0].target_commitish="main"'
reject '.[0].assets[1].name="private.aab"'
reject '.[0].assets += [.[0].assets[0]]'
reject '.[0].assets[1].digest="sha256:wrong"'
SIMULATED_REMOTE_SHA=changed reject '.'
cp fixture.json release.json
tool/publish_release.sh
[[ "$(cat calls)" == published ]]
echo "Offline release workflow checks passed."

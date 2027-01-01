#!/usr/bin/env bash
# Only the tag job invokes this script. Publication is the last API call.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(awk '/^version:/ {print $2}' pubspec.yaml)"
tag="v${version%+*}"
apk="gotit-$tag.apk"
repo="repos/${GH_REPO:?missing GitHub repository}"

if [[ "${GITHUB_EVENT_NAME:-}" != push || "${GITHUB_REF:-}" != "refs/tags/$tag" ||
      "${GITHUB_SHA:-}" != "$(git rev-parse HEAD)" ]]; then
  echo "Publishing requires a push of $tag at the checked-out commit." >&2
  exit 1
fi

# The releases/tags API only returns published releases. The release list
# includes drafts for callers with push access. Never select by title.
read_draft() {
  gh api --paginate "$repo/releases?per_page=100" |
    jq -cse --arg tag "$tag" --arg sha "$GITHUB_SHA" --arg apk "$apk" '
      [ .[][] | select(.tag_name == $tag) ] |
      if length != 1 then error("Expected exactly one staged release for " + $tag) else .[0] end |
      if .draft != true or .prerelease != false or .target_commitish != $sha
      then error("Expected a draft for this exact commit") else . end |
      if ([.assets[].name] | sort) != [$apk, ($apk + ".sha256")] or
          any(.assets[]; .state != "uploaded" or .size <= 0)
      then error("The draft must contain only the signed APK and its checksum") else . end |
      {id, assets: (.assets | sort_by(.name) | map({id, digest, size}))}'
}

draft="$(read_draft)"
work="$(mktemp -d)"
trap 'rm -- "$work/$apk" "$work/$apk.sha256" 2>/dev/null || true; rmdir "$work"' EXIT
for file in "$apk" "$apk.sha256"; do
  if [[ "$file" == "$apk" ]]; then index=0; else index=1; fi
  id="$(jq -er ".assets[$index].id" <<<"$draft")"
  gh api -H 'Accept: application/octet-stream' "$repo/releases/assets/$id" > "$work/$file"
  digest="sha256:$(sha256sum "$work/$file" | cut -d' ' -f1)"
  if [[ "$digest" != "$(jq -er ".assets[$index].digest" <<<"$draft")" ]]; then
    echo "Downloaded asset differs from GitHub's digest for $file." >&2
    exit 1
  fi
done
# Compare the entire checksum file, never follow paths supplied in an asset.
(cd "$work" && sha256sum "$apk" | cmp - "$apk.sha256")
tool/verify_release_apk.sh "$work/$apk" "$GITHUB_SHA"

if [[ "$(gh api "$repo/commits/$tag" --jq .sha)" != "$GITHUB_SHA" ||
      "$(read_draft)" != "$draft" ]]; then
  echo "Tag or draft changed during verification." >&2
  exit 1
fi
gh api --method PATCH "$repo/releases/$(jq -er .id <<<"$draft")" -F draft=false --jq .html_url

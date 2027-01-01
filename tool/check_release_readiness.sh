#!/usr/bin/env bash
# Release gate (ADR-0009): verifies that the working tree is releasable.
#
# Metadata checks (always):
#   - clean git tree (unless --allow-dirty)
#   - pubspec version is MAJOR.MINOR.PATCH+BUILD
#   - tag, when given, is vMAJOR.MINOR.PATCH or vMAJOR.MINOR.PATCH+BUILD and
#     matches pubspec
#   - CHANGELOG.md has a dated "## [MAJOR.MINOR.PATCH] - YYYY-MM-DD" section
#   - BUILD is greater than the build number of the previous release tag
#   - packages/ezp version matches its CHANGELOG and the CLI version constant
# Quality checks (unless --metadata-only):
#   - generated localizations are up to date
#   - formatting, `flutter analyze --fatal-infos`, `flutter test`
#   - ezp package analysis and tests, JSON Schema and demo archives current
#
# Usage:
#   tool/check_release_readiness.sh [--tag vX.Y.Z] [--allow-dirty] [--metadata-only]
# The tag defaults to $GITHUB_REF_NAME when it starts with "v".
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

tag="${GITHUB_REF_NAME:-}"
[[ "$tag" == v* ]] || tag=""
allow_dirty=false
metadata_only=false

while [ $# -gt 0 ]; do
  case "$1" in
    --tag) tag="${2:?--tag needs a value}"; shift 2 ;;
    --allow-dirty) allow_dirty=true; shift ;;
    --metadata-only) metadata_only=true; shift ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

failures=0
pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1" >&2; failures=$((failures + 1)); }
step() { printf '\n== %s\n' "$1"; }

pubspec_version() { sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$1"; }

step "Metadata"

if $allow_dirty; then
  printf '  skip  working tree cleanliness (--allow-dirty)\n'
elif [ -z "$(git status --porcelain)" ]; then
  pass "working tree is clean"
else
  fail "working tree has uncommitted changes (use --allow-dirty to override)"
fi

version="$(pubspec_version pubspec.yaml)"
if [[ "$version" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
  semver="${BASH_REMATCH[1]}"
  build="${BASH_REMATCH[2]}"
  pass "pubspec version $version"
else
  fail "pubspec version \"$version\" is not MAJOR.MINOR.PATCH+BUILD"
  semver=""
  build=""
fi

if [ -n "$tag" ]; then
  if [ "$tag" = "v$semver" ] || [ "$tag" = "v$version" ]; then
    pass "tag $tag matches pubspec"
  else
    fail "tag $tag does not match pubspec version $version"
  fi
fi

if [ -n "$semver" ]; then
  if grep -Eq "^## \[${semver//./\\.}\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$" CHANGELOG.md; then
    pass "CHANGELOG.md has a dated $semver section"
  else
    fail "CHANGELOG.md lacks \"## [$semver] - YYYY-MM-DD\""
  fi
fi

previous_tag="$(git tag --list 'v*' --sort=-v:refname --merged HEAD |
  grep -vx -- "${tag:-__none__}" | head -n 1 || true)"
if [ -n "$build" ] && [ -n "$previous_tag" ]; then
  previous_version="$(git show "$previous_tag:pubspec.yaml" 2>/dev/null |
    sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p')"
  previous_build="${previous_version##*+}"
  if [[ "$previous_build" =~ ^[0-9]+$ ]] && [ "$build" -gt "$previous_build" ]; then
    pass "build $build > $previous_tag build $previous_build"
  elif [[ "$previous_build" =~ ^[0-9]+$ ]]; then
    fail "build $build must exceed $previous_tag build $previous_build (store version codes only increase)"
  fi
fi

ezp_version="$(pubspec_version packages/ezp/pubspec.yaml)"
if grep -q "^## $ezp_version\$" packages/ezp/CHANGELOG.md &&
  grep -q "ezpToolVersion = '$ezp_version'" packages/ezp/lib/src/cli/version.dart; then
  pass "ezp $ezp_version is consistent across pubspec, CHANGELOG, and CLI"
else
  fail "ezp version $ezp_version is missing from packages/ezp/CHANGELOG.md or the CLI constant"
fi

if $metadata_only; then
  [ "$failures" -eq 0 ] && { echo; echo "Release metadata is ready."; exit 0; }
  echo; echo "$failures check(s) failed." >&2; exit 1
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/gotit-release.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run() {
  local label="$1"; shift
  if "$@" >"$work/output.log" 2>&1; then
    pass "$label"
    if [[ "$1" == run_test_suite ]]; then tail -n 1 "$work/output.log"; fi
  else
    fail "$label"
    tail -n 30 "$work/output.log" >&2
  fi
}

run_test_suite() {
  local directory="$1" runner="$2" report="$work/$2.jsonl"
  # A cancelled Flutter test process can exit zero. Require the test
  # runner's successful completion event as well as its exit status.
  (cd "$directory" && "$runner" test --reporter expanded \
    --file-reporter "json:$report") || return 1
  if ! grep -F '"type":"done"' "$report" | grep -F '"success":true' >/dev/null; then
    echo "Missing successful test completion event for $runner." >&2
    return 1
  fi
}

step "Generated sources"
run "flutter pub get" flutter pub get
l10n_before="$(git diff --no-ext-diff -- lib/l10n | sha256sum)"
run "flutter gen-l10n" flutter gen-l10n
if [ "$(git diff --no-ext-diff -- lib/l10n | sha256sum)" = "$l10n_before" ]; then
  pass "generated localizations are up to date"
else
  fail "lib/l10n changed after flutter gen-l10n; commit the regenerated files"
fi
run "ezp JSON Schema is current" dart run ezp schema -o packages/ezp/schema/ezp-v2.schema.json --check
run "demo archives are valid and current" tool/build_demo_packages.sh --check

step "Quality"
run "dart format" dart format --output=none --set-exit-if-changed lib test integration_test packages/ezp
run "flutter analyze --fatal-infos" flutter analyze --fatal-infos
run "ezp: dart analyze --fatal-infos" bash -c 'cd packages/ezp && dart analyze --fatal-infos'
run "ezp: dart test" run_test_suite packages/ezp dart
run "flutter test" run_test_suite . flutter

echo
if [ "$failures" -eq 0 ]; then
  echo "Source checks passed for ${tag:-$version}."
else
  echo "$failures check(s) failed." >&2
  exit 1
fi

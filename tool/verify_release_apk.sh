#!/usr/bin/env bash
# Verify the signed APK itself, both before upload and on the release runner.
set -euo pipefail
export LC_ALL=C

fail() { printf 'APK verification failed: %s\n' "$*" >&2; exit 1; }
[[ $# == 2 ]] || { echo "Usage: $0 <apk-path> <commit-sha>" >&2; exit 64; }
apk=$1
[[ $apk == /* ]] || apk="$PWD/$apk"
[[ -f $apk && -r $apk && -s $apk ]] || fail "missing or empty APK"
[[ $2 =~ ^[0-9a-f]{40}$ ]] || fail "expected a full lowercase Git commit SHA"
root=$(cd "$(dirname "$0")/.." && pwd)

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
tools=
while IFS= read -r dir; do
  [[ ${dir##*/} =~ ^([0-9]+)\.[0-9]+\.[0-9]+$ ]] || continue
  (( BASH_REMATCH[1] >= 35 )) || continue
  if [[ -x $dir/apksigner && -x $dir/zipalign ]]; then
    tools=$dir
    break
  fi
done < <(printf '%s\n' "$sdk"/build-tools/* | sort -Vr)
[[ -n $tools ]] || fail "Android SDK Build Tools 35+ required"
analyzer="$sdk/cmdline-tools/latest/bin/apkanalyzer"
if [[ ! -x $analyzer ]]; then
  analyzer=$(command -v apkanalyzer) || fail "Android SDK Command-line Tools required"
fi

# Public certificate of the verified v1.2.6+12 release. Never trust an
# expected fingerprint supplied with the APK being checked.
certificate=$(cat "$root/tool/android-release.sha256")
[[ $certificate =~ ^[0-9a-f]{64}$ ]] || fail "invalid pinned release certificate"
report=$("$tools/apksigner" verify --verbose --print-certs "$apk") || fail "invalid APK signature"
grep -Fxq 'Number of signers: 1' <<<"$report" || fail "expected exactly one signer"
grep -Eq '^Verified using v(2|3) scheme .*: true$' <<<"$report" || fail "missing APK v2/v3 signature"
# Build Tools 37 labels each signer by scheme instead of signer number.
digests=$(sed -nE 's/^(Signer #[0-9]+|V[0-9.]+ Signer:) certificate SHA-256 digest: ([[:xdigit:]]{64})$/\2/p' <<<"$report" | sort -u)
[[ $digests == "$certificate" ]] || fail "unexpected release signing certificate"
"$tools/zipalign" -c -P 16 4 "$apk" || fail "invalid APK alignment"
echo "Verified release signature and APK alignment."

python3 -I - "$apk" "$2" "$root/pubspec.yaml" "$analyzer" <<'PY'
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile


def require(condition, message):
    if not condition:
        sys.exit("APK verification failed: " + message)


apk, commit, pubspec, analyzer = sys.argv[1:]
versions = re.findall(r"^version:[ \t]+(\d+\.\d+\.\d+)\+(\d+)[ \t]*$",
                      Path(pubspec).read_text(encoding="utf-8"), re.MULTILINE)
require(len(versions) == 1, "expected one version: MAJOR.MINOR.PATCH+BUILD in pubspec.yaml")
version, build = versions[0]
package = "com.hihusky.gotit"
android = "{http://schemas.android.com/apk/res/android}"
manifest = ET.fromstring(subprocess.check_output([analyzer, "manifest", "print", apk]))
require(manifest.tag == "manifest" and manifest.get("package") == package, "wrong application ID")
require(len(manifest.findall("application")) == 1, "expected one application")
app = manifest.find("application")
for flag in ("debuggable", "testOnly"):
    require(app.get(android + flag, "false") == "false", "application is " + flag)
print("Verified production package and non-debuggable application.", flush=True)

# A single direct application metadata entry must carry the literal SHA.
revisions = [item for item in app.findall("meta-data")
             if item.get(android + "name") == package + ".sourceRevision"]
require(len(revisions) == 1 and revisions[0].get(android + "value") == "git-" + commit
        and android + "resource" not in revisions[0].attrib,
        "missing, duplicate or incorrect sourceRevision")
require(manifest.get(android + "versionName") == version, "versionName differs from pubspec.yaml")
require(manifest.get(android + "versionCode") == build
        and manifest.get(android + "versionCodeMajor", "0") == "0",
        "versionCode differs from pubspec.yaml")

with zipfile.ZipFile(apk) as archive:
    names = archive.namelist()
    require(len(names) == len(set(names)), "duplicate ZIP entries")
    require({"classes.dex", "assets/flutter_assets/AssetManifest.bin"} <= set(names),
            "missing application code or Flutter assets")
    require(any(re.fullmatch(r"lib/[^/]+/libapp\.so", name)
                and name.replace("libapp.so", "libflutter.so") in names for name in names),
            "missing compiled Flutter application or engine")
    for name in names:
        path = PurePosixPath(name.lower().replace("\\", "/"))
        require("demo_packages" not in path.parts and path.suffix != ".ezp",
                "bundled demo question bank")
        require(path.name not in {"kernel_blob.bin", "vm_snapshot_data", "isolate_snapshot_data"},
                "Flutter debug snapshot")
        require(not path.name.endswith((".symbols", ".symbols.zip", ".sym", ".dbg", ".debug",
                                        ".pdb", ".map", ".map.json", "mapping.txt"))
                and not any(part.endswith((".dsym", ".debugsymbols", ".obfuscation"))
                            for part in path.parts), "debug symbols or obfuscation map")
        require(path.name != "key.properties" and path.suffix not in {".jks", ".keystore", ".p12"},
                "signing material in APK")
        if path.suffix == ".so":
            # Release libraries still need .dynsym for dynamic linking.
            # Reject the names of full symbol and DWARF debug sections.
            library = archive.read(name)
            require(not any(marker in library for marker in
                            (b"\0.symtab\0", b"\0.debug_info\0", b"\0.zdebug_info\0")),
                    "unstripped native debug symbols")

print(f"Verified {package} {version}+{build} from git-{commit}.")
PY

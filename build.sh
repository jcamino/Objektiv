#!/bin/bash
# usage: build.sh <source dir> <output dir> [xcodebuild settings...]
# Builds Release, then lists the architectures of every Mach-O in the app.
set -uo pipefail
src=$1; out=$2; shift 2
mkdir -p "$out"
cd "$src" || exit 2

echo "::group::pod install"
pod install 2>&1 | tee "$out/pod.log"
echo "::endgroup::"
echo "--- tracked files changed by pod install"
git status --short | tee "$out/git-status.txt"
git diff > "$out/pod-install.diff"

echo "--- architectures the project asks for"
xcodebuild -workspace Objektiv.xcworkspace -scheme Objektiv -configuration Release \
  -showBuildSettings "$@" 2>/dev/null \
  | grep -E '^ +(ARCHS|ARCHS_STANDARD|VALID_ARCHS|ONLY_ACTIVE_ARCH|MACOSX_DEPLOYMENT_TARGET|SDK_VERSION|CODE_SIGN_IDENTITY|ENABLE_HARDENED_RUNTIME) =' | sort -u

xcodebuild -workspace Objektiv.xcworkspace -scheme Objektiv -configuration Release \
  -derivedDataPath "$out/dd" "$@" build > "$out/build.log" 2>&1
code=$?
echo "--- xcodebuild exit $code"
echo "--- errors"
grep -E '(^|[^a-zA-Z-])error:' "$out/build.log" | sort | uniq -c | sort -rn | head -40
echo "--- linker and target warnings"
grep -E 'ld: warning|ignoring file|deployment target|libarclite' "$out/build.log" | sort | uniq -c | sort -rn | head -40
echo "--- compiler warnings in Objektiv's own sources"
grep -E 'warning:' "$out/build.log" | grep -v '/Pods/' | sed -E 's#^.*/src/##' | sort -u > "$out/warnings.txt"
wc -l < "$out/warnings.txt"

app="$out/dd/Build/Products/Release/Objektiv.app"
if [ -d "$app" ]; then
  echo "--- Mach-O files in the app"
  find "$app" -type f | while read -r f; do
    a=$(lipo -archs "$f" 2>/dev/null) && echo "${f#"$app"/}: $a"
  done | tee "$out/archs.txt"
fi
exit $code

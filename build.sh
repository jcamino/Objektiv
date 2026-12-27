#!/bin/bash
# usage: build.sh <source dir> <output dir> [xcodebuild settings...]
# Builds the way the README says to, then lists the architectures of every
# Mach-O in the app. The app ends up in <source dir>/build/Release.
set -uo pipefail
src=$1; mkdir -p "$2"; out=$(cd "$2" && pwd); shift 2
cd "$src" || exit 2

echo "--- architectures the project asks for"
xcodebuild -target Objektiv -showBuildSettings "$@" 2>/dev/null \
  | grep -E '^ +(ARCHS|ARCHS_STANDARD|VALID_ARCHS|ONLY_ACTIVE_ARCH|MACOSX_DEPLOYMENT_TARGET|SDK_VERSION|CODE_SIGN_IDENTITY|ENABLE_HARDENED_RUNTIME|CONFIGURATION|SYMROOT) =' | sort -u

xcodebuild -target Objektiv "$@" > "$out/build.log" 2>&1
code=$?
echo "--- xcodebuild exit $code"
echo "--- errors"
grep -E '(^|[^a-zA-Z-])error:' "$out/build.log" | sort | uniq -c | sort -rn | head -40
echo "--- linker and target warnings"
grep -E 'ld: warning|ignoring file|deployment target|libarclite' "$out/build.log" | sort | uniq -c | sort -rn | head -40
echo "--- compiler warnings, copied libraries and the app's own sources"
grep -E 'warning:' "$out/build.log" | sed -E 's#^.*/src/##' | sort -u > "$out/warnings.txt"
grep -cE '^Objektiv/(MASShortcut|CDEvents)/' "$out/warnings.txt"
grep -cvE '^Objektiv/(MASShortcut|CDEvents)/' "$out/warnings.txt"
echo "--- untracked files after the build"
git status --short | tee "$out/git-status.txt"

app=build/Release/Objektiv.app
if [ -d "$app" ]; then
  echo "--- Mach-O files in the app"
  find "$app" -type f | while read -r f; do
    a=$(lipo -archs "$f" 2>/dev/null) && echo "${f#"$app"/}: $a"
  done | tee "$out/archs.txt"
  echo "--- the shortcut field's texts"
  texts="$app/Contents/Resources/MASShortcut.bundle"
  n=$(find "$texts" -name Localizable.strings | wc -l | tr -d ' ')
  echo "$n languages"
  find "$texts" -name Localizable.strings -print0 | xargs -0 plutil -lint | grep -v ': OK$'
  [ "$n" = 15 ] || { echo "FAIL  expected 15 languages"; code=1; }
fi
exit $code

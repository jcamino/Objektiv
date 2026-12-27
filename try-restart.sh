#!/bin/bash
# usage: bash try-restart.sh
# Tests the PR's app on a Mac that has Objektiv from Homebrew but no Xcode. It puts
# the newly compiled code into a copy of the installed app, whose interface files
# are the same, and runs Tests/check-app.sh on that copy. The installed app is not
# changed. Your settings are saved first and put back at the end.
set -euo pipefail

dir=$HOME/objektiv-test
settings=$HOME/objektiv-settings.plist
id=com.nthloop.Objektiv
installed=$(cd "$(brew --prefix objektiv)/Applications/Objektiv.app" && pwd -P)
app=$dir/Applications/Objektiv.app

if [ "$(osascript -e 'tell application "System Events" to get UI elements enabled')" != true ]; then
  echo "Allow this terminal under System Settings > Privacy & Security > Accessibility, then run this again."
  exit 1
fi

[ -d "$dir/.git" ] || git clone -q -b arm64-support https://github.com/jcamino/Objektiv.git "$dir"
cd "$dir"
git fetch -q origin
git checkout -q --detach origin/arm64-support
echo "Testing $(git log -1 --format='%h %s')"

echo "Compiling"
objects=$(mktemp -d)
includes=(-IObjektiv)
for folder in Objektiv/*/; do includes+=("-I$folder"); done
number=0
while IFS= read -r source; do
  case $source in
    */mozilla/* | */potionfactory/* | */zerokit/*) arc=-fno-objc-arc ;;
    *) arc=-fobjc-arc ;;
  esac
  number=$((number + 1))
  xcrun clang -c -w -Os -std=gnu99 "$arc" -mmacosx-version-min=12.0 -include Objektiv/Objektiv-Prefix.pch \
    "${includes[@]}" "$source" -o "$objects/$number.o"
done < <(git ls-files 'Objektiv/*.m')
echo "Compiled $number files"

rm -rf "$app"
mkdir -p "$dir/Applications"
ditto "$installed" "$app"
xcrun clang -mmacosx-version-min=12.0 "$objects"/*.o -framework Cocoa -framework Carbon -framework CoreServices \
  -framework QuartzCore -framework Security -o "$app/Contents/MacOS/Objektiv"
rm -rf "$objects"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

defaults export "$id" "$settings"
restore() {
  defaults delete "$id" 2>/dev/null || true
  defaults import "$id" "$settings"
  open "$installed"
  echo "Your settings are back and your installed Objektiv is open again."
  echo "Untick and re-tick Launch on Login in its preferences."
}
trap restore EXIT
pkill -x Objektiv || true
sleep 2

echo "Testing the app. Don't touch the mouse or keyboard."
if bash "${CHECK:-Tests/check-app.sh}" "$app"; then echo "ALL PASSED"; else echo "FAILED"; fi

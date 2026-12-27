#!/bin/bash
# usage: users.sh <output dir>
# What a user without Xcode gets from the rehearsal release, and whether macOS
# lets the app open. The last part is the control: the same app, marked as a
# browser download, has to be refused, or the check was not active at all.
set -uo pipefail
mkdir -p "$1"; out=$(cd "$1" && pwd)
fails=0
pass() { echo "PASS  $*" | tee -a "$out/results.txt"; }
fail() { echo "FAIL  $*" | tee -a "$out/results.txt"; fails=$((fails + 1)); }
note() { echo "      $*" | tee -a "$out/results.txt"; }
running() { for _ in $(seq "$1"); do pgrep -x Objektiv >/dev/null && return 0; sleep 1; done; return 1; }

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m), $(brew --version | head -1)"
note "Gatekeeper: $(spctl --status 2>&1)"

# --- take the developer tools away -------------------------------------------
for x in /Applications/Xcode*.app /Library/Developer/CommandLineTools; do
  [ -e "$x" ] && sudo mv "$x" "$x.off"
done
sudo xcode-select --reset 2>/dev/null
if /usr/bin/xcrun --find clang >/dev/null 2>&1; then fail "developer tools are still there"; else pass "no Xcode and no command line tools"; fi

# --- the README's two commands, from the fork's rehearsal branch -------------
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ANALYTICS=1
brew tap nthloop/objektiv https://github.com/jcamino/Objektiv
git -C "$(brew --repository nthloop/objektiv)" fetch -q origin scratch/bottle
git -C "$(brew --repository nthloop/objektiv)" checkout -q -B scratch/bottle FETCH_HEAD
sed -n '/^  url/p; /^  sha256/p; /bottle do/,/^  end/p' "$(brew --repository nthloop/objektiv)/HomebrewFormula/objektiv.rb"
brew install nthloop/objektiv/objektiv || fail "brew install"

app="$(brew --prefix)/opt/objektiv/Applications/Objektiv.app"
receipt="$(brew --prefix)/opt/objektiv/INSTALL_RECEIPT.json"
if jq -e .poured_from_bottle "$receipt" >/dev/null; then pass "installed from the bottle"; else fail "not installed from the bottle"; fi

# --- what macOS knows about the app ------------------------------------------
note "architectures: $(file -b "$app/Contents/MacOS/Objektiv" | grep -oE 'arm64|x86_64' | sort -u | tr '\n' ' ')"
if codesign --verify --strict "$app"; then pass "signature is intact"; else fail "signature is broken"; fi
codesign -dv "$app" 2>&1 | grep -E 'Signature|TeamIdentifier' | while read -r l; do note "$l"; done
if xattr -lr "$app" | grep -i quarantine; then fail "Homebrew marked the app as downloaded"; else pass "no quarantine mark"; fi
note "spctl says: $(spctl --assess --type execute -vv "$app" 2>&1 | tr '\n' ' ')"
note "stapled ticket: $(ls "$app/Contents/CodeResources" 2>/dev/null || echo none)"

# --- open it as a double click would -----------------------------------------
open "$app"
if running 20; then
  sleep 5
  if pgrep -x Objektiv >/dev/null; then pass "opens and keeps running"; else fail "opened, then quit"; fi
else
  fail "did not open"
fi
screencapture -x "$out/1-from-homebrew.png"
pkill -x Objektiv; sleep 2

# --- control: the same app with a browser's mark -----------------------------
mkdir -p "$HOME/Downloads/Applications"
ditto "$app" "$HOME/Downloads/Applications/Objektiv.app"
chmod -R u+w "$HOME/Downloads/Applications/Objektiv.app"
xattr -rw com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$HOME/Downloads/Applications/Objektiv.app"
open "$HOME/Downloads/Applications/Objektiv.app" 2>&1 | head -3
if running 15; then fail "control: the marked copy opened too, so this machine proves nothing"; else pass "control: the marked copy is refused"; fi
sleep 2
screencapture -x "$out/2-marked-as-download.png"
log show --last 2m --style compact --predicate 'process == "syspolicyd" AND eventMessage CONTAINS[c] "objektiv"' 2>/dev/null | tail -30 > "$out/syspolicyd.txt"

echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

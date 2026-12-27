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
# launch <app> <tries>: opens the app and waits for the first line of its own log,
# so its code has really run. A process alone proves nothing if macOS creates it
# first and holds it until the user has answered. The app then asks whether it may
# be the default browser, as it does for every new user, and waits there.
# "open" runs in the background: it does not return while macOS refuses an app.
launch() {
  local since; since=$(date '+%Y-%m-%d %H:%M:%S')
  open "$1" & opener=$!
  for _ in $(seq "$2"); do
    sleep 1
    log show --start "$since" --style compact --predicate 'process == "Objektiv"' 2>/dev/null \
      | grep -c applicationDidFinishLaunching >/dev/null && return 0
  done
  return 1
}
state() { note "process: $(ps -axo pid,stat,flags,comm | grep '[O]bjektiv$' | tr -s ' ' || true)"; }

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m), $(brew --version | head -1)"
note "Gatekeeper: $(spctl --status 2>&1)"

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ANALYTICS=1

# --- take the developer tools away -------------------------------------------
# On Intel, Homebrew refuses to install any formula without the command line
# tools (fatal_preinstall_checks), so only Xcode goes. On Apple silicon nothing
# needs them, and a Mac without them has no Git either.
gone=(/Applications/Xcode*.app)
if [ "$(uname -m)" = arm64 ]; then
  gone+=(/Library/Developer/CommandLineTools)
  brew list git >/dev/null 2>&1 && brew uninstall --ignore-dependencies git
fi
for x in "${gone[@]}"; do [ -e "$x" ] && sudo mv "$x" "$x.off"; done
sudo xcode-select --reset 2>/dev/null
if /usr/bin/xcodebuild -version >/dev/null 2>&1; then fail "Xcode is still there"; else pass "no Xcode"; fi
if [ "$(uname -m)" = arm64 ]; then
  if /usr/bin/xcrun --find clang >/dev/null 2>&1; then fail "command line tools are still there"; else pass "no command line tools"; fi
  if git --version >/dev/null 2>&1; then note "a Git is still there: $(command -v git)"; else pass "no Git"; fi
fi

# --- the README's two commands, from the fork's rehearsal branch -------------
brew tap nthloop/objektiv https://github.com/jcamino/Objektiv
hash -r # brew may just have installed a Git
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
if launch "$app" 30; then
  sleep 5
  if pgrep -x Objektiv >/dev/null; then pass "opens and keeps running"; else fail "opened, then quit"; fi
else
  fail "did not open"
fi
state
screencapture -x "$out/1-from-homebrew.png"

# --- which path does Launch on Login remember --------------------------------
ui() { osascript -e 'tell application "System Events" to tell process "Objektiv"' -e "$1" -e 'end tell' 2>&1; }
ui 'click button "Cancel" of window 1' >/dev/null
sleep 10
bars=$(ui 'return count of menu bars')
ui "click menu bar item 1 of menu bar $bars" >/dev/null; sleep 2
ui "click menu item \"Preferences\" of menu 1 of menu bar item 1 of menu bar $bars" >/dev/null; sleep 3
note "ticking Launch on Login: $(ui 'click checkbox "Launch on Login" of window 1')"
sleep 3
note "login item: $(osascript -e 'tell application "System Events" to get the path of every login item' 2>&1)"
screencapture -x "$out/2-launch-on-login.png"
pkill -x Objektiv; sleep 2

# --- control: the same app with a browser's mark -----------------------------
mkdir -p "$HOME/Downloads/Applications"
ditto "$app" "$HOME/Downloads/Applications/Objektiv.app"
chmod -R u+w "$HOME/Downloads/Applications/Objektiv.app"
xattr -rw com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$HOME/Downloads/Applications/Objektiv.app"
if launch "$HOME/Downloads/Applications/Objektiv.app" 15; then fail "control: the marked copy opened too, so this machine proves nothing"; else pass "control: the marked copy is refused"; fi
state
# What the new workflow's own check, an "open" and then a pgrep, would do here.
if kill -0 "$opener" 2>/dev/null; then note "open is still waiting"; else note "open has returned"; fi
if pgrep -x Objektiv >/dev/null; then note "pgrep finds the refused copy"; else note "pgrep finds nothing"; fi
screencapture -x "$out/3-marked-as-download.png"
kill "$opener" 2>/dev/null
log show --last 2m --style compact --predicate 'process == "syspolicyd" AND eventMessage CONTAINS[c] "objektiv"' 2>/dev/null | tail -30 > "$out/syspolicyd.txt"

echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

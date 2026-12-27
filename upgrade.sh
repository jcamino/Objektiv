#!/bin/bash
# usage: upgrade.sh <output dir>
# Installs the first test release from the fork's tap, upgrades to the second one
# the way a user would, and looks at what the upgrade leaves behind.
set -uo pipefail
mkdir -p "$1"; out=$(cd "$1" && pwd)
formula=jcamino/objektiv/objektiv
first=85f1c5b # the tap's commit with the formula for v0.0.1
fails=0
pass() { echo "PASS  $*" | tee -a "$out/results.txt"; }
fail() { echo "FAIL  $*" | tee -a "$out/results.txt"; fails=$((fails + 1)); }
note() { echo "      $*" | tee -a "$out/results.txt"; }
ui() { osascript -e 'tell application "System Events" to tell process "Objektiv"' -e "$1" -e 'end tell' 2>&1; }
bar() { echo "menu bar item 1 of menu bar $(ui 'return count of menu bars')"; }
menu() { # opens the menu and prints its items
  local b; b=$(bar)
  ui "click $b" >/dev/null; sleep 2
  ui "return name of menu items of menu 1 of $b"
}
pick() { ui "click (first menu item of menu 1 of $(bar) whose name is \"$1\")" >/dev/null; } # from the open menu
start() { # opens the app the way the install message says and waits for its icon
  open "$(brew --prefix)/opt/objektiv/Applications/Objektiv.app"
  for _ in $(seq 60); do sleep 1; [ "$(ui 'return count of menu bars')" -ge 2 ] 2>/dev/null && break; done
}
logins() { osascript -e 'tell application "System Events" to get the path of every login item' 2>&1; }
running() { ps -axo comm | grep '/MacOS/Objektiv$'; }

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m), $(brew --version | head -1)"
# Skips the question about the default browser, which would hold up the start.
defaults write com.nthloop.Objektiv AreWeDefaultAlertSuppress -bool YES

echo "--- the first release, with Launch on Login"
brew tap jcamino/objektiv https://github.com/jcamino/Objektiv 2>&1 | tee "$out/brew.txt"
tap=$(brew --repository jcamino/objektiv)
git -C "$tap" checkout -q "$first"
HOMEBREW_NO_AUTO_UPDATE=1 brew install "$formula" 2>&1 | tee -a "$out/brew.txt"
git -C "$tap" checkout -q -
note "installed: $(brew list --versions objektiv)"
start
note "menu: $(menu)"
pick Preferences; sleep 3
ui 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
note "login items: $(logins)"

echo "--- the upgrade"
brew upgrade "$formula" 2>&1 | tee -a "$out/brew.txt"
now=$(brew list --versions objektiv)
if [ "$now" = "objektiv 0.0.2" ]; then pass "upgraded, and the first release is gone"; else fail "installed after the upgrade: $now"; fi
if jq -e .poured_from_bottle "$(brew --prefix)/opt/objektiv/INSTALL_RECEIPT.json" >/dev/null; then pass "the second release came as a bottle"; else fail "not installed from the bottle"; fi
note "running after the upgrade: $(running)"

echo "--- quit and open again"
menu >/dev/null; pick Quit; sleep 3
if running >/dev/null; then fail "the first release does not quit"; else pass "the first release quits"; fi
start
case "$(running)" in */objektiv/0.0.2/*) pass "the second release runs";; *) fail "running: $(running)";; esac
items=$(menu)
note "menu: $items"
case ", $items," in *", Objektiv,"*) fail "Objektiv is in its own list";; *) pass "Objektiv is not in its own list";; esac
screencapture -x "$out/1-second-release.png"

echo "--- Launch on Login off and on again"
note "login items before: $(logins)"
pick Preferences; sleep 3
ui 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
note "off: $(logins)"
ui 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
now=$(logins)
note "on: $now"
case "$now" in
  *0.0.1*) fail "the first release is still a login item";;
  *0.0.2*) pass "only the second release starts at login";;
  *) fail "no login item";;
esac
screencapture -x "$out/2-login.png"

echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

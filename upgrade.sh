#!/bin/bash
# usage: upgrade.sh <output dir>
# Installs the first test release from the fork's tap, upgrades to the second one
# the way a user would, and looks at what the upgrade leaves behind.
set -uo pipefail
mkdir -p "$1"; out=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
formula=jcamino/objektiv/objektiv
first=85f1c5b # the tap's commit with the formula for v0.0.1
# GitHub's machines turn these two off. On a user's Mac Homebrew updates itself
# first and deletes the old version after an upgrade.
unset HOMEBREW_NO_AUTO_UPDATE HOMEBREW_NO_INSTALL_CLEANUP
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
running() { ps -axo comm | grep '/MacOS/Objektiv$'; }
login_box() { ui 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3; } # in the open preferences
box() { ui 'return value of checkbox "Launch on Login" of window 1'; }
events() { osascript -e 'tell application "System Events" to get the path of every login item' 2>&1; }
# The login item as three parties see it: System Events, the calls Objektiv uses,
# and macOS's own database.
state() { # <when>
  note "[$1] box: $(box) / System Events: $(events)"
  "$here/logins" list | while read -r l; do note "[$1]   $l"; done
  { echo "=== $1"; sudo sfltool dumpbtm 2>&1 | awk 'BEGIN { RS = ""; ORS = "\n\n" } /bjektiv/'; } >> "$out/btm.txt"
}

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m), $(brew --version | head -1)"
clang -fobjc-arc -Wno-deprecated-declarations "$here/logins.m" -framework Cocoa -o "$here/logins" || exit 1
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
menu >/dev/null; pick Preferences; sleep 3
login_box
state "first release, box ticked"

echo "--- the upgrade"
brew upgrade "$formula" 2>&1 | tee -a "$out/brew.txt"
now=$(brew list --versions objektiv)
if [ "$now" = "objektiv 0.0.2" ]; then pass "upgraded, and the first release is gone"; else fail "installed after the upgrade: $now"; fi
if jq -e .poured_from_bottle "$(brew --prefix)/opt/objektiv/INSTALL_RECEIPT.json" >/dev/null; then pass "the second release came as a bottle"; else fail "not installed from the bottle"; fi
note "still running: $(running)"
state "after the upgrade"

echo "--- quit and open again"
menu >/dev/null; pick Quit; sleep 3
if running >/dev/null; then fail "the first release does not quit"; else pass "the first release quits"; fi
start
case "$(running)" in */objektiv/0.0.2/*) pass "the second release runs";; *) fail "running: $(running)";; esac
items=$(menu)
note "menu: $items"
case ", $items," in *", Objektiv,"*) fail "Objektiv is in its own list";; *) pass "Objektiv is not in its own list";; esac
pick Preferences; sleep 3
state "second release opened"

echo "--- Launch on Login off and on again"
login_box; state "box unticked"
login_box; state "box ticked again"
screencapture -x "$out/1-login.png"
case "$(events)" in
  *0.0.1*) fail "the first release is still a login item";;
  *0.0.2*) pass "only the second release starts at login";;
  *) fail "no login item";;
esac

echo "--- experiments: what would work"
login_box
"$here/logins" rm Objektiv | while read -r l; do note "$l"; done
state "every Objektiv item removed"
login_box; state "then ticked in the app"
login_box; "$here/logins" rm Objektiv >/dev/null
note "$("$here/logins" add "$(brew --prefix)/opt/objektiv/Applications/Objektiv.app")"
state "added through Homebrew's fixed path"

log show --last 10m --style compact --predicate 'process == "Objektiv"' > "$out/app.log" 2>/dev/null
echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

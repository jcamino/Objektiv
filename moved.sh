#!/bin/bash
# usage: moved.sh <Objektiv.app> <output dir>
# What a Homebrew upgrade does to Launch on Login, without Homebrew: every version
# gets its own folder, and the old folder goes away while the app is a login item.
set -uo pipefail
app=$1; mkdir -p "$2"; out=$(cd "$2" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
root=$HOME/versions/Cellar/objektiv
id=com.nthloop.Objektiv
fails=0
pass() { echo "PASS  $*" | tee -a "$out/moved.txt"; }
fail() { echo "FAIL  $*" | tee -a "$out/moved.txt"; fails=$((fails + 1)); }
note() { echo "      $*" | tee -a "$out/moved.txt"; }
ui() { osascript -e 'tell application "System Events" to tell process "Objektiv"' -e "$1" -e 'end tell' 2>&1; }
# The app offers to move itself unless its folder is called Applications.
put() { mkdir -p "$root/$1/Applications" && ditto "$app" "$root/$1/Applications/Objektiv.app"; }
start() { # <version>
  open "$root/$1/Applications/Objektiv.app"
  for _ in $(seq 60); do sleep 1; [ "$(ui 'return count of menu bars')" -ge 2 ] 2>/dev/null && break; done
  sleep 2
  case "$(ps -axo comm | grep '/MacOS/Objektiv$')" in */objektiv/"$1"/*) ;; *) fail "version $1 is not the one running";; esac
}
quit() { pkill -x Objektiv; for _ in $(seq 20); do pgrep -x Objektiv >/dev/null || break; sleep 1; done; }
preferences() {
  local icon; icon="menu bar item 1 of menu bar $(ui 'return count of menu bars')"
  ui "click $icon" >/dev/null; sleep 2
  ui "click menu item \"Preferences\" of menu 1 of $icon" >/dev/null; sleep 3
}
box() { # <0 or 1>: clicks Launch on Login and makes sure it then reads that
  ui 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
  local now; now=$(ui 'return value of checkbox "Launch on Login" of window 1')
  [ "$now" = "$1" ] || fail "the box reads $now, not $1"
}
expect() { # <version or none> <what this shows>
  local now; now=$("$here/logins" list | grep '"Objektiv')
  case "$1:$now" in
    none:) pass "$2";;
    none:*) fail "$2";;
    *) if [ "$(wc -l <<<"$now" | tr -d ' ')" = 1 ] && grep -q "/objektiv/$1/Applications/Objektiv.app" <<<"$now"; then pass "$2"; else fail "$2"; fi;;
  esac
  note "login item: ${now:-none}"
}

quit; rm -rf /Applications/Objektiv.app "$root"; "$here/logins" rm Objektiv >/dev/null
defaults delete "$id" 2>/dev/null
# Skips the question about the default browser, which would hold up the start.
defaults write "$id" AreWeDefaultAlertSuppress -bool YES

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m)"
put 1; start 1; preferences; box 1
expect 1 "version 1 starts at login"

put 2; rm -rf "$root/1"; quit; start 2
expect 2 "after an upgrade, version 2 starts at login"

preferences; put 3; rm -rf "$root/2"; box 0; quit; start 3
expect none "turned off between the upgrade and the restart, it stays off"

preferences; box 1
expect 3 "turned on again, version 3 starts at login"

# Homebrew keeps the old version with HOMEBREW_NO_INSTALL_CLEANUP.
put 4; quit; start 4
expect 3 "with version 3 kept after the upgrade, it stays the login item"
quit; start 4
expect 3 "opening version 4 again changes nothing"
preferences; box 0; quit; start 3
expect none "turned off, opening the old version does not turn it on"
preferences; box 1
box 0
expect none "turned off again, nothing starts at login"

box 1; quit; "$here/logins" rm Objektiv >/dev/null; start 3
expect none "removed in System Settings, it does not come back"

quit
echo "failures: $fails" | tee -a "$out/moved.txt"
exit $(( fails > 0 ))

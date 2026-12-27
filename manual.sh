#!/bin/bash
# usage: manual.sh <output dir>
# Runs the hand-test steps on a GitHub Mac, with the same commands and clicks,
# to see that they work and what they show. Unlike the other two scripts, this
# one makes Objektiv the default browser through its own question and opens
# links the normal way, without naming the app.
set -uo pipefail
mkdir -p "$1"; out=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
fails=0
pass() { echo "PASS  $*" | tee -a "$out/results.txt"; }
fail() { echo "FAIL  $*" | tee -a "$out/results.txt"; fails=$((fails + 1)); }
note() { echo "      $*" | tee -a "$out/results.txt"; }
shot() { screencapture -x "$out/$1.png" 2>/dev/null; }
ui() { # <process> <AppleScript>
  osascript -e "tell application \"System Events\" to tell process \"$1\"" -e "$2" -e 'end tell' 2>&1
}
menu() { # <item>: picks it from the menu bar icon's menu, as a user would
  local bar; bar=$(ui Objektiv 'return count of menu bars')
  ui Objektiv "click menu bar item 1 of menu bar $bar" >/dev/null; sleep 2
  ui Objektiv "click (first menu item of menu 1 of menu bar item 1 of menu bar $bar whose name is \"$1\")" >/dev/null
}
icon() { # is the menu bar icon there; the app's own menu bar always counts as one
  local bar; bar=$(ui Objektiv 'return count of menu bars')
  note "menu bars: $bar"
  [ "$bar" -ge 2 ] 2>/dev/null
}
visit() { # <name> <seconds>: opens a link the normal way, prints the browser that asked
  open "http://127.0.0.1:8765/$1"
  for _ in $(seq "$2"); do
    sleep 1
    grep -q "^/$1 " "$out/requests.txt" 2>/dev/null && break
  done
  case "$(grep -m1 "^/$1 " "$out/requests.txt" 2>/dev/null)" in
    *Firefox*) echo Firefox;; *Chrome*) echo Chrome;; *Safari*) echo Safari;; "") echo nobody;; *) echo other;;
  esac
}

note "$(sw_vers -productName) $(sw_vers -productVersion) on $(uname -m), $(brew --version | head -1)"
# The runner's Chrome was never opened, so macOS would ask about it first.
sudo xattr -dr com.apple.quarantine "/Applications/Google Chrome.app" 2>/dev/null
python3 "$here/server.py" "$out/requests.txt" & server=$!

echo "--- step 1: install and open"
brew tap jcamino/objektiv https://github.com/jcamino/Objektiv 2>&1 | tee "$out/brew.txt"
brew install jcamino/objektiv/objektiv 2>&1 | tee -a "$out/brew.txt"
app=$(brew --prefix)/opt/objektiv/Applications/Objektiv.app
if [ -d "$app" ]; then pass "installed"; else fail "not installed"; exit 1; fi
open "$(brew --prefix)/opt/objektiv/Applications/Objektiv.app"
for _ in $(seq 30); do
  sleep 1
  [ "$(ui Objektiv 'return count of windows')" -ge 1 ] 2>/dev/null && break
done
shot 1-first-question
note "first question: $(ui Objektiv 'return name of buttons of window 1')"

echo "--- step 2: is it native"
vmmap "$(pgrep -x Objektiv)" 2>/dev/null | grep 'Code Type' | tee "$out/code-type.txt"
case "$(uname -m) $(cat "$out/code-type.txt")" in
  arm64*ARM64*|x86_64*X86-64*) pass "runs natively";;
  *) fail "not native";;
esac

echo "--- step 3: make it the default browser"
ui Objektiv 'click button "Set as default" of window 1' >/dev/null
for n in 1 2 3 4; do
  sleep 4
  names=$(ui CoreServicesUIAgent 'return name of buttons of windows')
  case "$names" in
    *Objektiv*)
      shot "2-macos-question-$n"
      note "macOS asks: $(ui CoreServicesUIAgent 'return value of static texts of window 1') / buttons: $names"
      ui CoreServicesUIAgent 'click (first button of window 1 whose name contains "Objektiv")' >/dev/null;;
  esac
done
sleep 3
got=$(visit after-default 60)
note "first link after that opened in: $got"
if [ "$got" = Safari ]; then pass "links go through Objektiv to Safari"; else fail "link after Set as default: $got"; fi
shot 3-after-default

echo "--- step 4: switch from the menu"
menu "Google Chrome"
for s in 1 3 5; do sleep 2; shot "4-notification-${s}s"; done
note "selected: $(defaults read com.nthloop.Objektiv BrowserSelected)"
got=$(visit after-menu 60)
if [ "$got" = Chrome ]; then pass "after choosing Chrome in the menu, links open in Chrome"; else fail "link after choosing Chrome: $got"; fi
note "notification windows: $(ui NotificationCenter 'return name of windows')"

echo "--- step 5: hide the menu bar icon"
menu Preferences; sleep 3
if icon; then pass "icon is there"; else fail "no icon"; fi
note "ticked: $(ui Objektiv 'click checkbox "Autohide Status Bar Icon" of window 1')"
sleep 14
if icon; then fail "icon still there after 14 s"; else pass "icon gone after 14 s"; fi
shot 5-icon-hidden
open "$app"; sleep 3
if icon; then pass "opening the app again brings the icon back"; else fail "icon did not come back"; fi
ui Objektiv 'click checkbox "Autohide Status Bar Icon" of window 1' >/dev/null

echo "--- step 6: Launch on Login"
ui Objektiv 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
note "login items: $(osascript -e 'tell application "System Events" to get the path of every login item' 2>&1)"
shot 6-login
ui Objektiv 'click checkbox "Launch on Login" of window 1' >/dev/null; sleep 3
note "login items after unticking: $(osascript -e 'tell application "System Events" to get the path of every login item' 2>&1)"

echo "--- step 7: clean up"
menu Quit; sleep 3
if pgrep -x Objektiv >/dev/null; then fail "still running after Quit"; else pass "Quit works"; fi
brew uninstall jcamino/objektiv/objektiv 2>&1 | tee -a "$out/brew.txt"
brew untap jcamino/objektiv 2>&1 | tee -a "$out/brew.txt"
if [ -e "$app" ] || brew tap | grep -q objektiv; then fail "something is left"; else pass "app and tap are gone"; fi
note "trust list: $(cat ~/.homebrew/trust.json 2>/dev/null | tr -d '\n ')"
sleep 5
note "with Objektiv gone and nothing else changed, links open in: $(visit after-uninstall 45)"
shot 7-after-uninstall

kill "$server" 2>/dev/null
log show --last 15m --style compact --predicate 'process == "Objektiv"' > "$out/app.log" 2>/dev/null
log show --last 15m --style compact --predicate '(process == "usernoted" OR process == "NotificationCenter") AND eventMessage CONTAINS[c] "nthloop"' 2>/dev/null | tail -60 > "$out/notifications.log"
echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

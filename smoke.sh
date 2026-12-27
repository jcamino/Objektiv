#!/bin/bash
# usage: smoke.sh <Objektiv.app> <output dir>
# Drives the real app in the runner's GUI session and reports PASS/FAIL per
# feature. Exits non-zero if anything failed.
set -uo pipefail
app=$1; out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
id=com.nthloop.Objektiv
fails=0
pass() { echo "PASS  $*" | tee -a "$out/results.txt"; }
# Every failure also records what the app was doing at that moment.
fail() {
  echo "FAIL  $*" | tee -a "$out/results.txt"; fails=$((fails + 1))
  [ -n "${pid:-}" ] && sample "$pid" 1 -mayDie -file "$out/sample-$fails.txt" >/dev/null 2>&1
}
note() { echo "      $*" | tee -a "$out/results.txt"; }
shot() { screencapture -x "$out/$1.png" 2>/dev/null || note "screencapture failed for $1"; }
ui()   { osascript -e "tell application \"System Events\" to tell process \"Objektiv\"" -e "$1" -e "end tell" 2>&1; }

{ sw_vers; uname -m; csrutil status; } | tee "$out/system.txt"
note "Rosetta usable on this machine: $(arch -x86_64 /usr/bin/true 2>/dev/null && echo yes || echo no)"

# --- control: how fast is this machine at icons ------------------------------
# The app loads the selected browser's icon while it starts, so it can only be as
# quick as macOS is here.
perl -e 'alarm shift; exec @ARGV' 900 "$here/icon-time" /Applications/Safari.app "/Applications/Google Chrome.app" \
  /Applications/Firefox.app "/Applications/Microsoft Edge.app" | while read -r l; do note "$l"; done

# --- install and start -------------------------------------------------------
pkill -x Objektiv 2>/dev/null; sleep 1
rm -rf /Applications/Objektiv.app
ditto "$app" /Applications/Objektiv.app
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Objektiv.app
defaults delete "$id" 2>/dev/null
# Skips the "make me the default browser" modal, which would block the test.
defaults write "$id" AreWeDefaultAlertSuppress -bool YES
since=$(date '+%Y-%m-%d %H:%M:%S')
applog() { log show --start "$since" --style compact --predicate 'process == "Objektiv"' 2>/dev/null; }
open /Applications/Objektiv.app
ready=
for _ in $(seq 100); do
  sleep 2
  pid=$(pgrep -x Objektiv) && applog | grep -c 'applicationDidFinishLaunching :: finish' >/dev/null && ready=yes && break
done
note "launch, by the app's own log: $(applog | grep -o '[0-9:.]* Df .*applicationDidFinishLaunching.*' | sed -E 's/ Df [^ ]+//' | tr '\n' ' ')"
[ -n "$ready" ] || fail "app did not finish launching"
if [ -z "${pid:-}" ] || ! kill -0 "$pid" 2>/dev/null; then
  fail "app did not stay running"
  log show --last 2m --style compact --predicate 'eventMessage CONTAINS "Objektiv"' > "$out/system.log" 2>/dev/null
  cp ~/Library/Logs/DiagnosticReports/Objektiv* "$out/" 2>/dev/null
  exit 1
fi
pass "app launched and is still running"

# --- native or translated ----------------------------------------------------
# P_TRANSLATED (0x20000) is set on processes running under Rosetta.
flags=$(ps -o flags= -p "$pid" | tr -d ' ')
code=$(vmmap "$pid" 2>/dev/null | awk -F: '/^Code Type/ {gsub(/^ +/, "", $2); print $2}')
note "process code type: ${code:-unknown}, ps flags 0x$flags"
if (( 0x$flags & 0x20000 )); then fail "running under Rosetta"; else pass "running natively on $(uname -m)"; fi

# --- links go to the selected browser ----------------------------------------
python3 "$here/server.py" "$out/requests.txt" & server=$!
sleep 1
for b in com.apple.Safari com.google.Chrome org.mozilla.firefox; do
  [ -n "$(mdfind "kMDItemCFBundleIdentifier == '$b'" 2>/dev/null | head -1)" ] || [ "$b" = com.apple.Safari ] \
    || ls -d /Applications/*.app | grep -qiE "$(echo "${b##*.}")" || { note "$b not installed, skipped"; continue; }
  # The runner's Chrome and Firefox were never opened, so macOS asks about them.
  case "$b" in
    com.google.Chrome) sudo xattr -dr com.apple.quarantine "/Applications/Google Chrome.app" 2>&1 | head -2;;
    org.mozilla.firefox) sudo xattr -dr com.apple.quarantine /Applications/Firefox.app 2>&1 | head -2;;
  esac
  defaults write "$id" BrowserSelected -string "$b"
  open -b "$id" "http://127.0.0.1:8765/via-$b"
  ua=""
  for _ in $(seq 45); do
    ua=$(grep -F "/via-$b " "$out/requests.txt" 2>/dev/null | head -1) && [ -n "$ua" ] && break
    osascript -e 'tell application "System Events" to tell process "CoreServicesUIAgent" to click button "Open" of window 1' >/dev/null 2>&1 \
      && note "answered the macOS prompt about $b"
    sleep 1
  done
  if [ -n "$ua" ]; then pass "link routed to $b"; note "$ua"; else fail "link never reached $b"; fi
done
shot 1-after-links
kill "$server" 2>/dev/null
osascript -e 'quit app "Safari"' -e 'quit app "Google Chrome"' -e 'quit app "Firefox"' >/dev/null 2>&1
defaults write "$id" BrowserSelected -string com.apple.Safari

# --- status item and its menu ------------------------------------------------
# The app's own menu bar comes first (its item 1 is the Apple menu), the status
# items come last.
bars=$(ui 'return count of menu bars')
note "menu bars seen: $bars"
icon="menu bar item 1 of menu bar $bars"
ui "click $icon" > "$out/menu-click.txt"
sleep 2
items=$(ui "return name of menu items of menu 1 of $icon")
echo "$items" > "$out/menu-items.txt"
note "menu: $items"
case "$items" in *Safari*Preferences*Quit*) pass "status menu lists browsers";; *) fail "status menu";; esac
shot 2-menu
own() { # <menu items> <when>: Objektiv must not offer itself as a browser
  case ", $1," in *", Objektiv,"*) fail "Objektiv is in its own list, $2";; *) pass "Objektiv is not in its own list, $2";; esac
}
note "IDs from macOS: $("$here/handlers")"
own "$items" "before it is the default browser"

# --- preferences window, hotkey recorder -------------------------------------
ui "click menu item \"Preferences\" of menu 1 of $icon" > "$out/prefs-click.txt"
sleep 3
wins=$(ui 'return name of windows')
case "$wins" in *Preferences*) pass "preferences window opens";; *) fail "preferences window: $wins";; esac
shot 3-preferences
ui 'return {position, size} of window 1' > "$out/prefs-frame.txt"
ui 'return entire contents of window 1' > "$out/prefs-tree.txt"

# --- the hotkey opens the overlay --------------------------------------------
"$here/hotkey-default" "$id" BrowserSelectorHotkey && note "hotkey stored as control-option-command-B"
sleep 2
osascript -e 'tell application "System Events" to keystroke "b" using {control down, option down, command down}' 2>&1
sleep 2
wins=$("$here/overlay-visible" "$pid")
note "overlay: $wins"
case "$wins" in visible*) pass "hotkey opens the overlay";; *) fail "hotkey did not open the overlay";; esac
shot 4-overlay

# --- pressing 2 in the overlay switches browser ------------------------------
before=$(defaults read "$id" BrowserSelected)
osascript -e 'tell application "System Events" to keystroke "2"' 2>&1
sleep 2
after=$(defaults read "$id" BrowserSelected)
if [ "$before" != "$after" ]; then pass "overlay key 2 switched $before -> $after"; else fail "overlay key 2 did not switch (still $after)"; fi
shot 5-after-switch

# --- launch at login ---------------------------------------------------------
logins() { osascript -e 'tell application "System Events" to get the path of every login item' 2>&1; }
defaults write "$id" BrowserSelectorStartAtLogin -bool NO
note "login items before: $(logins)"
box=$(ui 'click checkbox "Launch on Login" of window 1')
sleep 3
now=$(logins)
note "login items after ticking the box: $now ($box)"
case "$now" in *Objektiv.app*) pass "launch at login registers";; *) fail "launch at login did not register";; esac
ui 'click checkbox "Launch on Login" of window 1' >/dev/null
sleep 3
now=$(logins)
case "$now" in *Objektiv.app*) fail "launch at login did not unregister: $now";; *) pass "launch at login unregisters";; esac

# --- /Applications watcher ---------------------------------------------------
count() { log show --last 10m --style compact --predicate "process == \"Objektiv\" AND eventMessage CONTAINS \"Find browsers\"" 2>/dev/null | grep -c 'Find browsers'; }
n1=$(count); mkdir "/Applications/objektiv-probe-$$"; sleep 8; n2=$(count); rmdir "/Applications/objektiv-probe-$$"
if [ "$n2" -gt "$n1" ]; then pass "/Applications changes trigger a rescan"; else fail "/Applications change ignored ($n1 -> $n2)"; fi

if kill -0 "$pid" 2>/dev/null; then pass "same process still alive at the end"; else fail "app died during the test"; fi

# --- its own list once it is the default browser -----------------------------
# macOS then gives the app its own ID a second time, as the default handler. It
# becomes the default through its own question, as it does for a real user.
restart() { # <count of what> <how many>: waits until the app shows that many
  pkill -x Objektiv; sleep 2; open /Applications/Objektiv.app
  for _ in $(seq 90); do sleep 1; [ "$(ui "return count of $1")" -ge "$2" ] 2>/dev/null && break; done
  pid=$(pgrep -x Objektiv)
}
menu() { # opens the menu and prints its items
  bars=$(ui 'return count of menu bars'); icon="menu bar item 1 of menu bar $bars"
  ui "click $icon" >/dev/null; sleep 2
  ui "return name of menu items of menu 1 of $icon"
}
defaults write "$id" AreWeDefaultAlertSuppress -bool NO
restart windows 1
ui 'click button "Set as default" of window 1' >/dev/null
for _ in 1 2 3 4; do
  sleep 4
  osascript -e 'tell application "System Events" to tell process "CoreServicesUIAgent" to click (first button of window 1 whose name contains "Objektiv")' >/dev/null 2>&1
done
restart 'menu bars' 2
ids=$("$here/handlers")
note "IDs from macOS: $ids"
if grep -qi 'default: com.nthloop.objektiv' <<<"$ids"; then pass "Objektiv is the default browser"; else fail "Objektiv did not become the default browser"; fi
items=$(menu)
note "menu: $items"
own "$items" "as the default browser"
shot 6-default-browser

log show --last 15m --style compact --predicate 'process == "Objektiv"' > "$out/app.log" 2>/dev/null
grep -iE 'exception|deprecat|unarchiv|unknown class|error' "$out/app.log" | sed -E 's/^[^ ]+ [^ ]+ +//' | sort | uniq -c | sort -rn | head -20 | tee "$out/app-errors.txt"

# --- what choosing Objektiv in its own list does -----------------------------
# Only the old code offers it. This is a look at how bad it is, not a check.
case ", $items," in *", Objektiv,"*)
  python3 "$here/server.py" "$out/requests-self.txt" & server=$!
  sleep 1
  bars=$(ui 'return count of menu bars'); icon="menu bar item 1 of menu bar $bars"
  ui "click (first menu item of menu 1 of $icon whose name is \"Objektiv\")" >/dev/null; sleep 2
  note "chosen in the menu: $(defaults read "$id" BrowserSelected)"
  cpu() { ps -o time= -p "$pid" | tr -d ' '; }
  opened() { grep -c '^/self ' "$out/requests-self.txt" 2>/dev/null; }
  before=$(cpu); open "http://127.0.0.1:8765/self"; sleep 20
  note "20 s after opening a link: loaded $(opened) times, Objektiv's CPU time $before -> $(cpu)"
  shot 7-chose-itself
  defaults write "$id" BrowserSelected -string com.apple.Safari; sleep 30
  note "30 s after choosing Safari again: loaded $(opened) times, CPU time $(cpu)"
  kill "$server" 2>/dev/null;;
esac
cp ~/Library/Logs/DiagnosticReports/Objektiv* "$out/" 2>/dev/null
echo "failures: $fails" | tee -a "$out/results.txt"
exit $(( fails > 0 ))

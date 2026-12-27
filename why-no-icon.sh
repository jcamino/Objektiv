#!/bin/bash
# usage: bash why-no-icon.sh
# Run after try-restart.sh. Opens the same test copy with fresh settings and prints
# what it does and what macOS shows of it. Saves your settings and puts them back.
set -uo pipefail

app=$HOME/objektiv-test/Applications/Objektiv.app
settings=$HOME/objektiv-settings.plist
id=com.nthloop.Objektiv
installed=$(cd "$(brew --prefix objektiv)/Applications/Objektiv.app" && pwd -P)
log=$(mktemp)
[ -d "$app" ] || { echo "Run try-restart.sh first."; exit 1; }

look() { # <process id>: everything System Events sees, with its errors
  echo "menu bars, by process ID:"
  osascript -e "tell application \"System Events\" to tell (first application process whose unix id is $1)" \
    -e 'return count of menu bars' -e 'end tell' 2>&1
  echo "menu bars, by name:"
  osascript -e 'tell application "System Events" to tell process "Objektiv"' \
    -e 'return count of menu bars' -e 'end tell' 2>&1
  echo "windows and top-level elements:"
  osascript -e "tell application \"System Events\" to tell (first application process whose unix id is $1)" \
    -e 'return {name of windows, class of UI elements, role of UI elements}' -e 'end tell' 2>&1
}

echo "== your installed Objektiv, running now"
sw_vers -productVersion
pid=$(pgrep -x Objektiv | head -1)
if [ -n "$pid" ]; then ps -o pid=,comm= -p "$pid"; look "$pid"; else echo "not running"; fi

defaults export "$id" "$settings"
restore() {
  pkill -x Objektiv
  sleep 1
  defaults delete "$id" 2>/dev/null
  defaults import "$id" "$settings"
  open "$installed"
  rm -f "$log"
  echo "Your settings are back."
}
trap restore EXIT
pkill -x Objektiv
sleep 2
defaults delete "$id" 2>/dev/null
defaults write "$id" AreWeDefaultAlertSuppress -bool YES

echo "== the test copy"
open -n --stdout "$log" --stderr "$log" "$app"
sleep 20
pid=$(pgrep -x Objektiv | head -1)
if [ -n "$pid" ]; then
  ps -o pid=,stat=,comm= -p "$pid"
  look "$pid"
  echo "main thread:"
  sample "$pid" 1 -mayDie 2>/dev/null | sed -n '/Call graph/,/^ *+ *[0-9]* Thread_/p' | cut -c1-150 | head -45
else
  echo "it is not running any more"
  find ~/Library/Logs/DiagnosticReports -name 'Objektiv*' -mmin -10 -print -exec grep -m 8 -E '"(type|signal|indicator|reason)"|symbol' {} \;
fi
echo "what the app logged:"
cut -c1-220 "$log" | tail -40

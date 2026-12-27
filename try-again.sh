#!/bin/bash
# usage: bash try-again.sh
# First: does asking System Events about the app too early spoil later answers?
# Then: the full test again, with a pause before the first question.
set -uo pipefail

raw=https://raw.githubusercontent.com/jcamino/Objektiv/scratch/ci
dir=$HOME/objektiv-test
app=$dir/Applications/Objektiv.app
settings=$HOME/objektiv-settings.plist
id=com.nthloop.Objektiv
installed=$(cd "$(brew --prefix objektiv)/Applications/Objektiv.app" && pwd -P)
[ -d "$app" ] || { echo "Run try-restart.sh first."; exit 1; }

curl -fsSL "$raw/try-restart.sh" -o "$dir/.git/try-restart.sh" || exit 1
curl -fsSL "$raw/check-app.sh" -o "$dir/.git/check-app.sh" || exit 1

bars() { # <process id>
  osascript -e "tell application \"System Events\" to tell (first application process whose unix id is $1)" \
    -e 'return count of menu bars' -e 'end tell' 2>&1 | cut -c1-140
}
start() { # sets pid as soon as the process exists
  pkill -x Objektiv
  sleep 2
  open -n "$app"
  pid=
  until [ -n "$pid" ]; do pid=$(pgrep -x Objektiv | head -1); done
}

defaults export "$id" "$settings"
defaults delete "$id" 2>/dev/null
defaults write "$id" AreWeDefaultAlertSuppress -bool YES

echo "== asking at once, then every second"
start
for second in $(seq 0 15); do echo "$second: $(bars "$pid")"; sleep 1; done
echo "after restarting System Events:"
killall "System Events"
sleep 2
bars "$pid"

echo "== asking for the first time after 5 seconds"
start
sleep 5
bars "$pid"

pkill -x Objektiv
sleep 1
defaults delete "$id" 2>/dev/null
defaults import "$id" "$settings"
open "$installed"
sleep 3

echo "== the full test, with the pause"
CHECK="$dir/.git/check-app.sh" bash "$dir/.git/try-restart.sh"

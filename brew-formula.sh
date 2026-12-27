#!/bin/bash
# usage: brew-formula.sh <source dir>
# Installs the formula from the branch under test the way a user would once it
# is merged, then checks and starts the installed app.
set -euo pipefail
src=$(cd "$1" && pwd)
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ANALYTICS=1
work=$(mktemp -d)
git clone -q "$src" "$work/tap"
cd "$work/tap"
git checkout -q -B under-test "$(git -C "$src" rev-parse HEAD)"

# The formula builds upstream's master, which does not have the change yet.
sed -i '' "s#https://github.com/nthloop/Objektiv.git\", branch: \"master\"#file://$work/tap\", using: :git, branch: \"under-test\"#" HomebrewFormula/objektiv.rb
grep -q "file://$work/tap" HomebrewFormula/objektiv.rb
git -c user.name=ci -c user.email=ci@example.invalid commit -qam "Build the branch under test"

brew tap nthloop/objektiv "$work/tap"
brew install --HEAD --verbose nthloop/objektiv/objektiv
brew test --verbose nthloop/objektiv/objektiv
brew audit --strict nthloop/objektiv/objektiv
brew style nthloop/objektiv/objektiv

app="$(brew --prefix)/opt/objektiv/Applications/Objektiv.app"
xattr -r "$app" | grep -i quarantine && { echo "FAIL  the app is quarantined"; exit 1; }
open "$app"
sleep 10
if pgrep -x Objektiv; then
  echo "ok    the installed app is running"
else
  echo "FAIL  the installed app is not running"
  exit 1
fi

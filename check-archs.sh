#!/bin/bash
# usage: check-archs.sh <Some.app>
# Fails if any Mach-O inside the bundle lacks an arm64 slice, because one
# Intel-only binary is enough for macOS to need Rosetta for the app.
set -uo pipefail
app=$1
[ -d "$app" ] || { echo "FAIL  no app at $app"; exit 2; }
bad=0; n=0
while read -r f; do
  archs=$(lipo -archs "$f" 2>/dev/null) || continue
  n=$((n + 1))
  case " $archs " in
    *" arm64 "*) echo "ok    ${f#"$app"/}: $archs" ;;
    *) echo "FAIL  ${f#"$app"/}: $archs"; bad=$((bad + 1)) ;;
  esac
done < <(find "$app" -type f)
echo "$n Mach-O files, $bad without arm64"
[ "$n" -gt 0 ] && [ "$bad" -eq 0 ]

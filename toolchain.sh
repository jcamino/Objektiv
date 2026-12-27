#!/bin/bash
# Prints what this runner can build for.
set -uo pipefail
sw_vers
uname -m
echo "pod $(pod --version)"
for x in /Applications/Xcode_*.app; do
  [ -L "$x" ] && continue
  export DEVELOPER_DIR="$x/Contents/Developer"
  sdk=$(xcrun --sdk macosx --show-sdk-path 2>/dev/null) || continue
  python3 - "$x" "$sdk/SDKSettings.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[2]))
m = s["SupportedTargets"]["macosx"]
print(sys.argv[1].split("/")[-1], "SDK", s["Version"],
      "| min target", m.get("MinimumDeploymentTarget"),
      "| archs", m.get("Archs"),
      "| oldest valid", (m.get("ValidDeploymentTargets") or ["?"])[0])
PY
done
unset DEVELOPER_DIR
xcodebuild -version
xcrun clang --version | head -1

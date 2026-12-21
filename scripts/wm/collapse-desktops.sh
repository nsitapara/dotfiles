#!/bin/bash
# Leave one macOS desktop per display before AeroSpace starts.
#
# AeroSpace keeps all its workspaces on a single desktop per display. A window
# on any other desktop is listed in its workspace but never drawn, and the
# yabai setup creates three desktops per display. Mission Control (opened only
# when a display has extra desktops) removes them and moves their windows over.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

extra=$(defaults export com.apple.spaces - | /usr/bin/python3 -c '
import plistlib, sys
monitors = plistlib.loads(sys.stdin.buffer.read())["SpacesDisplayConfiguration"]["Management Data"]["Monitors"]
# type 0 is a desktop; full-screen apps have their own Spaces and are left alone.
print(sum(max(0, len([s for s in m.get("Spaces", []) if s.get("type", 0) == 0]) - 1) for m in monitors))
')
[ "$extra" -gt 0 ] || exit 0
osascript "$HERE/collapse-desktops.applescript"

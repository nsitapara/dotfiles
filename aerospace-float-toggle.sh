#!/bin/bash
set -euo pipefail
# One Accessibility script per keypress; no watcher or persistent process.
aerospace=/opt/homebrew/bin/aerospace
before=$("$aerospace" list-windows --focused --format '%{window-id} %{window-layout}' 2>/dev/null || true)
status=0
/usr/bin/osascript -l JavaScript "$HOME/dotfiles/aerospace-float-toggle.js" || status=$?
# A window that stops floating lands at the end of the workspace; give it its bsp spot.
if [ "$status" = 0 ] && [ "${before#* }" = floating ]; then
    /usr/bin/python3 "$HOME/dotfiles/aerospace-place.py" tile "${before%% *}" || true
fi
# Update the pill badge and float chip now rather than at the poller's next pass.
sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
exit "$status"

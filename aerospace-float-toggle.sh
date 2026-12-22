#!/bin/bash
set -euo pipefail
# One Accessibility script per keypress; no watcher or persistent process.
status=0
/usr/bin/osascript -l JavaScript "$HOME/dotfiles/aerospace-float-toggle.js" || status=$?
# Update the pill badge and float chip now rather than at the poller's next pass.
sketchybar --trigger aerospace_windows_change >/dev/null 2>&1 || true
exit "$status"

#!/bin/bash
# Resize the focused window: AXIS (width|height) by DELTA pixels.
# AeroSpace's resize refuses floating windows (AeroSpace issue #9), and a config
# expression cannot branch to exec-and-forget, so this picks the path: native
# resize for tiles, wm-resize.py (Accessibility, grows from the right or bottom
# edge as under yabai) for floating windows.
set -euo pipefail
axis=${1:?width or height}
delta=${2:?pixels, e.g. 32 or -32}
aerospace=/opt/homebrew/bin/aerospace
if [ "$("$aerospace" list-windows --focused --format '%{window-layout}' 2>/dev/null)" = floating ]; then
    exec /usr/bin/python3 "$HOME/dotfiles/wm-resize.py" --aerospace "$axis" "$delta"
fi
case "$delta" in -*) step=$delta ;; *) step=+$delta ;; esac
exec "$aerospace" resize "$axis" "$step"

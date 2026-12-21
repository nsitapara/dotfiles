#!/bin/bash
# Place a new tiled window the way yabai's bsp layout did on the desk: two
# windows sit side by side, and a third splits the right-hand one, leaving one
# large window on the left and two stacked on the right. AeroSpace would add
# the third as another equal column instead.
#
# Run from the catch-all on-window-detected callback, which sets
# AEROSPACE_WINDOW_ID. A window that lands inside an existing stack, or on a
# workspace with fewer than three tiled windows, is left where AeroSpace put it.
wid=${AEROSPACE_WINDOW_ID:?Run from an AeroSpace on-window-detected callback}
aero=/opt/homebrew/bin/aerospace

# The callback can fire before the window is in a workspace tree.
for _ in $(seq 20); do
    info=$("$aero" list-windows --all --format '%{window-id}|%{workspace}|%{window-layout}' |
        awk -F'|' -v id="$wid" '$1 == id')
    [ -n "$info" ] && break
    sleep 0.05
done
IFS='|' read -r _ workspace layout <<< "$info"

# Only a new top-level column on a landscape (horizontal) workspace.
[ "$layout" = h_tiles ] || exit 0
tiled=$("$aero" list-windows --workspace "$workspace" --format '%{window-layout}' | grep -vc floating)
[ "$tiled" -ge 3 ] || exit 0
"$aero" join-with --window-id "$wid" left

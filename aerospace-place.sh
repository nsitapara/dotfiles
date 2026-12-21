#!/bin/bash
# Place a new tiled window the way yabai's bsp layout did: it splits the window
# it opened next to (the focused one) in half, alternating side by side and top
# and bottom, so each new window is smaller than the last. AeroSpace would add
# it as another equal column or row instead.
#
# AeroSpace puts the new window right after the focused one in the same
# container. Joining it with that neighbour gives the pair their own container
# of the opposite orientation, which AeroSpace's normalization keeps: every
# container holds two nodes and orientations alternate down the tree.
#
# Run from the catch-all on-window-detected callback, which sets
# AEROSPACE_WINDOW_ID. The first two windows on a workspace stay side by side.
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

case "$layout" in
    h_tiles) toward=left ;;  # side by side: the neighbour is on the left
    v_tiles) toward=up ;;    # stacked: the neighbour is above
    *) exit 0 ;;             # floating, accordion or not placed
esac
tiled=$("$aero" list-windows --workspace "$workspace" --format '%{window-layout}' | grep -vc floating)
[ "$tiled" -ge 3 ] || exit 0
"$aero" join-with --window-id "$wid" "$toward"

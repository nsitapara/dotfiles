#!/bin/bash
# Background poller: force an AeroSpace refresh every 0.5s so re-tiling after
# window creation/destruction never visibly stalls. Companion to
# aerospace-retile.sh (event-driven, instant when AeroSpace's events fire) —
# this covers the cases where AeroSpace's own async event pipeline is the thing
# that's delayed, which no event hook can beat.
# Started by wm.sh as the launchd job local.dotfiles.aerospace-poll. Keep it
# even after https://github.com/nikitabobko/AeroSpace/issues/1615 is fixed: its
# window watch also drives the bsp splits, unminimize and the bar badges.
#
# Skips polling while a video app is frontmost: each refresh makes the focused
# app answer AX queries, which stutters playback. lsappinfo asks launchservicesd
# (not the app itself), so the check is free for the video app.

SKIP_FRONTMOST="com.nuvio.media.desktop"

LOCK="${TMPDIR:-/tmp}/aerospace-poll.pid"
/usr/bin/shlock -f "$LOCK" -p $$ || exit 0
watcher=
trap 'rm -f "$LOCK"; [ -z "$watcher" ] || kill "$watcher" 2>/dev/null' EXIT
trap 'exit 0' TERM INT

while true; do
    sleep 0.5
    # wm.sh runs this as a launchd job and removes it when AeroSpace stops.
    # While AeroSpace restarts, wait rather than exit into launchd's respawn throttle.
    if ! pgrep -xq AeroSpace; then sleep 2; continue; fi
    # Places a window dragged from another monitor the moment it is dropped.
    if [ -z "$watcher" ] || ! kill -0 "$watcher" 2>/dev/null; then
        /usr/bin/python3 "$HOME/dotfiles/aerospace-place.py" watch &
        watcher=$!
    fi
    # A query during a workspace switch can flip it back; see aerospace-retile.sh.
    [ -z "$(find "${TMPDIR:-/tmp}/aerospace-switching" -mtime -1s 2>/dev/null)" ] || continue
    front=$(lsappinfo info -only bundleid "$(lsappinfo front)" 2>/dev/null)
    case "$front" in *"$SKIP_FRONTMOST"*) continue ;; esac
    # The same refresh notices a window opening, closing, moving or changing
    # layout or fullscreen: AeroSpace has no event for that. aerospace-place.py changed then
    # settles workspaces, returns unminimized windows and tells the bar.
    # Apps too: quitting an app whose only window is minimized changes no window.
    windows=$(/opt/homebrew/bin/aerospace list-windows --all --format '%{window-id}|%{workspace}|%{app-name}|%{window-layout}|%{window-is-fullscreen}' 2>/dev/null; /opt/homebrew/bin/aerospace list-apps --format '%{app-pid}' 2>/dev/null)
    if [ "$windows" != "${last_windows-}" ]; then
        last_windows=$windows
        # Give each workspace its split; remember workspaces for unminimize.
        /usr/bin/python3 "$HOME/dotfiles/aerospace-place.py" changed >/dev/null 2>&1 &
    fi
done

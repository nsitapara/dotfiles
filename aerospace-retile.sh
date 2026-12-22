#!/bin/bash
# Event-driven half of the AeroSpace re-tile workaround (see also
# aerospace-poll.sh). Fires on focus change and forces quick refreshes so
# window creation re-tiles near-instantly. Workaround for the 0.20/0.21
# async rewrite: https://github.com/nikitabobko/AeroSpace/issues/1615
#
# Restart semantics: a new invocation kills any still-running loop and starts a
# fresh poll window — at most one loop alive, and every event gets full
# coverage. Remove this script once the upstream reactive-refresh fix ships.

# Not during a workspace switch: every aerospace command makes AeroSpace re-read
# the focused window from macOS, which lags a switch by up to 0.3s. An answer from
# before the switch sends it back to the old workspace and forward again, seen as
# windows flickering. So "aerospace-retile.sh workspace", run on each switch,
# leaves a stamp and refreshes afterwards, and the focus change that comes with
# the switch leaves it to that. The poller, the watcher in aerospace-place.py and
# the bar hold off too.
STAMP="${TMPDIR:-/tmp}/aerospace-switching"
delays="0 0.2 0.3"
if [ "${1:-}" = workspace ]; then
    touch "$STAMP"
    delays="0.5 0.3"
else
    sleep 0.05 # both callbacks start at once; let the stamp land
    [ -z "$(find "$STAMP" -mtime -1s 2>/dev/null)" ] || exit 0
fi

LOCK="${TMPDIR:-/tmp}/aerospace-retile.pid"
[ -f "$LOCK" ] && kill "$(cat "$LOCK")" 2>/dev/null
echo $$ > "$LOCK"

# Cover the first 0.5s only — beyond that the 0.5s poller is the backstop.
for d in $delays; do
    sleep "$d"
    /opt/homebrew/bin/aerospace list-windows --all >/dev/null 2>&1
done

[ "$(cat "$LOCK" 2>/dev/null)" = "$$" ] && rm -f "$LOCK"

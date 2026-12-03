#!/bin/bash
# Cmd+Tab can make an app frontmost while it stays hidden or every window stays
# minimized. Bring it back like a Dock click would. Usage: reveal-app.sh PID
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
set -euo pipefail
[[ "${1:-}" =~ ^[1-9][0-9]*$ ]] || { echo 'Usage: reveal-app.sh PID' >&2; exit 1; }
windows=$(yabai -m query --windows id,pid,is-hidden,is-minimized,is-visible)
actions=$(jq -r --argjson pid "$1" '
  [.[] | select(.pid == $pid)] |
  if length == 0 then "unhide"
  else
    (if any(.[]; .["is-hidden"]) then "unhide" else empty end),
    (.[] | select(.["is-minimized"]) | "deminimize \(.id)"),
    (if all(.[]; .["is-visible"] == false and (.["is-minimized"] | not) and (.["is-hidden"] | not))
     then "closed " + (map(.id | tostring) | join(" ")) else empty end)
  end
' <<< "$windows")
closed=""
# With no known windows, retain the old recovery for windowless hidden apps.
while IFS= read -r action; do
    case "$action" in
        unhide) osascript -e "tell application \"System Events\" to set visible of (first process whose unix id is $1) to true" ;;
        deminimize\ *)
            wid="${action#deminimize }"
            yabai -m window --deminimize "$wid" && yabai -m window --focus "$wid" ;;
        closed\ *) closed="${action#closed }" ;;
        '') ;;
    esac
done <<< "$actions"
# Spotify's close button orders its window out without destroying it, so yabai
# still lists it and the cases above miss it. Send the reopen a Dock click sends.
# Windows on other Spaces stay ordered in, so switches to them never reopen.
# The check exits 0 only when every one of these windows is ordered out.
if [ -n "$closed" ] && /usr/bin/python3 - $closed <<'EOF'
import ctypes, sys
sl = ctypes.CDLL('/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight')
cid, flag = sl.SLSMainConnectionID(), ctypes.c_uint8()
sys.exit(any(sl.SLSWindowIsOrderedIn(cid, int(w), ctypes.byref(flag)) == 0 and flag.value
             for w in sys.argv[1:]))
EOF
then
    bundle=$(osascript -e "tell application \"System Events\" to get bundle identifier of (first process whose unix id is $1)" 2>/dev/null || true)
    [ -n "$bundle" ] && open -b "$bundle"
fi

#!/bin/bash
set -euo pipefail
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
# skhd's log has no times, so a shortcut that never reached skhd looks the same
# as one that ran. A start line here proves the key arrived; the exit line says how it ended.
trace="$HOME/.local/state/dotfiles-wm/window-trace.log"
if [ "$(stat -f%z "$trace" 2>/dev/null || echo 0)" -gt 1000000 ]; then : > "$trace"; fi
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$trace" 2>/dev/null || true; }
log "start $*"
trap 'log "exit $? $*"' EXIT
# The bar places the icon on its last frame at once; yabai answers no query
# for 1-2 s after a cross-display move.
announce() { sketchybar --trigger yabai_window_moved WINDOW_ID="$1" SPACE="$2" >/dev/null 2>&1 & }
case "${1:-}" in
    float)
        exec /usr/bin/python3 "$HOME/dotfiles/wm-float.py" ;;
    resize)
        exec /usr/bin/python3 "$HOME/dotfiles/wm-resize.py" "${2:?Missing resize axis}" "${3:?Missing resize delta}" ;;
    send-space)
        target_json=$(yabai -m query --spaces index --space "${2:?Missing space}")
        target=${target_json//[^0-9]/}
        [ -n "$target" ] || exit 1
        selected_json=$(yabai -m query --windows id --window)
        selected=${selected_json//[^0-9]/}
        [ -n "$selected" ] || exit 1
        announce "$selected" "$target"
        yabai -m window "$selected" --space "$target" && yabai -m space --focus "$target" ;;
    send-display)
        selector=${2:?Missing display}
        if ! target_json=$(yabai -m query --displays index --display "$selector"); then
            case "$selector" in next) selector=first ;; prev) selector=last ;; *) exit 1 ;; esac
            target_json=$(yabai -m query --displays index --display "$selector")
        fi
        target=${target_json//[^0-9]/}
        [ -n "$target" ] || exit 1
        selected_json=$(yabai -m query --windows id --window)
        selected=${selected_json//[^0-9]/}
        [ -n "$selected" ] || exit 1
        visible_space=$(yabai -m query --spaces index,is-visible --display "$target" | jq -er '.[] | select(.["is-visible"]) | .index')
        announce "$selected" "$visible_space"
        yabai -m window "$selected" --display "$target" && yabai -m window --focus "$selected" ;;
    layout)
        current=$(yabai -m query --spaces type --space)
        case "$current" in
            *'"stack"'*) yabai -m space --layout bsp ;;
            *) yabai -m space --layout stack ;;
        esac ;;
    *) echo "Usage: window.sh float|resize width/height DELTA|send-space SPACE|send-display DISPLAY|layout" >&2; exit 1 ;;
esac

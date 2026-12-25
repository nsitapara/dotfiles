# AeroSpace re-tile workaround (TEMPORARY)

AeroSpace 0.20/0.21 moved window detection to per-app background threads, so
new/closed windows re-tile late (or not until nudged). Upstream bug:
<https://github.com/nikitabobko/AeroSpace/issues/1615> — fix in progress at
<https://github.com/nikitabobko/AeroSpace/pull/2180>.

Any read-only `aerospace` CLI call forces a refresh + re-layout, so we nudge it:

| Piece | What it does |
|---|---|
| `aerospace-retile.sh` | On focus change: 3 quick refreshes over 0.5s (instant creation re-tile). After a workspace switch (`aerospace-retile.sh workspace`): 2, starting 0.5s later, because a query during the switch can flip it back. Kill-restart, single instance. |
| `aerospace-poll.sh` | Background: refresh every 0.5s (covers same-app closes, which never emit an event). Skips while Nuvio is frontmost so video doesn't stutter. Runs as the launchd job `local.dotfiles.aerospace-poll`: `wm.sh` submits it when AeroSpace starts, launchd restarts it if it dies, and switching to yabai removes it. It also runs `aerospace-place.py changed` when windows or apps change; see YABAI.md, "AeroSpace behaviour that matches yabai". |

## When the upstream fix ships (check release notes for #1615 / #2180)

Remove, in BOTH `aerospace/` and `aerospace-docked/` variants of
`.config/aerospace/aerospace.toml`:

1. `on-focus-changed`: the `aerospace-retile.sh` line
2. `exec-on-workspace-change`: the trailing `; $HOME/dotfiles/aerospace-retile.sh &`
3. Delete `aerospace-retile.sh` and this file
4. Keep `aerospace-poll.sh`. Its window watch drives the bsp splits, dragged windows, unminimize
   restore, minimized-window badges and bar refreshes, none of which AeroSpace
   has events for. Only its comment about forcing a refresh becomes obsolete.
5. Optionally re-enable the commented-out Chrome `move-node-to-workspace`
   rules in both variants (disabled because delayed detection made new Chrome
   windows visibly teleport) and the Nuvio float rule if tiled video works again

Restart AeroSpace after removing them.

## Related symptom to retest after the upstream fix (no workaround applied)

Closing a Chrome window sometimes teleports focus to a Chrome window on
another workspace instead of the neighboring window on the current one.
macOS picks the same app's next window (AeroSpace's hidden-corner windows are
valid focus targets) and AeroSpace follows the focus. No config option exists;
tracked upstream: <https://github.com/nikitabobko/AeroSpace/discussions/2183>.


#!/usr/bin/env python3
"""Keep AeroSpace's tiling in the shape yabai's bsp layout gave the desk.

Each tiled window splits the window it joins in half, alternating side by
side and top and bottom, so every window is smaller than the last.

New windows are placed by the on-window-detected callback itself, before
AeroSpace draws them: it joins the window with the one it opened next to
(left when side by side, up when stacked). That one rule needs a workspace
holding a single window to be primed with the opposite orientation, so the
second window's join turns the pair the right way. This script does the rest:

  aerospace-place.py prime                prime single-window workspaces
                                           (aerospace-poll.sh runs it on every
                                           window change)
  aerospace-place.py send WS [--follow]    move the focused window to WS

A moved window lands at the end of the target workspace instead of next to a
window, so it is joined step by step into the smallest corner until it pairs
with the last window, as if it had opened there.
"""
import json
import subprocess
import sys

AEROSPACE = '/opt/homebrew/bin/aerospace'
TOWARD = {'h_tiles': 'left', 'v_tiles': 'up'}  # where the preceding neighbour sits


def aerospace(*args):
    return subprocess.run([AEROSPACE, *map(str, args)], capture_output=True, text=True, check=True).stdout


def tiled(workspace):
    """Tiled windows of the workspace, in tree order: [(id, layout)]."""
    rows = json.loads(aerospace('list-windows', '--workspace', workspace, '--json',
                                '--format', '%{window-id} %{window-layout}'))
    return [(r['window-id'], r['window-layout']) for r in rows if r['window-layout'] in TOWARD]


def jxa(script):
    out = subprocess.run(['/usr/bin/osascript', '-l', 'JavaScript', '-e', script],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def frames(ids):
    rows = jxa('ObjC.import("CoreGraphics");'
               'var r = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0, 0)));'
               'JSON.stringify(r.map(function (w) { var b = w.kCGWindowBounds;'
               ' return [w.kCGWindowNumber, b.X, b.Y, b.Width, b.Height]; }));')
    return {row[0]: row[1:] for row in rows if row[0] in ids}


def screen_shapes():
    """NSScreen index (AeroSpace's monitor-appkit-nsscreen-screens-id, from 1) -> wide?"""
    rows = jxa('ObjC.import("AppKit"); var s = $.NSScreen.screens, out = [];'
               'for (var i = 0; i < s.count; i++) { var f = s.objectAtIndex(i).frame;'
               ' out.push(f.size.width >= f.size.height); } JSON.stringify(out);')
    return {i + 1: wide for i, wide in enumerate(rows)}


def paired(window_id, workspace):
    """True once the window and the one before it share a two-window container."""
    order = [id for id, _ in tiled(workspace)]
    i = order.index(window_id)
    if i == 0:
        return True
    before = order[max(0, i - 2):i]
    f = frames(set(before) | {window_id})
    if len(f) < len(before) + 1:
        return True  # Cannot tell; stop rather than nest further.
    same = lambda a, b: abs(a[2] - b[2]) <= 2 and abs(a[3] - b[3]) <= 2
    p = f[before[-1]]
    if not same(f[window_id], p):
        return False
    if len(before) < 2:
        return True
    q = f[before[0]]
    # A third window of the same size in line is a row or column of three, not a pair.
    return not (same(q, p) and (abs(q[0] - p[0]) <= 2 or abs(q[1] - p[1]) <= 2))


def primed_root(wide):
    # The second window's join flips the root, so start opposite the shape wanted:
    # stacked on a wide monitor (pair ends side by side), side by side on a tall one.
    return 'v_tiles' if wide else 'h_tiles'


def prime():
    monitors = {m['monitor-id']: m['monitor-appkit-nsscreen-screens-id'] for m in json.loads(aerospace(
        'list-monitors', '--json', '--format', '%{monitor-id} %{monitor-appkit-nsscreen-screens-id}'))}
    shapes = screen_shapes()
    for row in json.loads(aerospace('list-workspaces', '--all', '--json', '--format',
                                    '%{workspace} %{monitor-id} %{workspace-root-container-layout}')):
        if len(tiled(row['workspace'])) != 1:
            continue
        wide = shapes.get(monitors.get(row['monitor-id'], 0), True)
        want = primed_root(wide)
        if row['workspace-root-container-layout'] != want:
            aerospace('layout', '--workspace', row['workspace'], '--root', want)


def send(workspace, follow):
    focused = json.loads(aerospace('list-windows', '--focused', '--json',
                                   '--format', '%{window-id} %{workspace} %{window-layout}'))
    if not focused:
        return
    window_id, source = focused[0]['window-id'], focused[0]['workspace']
    if source == workspace:
        return
    floating = focused[0]['window-layout'] not in TOWARD
    # WORKSPACE may be prev or next; AeroSpace resolves those, so read where it went.
    # AeroSpace refuses --window-id with prev/next; those act on the focused window, which this is.
    target = ['--no-stdin'] if workspace in ('prev', 'next') else ['--window-id', window_id]
    aerospace('move-node-to-workspace', *target, *(['--focus-follows-window'] if follow else []), workspace)
    moved = json.loads(aerospace('list-windows', '--all', '--json', '--format', '%{window-id} %{workspace}'))
    workspace = next((w['workspace'] for w in moved if w['window-id'] == window_id), source)
    if workspace == source:
        return
    already = len(tiled(workspace)) - 1  # the windows that were there before it
    if floating or already < 1:
        return
    # A hidden workspace is not laid out, so its frames say nothing; one join per
    # level of a spiral of that many windows is the same walk.
    steps = already if follow else max(1, already - 1)
    for _ in range(steps):
        direction = TOWARD.get(dict(tiled(workspace)).get(window_id) or '')
        if not direction:
            return
        aerospace('join-with', '--window-id', window_id, direction)
        if follow and paired(window_id, workspace):
            return


def main(argv):
    if argv[:1] == ['send'] and len(argv) in (2, 3) and argv[2:] in ([], ['--follow']):
        send(argv[1], argv[2:] == ['--follow'])
    elif argv == ['prime']:
        prime()
    else:
        sys.exit('Usage: aerospace-place.py prime | send WORKSPACE|prev|next [--follow]')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit('aerospace-place: ' + str(getattr(error, 'stderr', '') or error).strip())

#!/usr/bin/env python3
"""Lay windows out the way yabai's bsp layout did on the desk.

Each tiled window splits the window it joins in half, alternating side by side
and top and bottom, so every window is smaller than the last. AeroSpace adds
windows as equal columns instead.

  aerospace-place.py                   from on-window-detected (AEROSPACE_WINDOW_ID)
  aerospace-place.py send WS [--follow] move the focused window to workspace WS

A new window lands right after the focused one, so one join with that neighbour
gives the pair their own container. A moved window lands at the end of the
target workspace instead, so it is joined step by step into the smallest
corner until it pairs with the last window, as if it had opened there.
"""
import json
import os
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


def frames(ids):
    script = ('ObjC.import("CoreGraphics");'
              'var r = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0, 0)));'
              'JSON.stringify(r.map(function (w) { var b = w.kCGWindowBounds;'
              ' return [w.kCGWindowNumber, b.X, b.Y, b.Width, b.Height]; }));')
    out = subprocess.run(['/usr/bin/osascript', '-l', 'JavaScript', '-e', script],
                         capture_output=True, text=True, check=True).stdout
    return {row[0]: row[1:] for row in json.loads(out) if row[0] in ids}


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


def layout_of(window_id, workspace):
    return dict(tiled(workspace)).get(window_id)


def place_new(window_id):
    rows = json.loads(aerospace('list-windows', '--all', '--json',
                                '--format', '%{window-id} %{workspace} %{window-layout}'))
    row = next((r for r in rows if r['window-id'] == window_id), None)
    if not row or row['window-layout'] not in TOWARD:
        return
    if len(tiled(row['workspace'])) >= 3:
        aerospace('join-with', '--window-id', window_id, TOWARD[row['window-layout']])


def send(workspace, follow):
    focused = json.loads(aerospace('list-windows', '--focused', '--json',
                                   '--format', '%{window-id} %{workspace} %{window-layout}'))
    if not focused:
        return
    window_id, source = focused[0]['window-id'], focused[0]['workspace']
    if source == workspace:
        return
    floating = focused[0]['window-layout'] not in TOWARD
    already = len(tiled(workspace))
    aerospace('move-node-to-workspace', '--window-id', window_id,
              *(['--focus-follows-window'] if follow else []), workspace)
    if floating or already < 2:
        return
    # A hidden workspace is not laid out, so its frames say nothing; one join per
    # level of a spiral of that many windows is the same walk.
    for _ in range(already - 1 if not follow else already):
        direction = TOWARD.get(layout_of(window_id, workspace) or '')
        if not direction:
            return
        aerospace('join-with', '--window-id', window_id, direction)
        if follow and paired(window_id, workspace):
            return


def main(argv):
    if argv[:1] == ['send'] and len(argv) in (2, 3) and argv[2:] in ([], ['--follow']):
        send(argv[1], argv[2:] == ['--follow'])
    elif not argv and os.environ.get('AEROSPACE_WINDOW_ID'):
        place_new(int(os.environ['AEROSPACE_WINDOW_ID']))
    else:
        sys.exit('Usage: aerospace-place.py [send WORKSPACE [--follow]]  (or from on-window-detected)')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit('aerospace-place: ' + str(getattr(error, 'stderr', '') or error).strip())

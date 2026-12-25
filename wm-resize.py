#!/usr/bin/env python3
"""Resize a window through one consistent edge, without probing outer fences."""
import argparse
import fcntl
import importlib.util
import os
from pathlib import Path
import sys


def resize(wm, axis, delta):
    selected = wm.query('--windows', '--window')
    if any(selected.get(key) for key in ('is-minimized', 'is-hidden',
                                         'is-native-fullscreen', 'has-fullscreen-zoom', 'has-parent-zoom')):
        return
    positive, negative, split = (('right', 'left', 'vertical') if axis == 'width'
                                 else ('bottom', 'top', 'horizontal'))
    if selected.get('is-floating'):
        edge = positive
    elif selected.get('split-type') == split:
        # The tree's child order is stable across odd-pixel rounding and app
        # minimum sizes. A right/bottom child must move its left/top divider.
        child = selected.get('split-child')
        if child not in ('first_child', 'second_child'):
            return
        edge = positive if child == 'first_child' else negative
    else:
        # A row inside a column may need to resize an ancestor's divider.
        windows = [w for w in wm.query('--windows', '--space', selected['space'])
                   if wm.eligible(w) and w['display'] == selected['display']]
        directions = ('right', 'left') if axis == 'width' else ('down', 'up')
        if wm.neighbor(selected, windows, directions[0], allow_overlap=True):
            edge = positive
        elif wm.neighbor(selected, windows, directions[1], allow_overlap=True):
            edge = negative
        else:
            return
    change = delta if edge == positive else -delta
    offsets = f'{change}:0' if axis == 'width' else f'0:{change}'
    wm.window(selected['id'], '--resize', f'{edge}:{offsets}')


# AeroSpace's resize refuses floating windows (AeroSpace issue #9); its bindings
# send only those here. As in yabai, a floating window grows from its right or
# bottom edge. Accessibility finds the window by the frame WindowServer reports
# for AeroSpace's window id, so a focus change cannot resize another window.
AEROSPACE_FLOATING = '''
ObjC.import("CoreGraphics");
function run(argv) {
    var id = parseInt(argv[0]), pid = parseInt(argv[1]), axis = argv[2], delta = parseInt(argv[3]);
    var cg = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionIncludingWindow, id)))[0];
    if (!cg || cg.kCGWindowOwnerPID !== pid) throw Error("Window is gone");
    var b = cg.kCGWindowBounds;
    var proc = Application("System Events").processes.whose({unixId: pid})[0];
    var win = proc.windows().find(function (w) { try {
        var p = w.position(), z = w.size();
        return Math.abs(p[0] - b.X) <= 2 && Math.abs(p[1] - b.Y) <= 2 &&
               Math.abs(z[0] - b.Width) <= 2 && Math.abs(z[1] - b.Height) <= 2;
    } catch (e) { return false; } });
    if (!win) throw Error("Window focus changed; retry");
    var w = Math.max(100, b.Width + (axis === "width" ? delta : 0));
    var h = Math.max(100, b.Height + (axis === "height" ? delta : 0));
    win.size = [w, h];
}
'''


def resize_aerospace_floating(axis, delta):
    import json
    import subprocess
    rows = json.loads(subprocess.run(
        ['aerospace', 'list-windows', '--focused', '--json', '--format',
         '%{window-id} %{app-pid} %{window-layout}'],
        capture_output=True, text=True, check=True).stdout)
    if not rows or rows[0]['window-layout'] != 'floating':
        return
    subprocess.run(['/usr/bin/osascript', '-l', 'JavaScript', '-e', AEROSPACE_FLOATING,
                    str(rows[0]['window-id']), str(rows[0]['app-pid']), axis, str(delta)],
                   capture_output=True, text=True, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--aerospace', action='store_true',
                        help='resize the focused AeroSpace floating window')
    parser.add_argument('axis', choices=['width', 'height'])
    parser.add_argument('delta', type=int)
    args = parser.parse_args()
    os.environ['PATH'] += ':/opt/homebrew/bin:/usr/local/bin'
    if args.aerospace:
        resize_aerospace_floating(args.axis, args.delta)
        return
    spec = importlib.util.spec_from_file_location('wm_direction', Path(__file__).with_name('wm-direction.py'))
    wm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(wm)
    state = Path.home()/'.local/state/dotfiles-wm'
    state.mkdir(parents=True, exist_ok=True)
    with (state/'direction.lock').open('w') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        resize(wm, args.axis, args.delta)


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError, __import__('subprocess').CalledProcessError) as error:
        print('Window resize: ' + str(error), file=sys.stderr)
        sys.exit(1)

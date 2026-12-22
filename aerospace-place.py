#!/usr/bin/env python3
"""Keep AeroSpace's tiling in the shape yabai's bsp layout gave the desk.

Each tiled window splits the window it joins in half, alternating side by
side and top and bottom, so every window is smaller than the last.

New windows are placed by the on-window-detected callback itself, before
AeroSpace draws them: it joins the window with the one it opened next to
(left when side by side, up when stacked), and turns the pair back when the
workspace held only that one window. This script does the rest:

  aerospace-place.py changed              after any window change (aerospace-poll.sh):
                                           settle, and remember every window's workspace
  aerospace-place.py settle                give every workspace its split (below)
  aerospace-place.py watch                 settle as soon as a window dragged to another
                                           monitor is dropped (started by aerospace-poll.sh)
  aerospace-place.py send WS [--follow]    move the focused window to WS
  aerospace-place.py tile ID               a window just switched from floating to
                                           tiled: walk it into its bsp spot

AeroSpace forgets a minimized window and treats it as new when it comes back,
putting it on the focused workspace. yabai (macOS Spaces) kept it on its own
Space. changed notices a window that reappears somewhere else after being gone,
puts it back there and follows it, as macOS did (on-window-detected does not
fire for a window back from minimize).

A workspace is split side by side (top and bottom on a tall monitor) unless you
turned it, with Cmd+J or by filling a side with Cmd+Shift+arrow. AeroSpace keeps
no such setting: closing one of three windows leaves the other two stacked. settle
tells the two apart by the windows: same windows in another split means you
turned it, so it is remembered until the workspace empties; other windows means
AeroSpace did, so the remembered split is put back.

A moved window lands at the end of the target workspace instead of next to a
window, so it is joined step by step into the smallest corner until it splits
the last window, as if it had opened there. A window dragged in from another
monitor lands in the row or column of the window it was dropped on, as a third
equal part; settle notices that it split nothing and joins it with that window
once the mouse button is up. Not sooner: while dragged it trades places with
every window it passes over, which would leave the wrong pair joined.
"""
from contextlib import contextmanager
import ctypes
import fcntl
from functools import lru_cache
import json
import os
from pathlib import Path
import subprocess
import sys
import time

AEROSPACE = '/opt/homebrew/bin/aerospace'
TOWARD = {'h_tiles': 'left', 'v_tiles': 'up'}  # where the preceding neighbour sits
AWAY = {'left': 'right', 'up': 'down'}
TILED = (*TOWARD, 'h_accordion', 'v_accordion')
MEMORY = Path.home() / '.local/state/dotfiles-wm/aerospace-workspaces.json'
MINIMIZED = Path.home() / '.local/state/dotfiles-wm/aerospace-minimized.txt'  # read by the bar
SPLITS = Path.home() / '.local/state/dotfiles-wm/aerospace-splits.json'
# Held while windows are moved and joined, so settle never sees a half-made
# split and takes it for one the user chose.
TREE_LOCK = Path.home() / '.local/state/dotfiles-wm/aerospace-tree.lock'
FORGET_AFTER = 24 * 3600  # a window minimized longer than this opens where you are


def aerospace(*args):
    return subprocess.run([AEROSPACE, *map(str, args)], capture_output=True, text=True, check=True).stdout


def tiled(workspace, layouts=TOWARD):
    """Tiled windows of the workspace, in tree order: [(id, layout)]."""
    rows = json.loads(aerospace('list-windows', '--workspace', workspace, '--json',
                                '--format', '%{window-id} %{window-layout}'))
    return [(r['window-id'], r['window-layout']) for r in rows if r['window-layout'] in layouts]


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


class Point(ctypes.Structure):
    _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double)]


@lru_cache(None)
def quartz():
    cg = ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')
    cg.CGEventSourceButtonState.argtypes = [ctypes.c_int32, ctypes.c_uint32]
    cg.CGEventSourceButtonState.restype = ctypes.c_bool
    cg.CGEventCreate.argtypes, cg.CGEventCreate.restype = [ctypes.c_void_p], ctypes.c_void_p
    cg.CGEventGetLocation.argtypes, cg.CGEventGetLocation.restype = [ctypes.c_void_p], Point
    cg.CGGetDisplaysWithPoint.argtypes = [Point, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32),
                                          ctypes.POINTER(ctypes.c_uint32)]
    cg.CFRelease.argtypes = [ctypes.c_void_p]
    return cg


def mouse():
    """(left button down, (x, y)) in the coordinates frames() uses."""
    cg = quartz()
    event = cg.CGEventCreate(None)
    at = cg.CGEventGetLocation(event)
    cg.CFRelease(event)
    return cg.CGEventSourceButtonState(0, 0), (at.x, at.y)


def display_at(point):
    display, count = ctypes.c_uint32(), ctypes.c_uint32()
    quartz().CGGetDisplaysWithPoint(Point(*point), 1, ctypes.byref(display), ctypes.byref(count))
    return display.value if count.value else None


def toward(window_id, workspace):
    """Direction of the window that WINDOW_ID should split, or None."""
    order = tiled(workspace)
    ids = [id for id, _ in order]
    if window_id not in ids or len(ids) < 3:
        return None  # Two windows are side by side already.
    i, layout = ids.index(window_id), dict(order)[window_id]
    back = TOWARD[layout]
    # Its neighbours in the row (or column) it landed in have the same layout.
    before = ids[i - 1] if i and order[i - 1][1] == layout else None
    after = ids[i + 1] if i + 1 < len(ids) and order[i + 1][1] == layout else None
    if before is None and after is None:
        return back if i else AWAY[back]  # Next to a group; go into it.
    if before is None or after is None:
        return back if after is None else AWAY[back]
    # Dropped between two: split the one the cursor is nearer to.
    _, cursor = mouse()
    f = frames({before, after})
    if len(f) < 2:
        return back
    along, across = (0, 1) if layout == 'h_tiles' else (1, 0)
    a, b = f[before], f[after]
    if abs(a[across + 2] - b[across + 2]) > 4:
        # Not the same row: the bigger one is outside the group this landed in.
        return back if a[across + 2] < b[across + 2] else AWAY[back]
    # Before this one made room for itself, their border was here.
    low, high = a[along], b[along] + b[along + 2]
    border = low + (high - low) * a[along + 2] / (a[along + 2] + b[along + 2])
    return AWAY[back] if border < cursor[along] <= high else back


@contextmanager
def tree_lock():
    TREE_LOCK.parent.mkdir(parents=True, exist_ok=True)
    with open(TREE_LOCK, 'w') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def default_splits():
    """Monitor id -> split of a workspace the user has not turned."""
    shapes = screen_shapes()
    monitors = json.loads(aerospace('list-monitors', '--json', '--format',
                                    '%{monitor-id} %{monitor-appkit-nsscreen-screens-id}'))
    return {m['monitor-id']: 'h_tiles' if shapes.get(m['monitor-appkit-nsscreen-screens-id'], True) else 'v_tiles'
            for m in monitors}


def settle():
    """Give every workspace its split; call with the tree lock held.

    True when a window is still being dragged in: call again once it is dropped."""
    dragging = False
    remembered = load_json(SPLITS)
    # Windows and root in one answer, so a change in between can't look like a toggle.
    windows, roots = {}, {}
    for row in json.loads(aerospace('list-windows', '--all', '--json', '--format',
                                    '%{window-id} %{workspace} %{window-layout} %{workspace-root-container-layout}')):
        if row['window-layout'] in TILED:
            windows.setdefault(row['workspace'], {})[str(row['window-id'])] = row['window-layout']
            roots[row['workspace']] = row['workspace-root-container-layout']
    defaults = None  # read only when needed; it costs an osascript run
    splits = {}
    workspaces = json.loads(aerospace('list-workspaces', '--all', '--json', '--format',
                                      '%{workspace} %{monitor-id} %{workspace-root-container-layout}'))
    remembered = {name: entry for name, entry in remembered.items() if 'layouts' in entry}
    arrivals = {name: unsplit_arrival(entry['layouts'], windows.get(name, {})) for name, entry in remembered.items()}
    # The window just dropped first: it is the one being watched.
    for row in sorted(workspaces, key=lambda row: not arrivals.get(row['workspace'])):
        workspace = row['workspace']
        layouts = windows.get(workspace, {})
        root = roots.get(workspace, row['workspace-root-container-layout'])
        entry = remembered.get(workspace)
        split = entry.get('split') if entry and layouts else None
        if arrivals.get(workspace):
            if mouse()[0]:
                dragging = True
                splits[workspace] = entry
                continue
            walk_in(int(arrivals[workspace]), workspace)
            layouts = {str(id): layout for id, layout in tiled(workspace, TILED)}
        want = root
        if entry and entry['layouts'].keys() == layouts.keys() and entry.get('root') == root \
                and (len(layouts) > 1 or entry.get('monitor') == row['monitor-id']):
            pass  # Nothing happened here.
        elif len(layouts) > 1 and root not in TOWARD:
            # An accordion (Cmd+comma). Leave it, and keep the split it came from.
            want = entry.get('root') if entry else None
        elif len(layouts) > 1 and (not entry or entry['layouts'].keys() == layouts.keys()):
            if entry and entry.get('root') in TOWARD and entry['root'] != root:
                split = root
        else:
            if not split:
                defaults = defaults if defaults is not None else default_splits()
            want = split or defaults.get(row['monitor-id'], 'h_tiles')
            if root != want:
                aerospace('layout', '--workspace', workspace, '--root', want)
                layouts = {str(id): layout for id, layout in tiled(workspace, TILED)}
        splits[workspace] = {'layouts': layouts, 'root': want, 'monitor': row['monitor-id'], **({'split': split} if split else {})}
    write_atomically(SPLITS, json.dumps(splits))
    return dragging


def unsplit_arrival(before, now):
    """The one window that joined two or more without splitting any, or None.

    Splitting a window turns its layout; a window that only squeezed into a row
    or column leaves every other layout as it was."""
    new = now.keys() - before.keys()
    if len(before) < 2 or len(new) != 1 or len(now) != len(before) + 1:
        return None
    id = next(iter(new))
    if now[id] not in TOWARD or any(now[other] != layout for other, layout in before.items()):
        return None
    return id


def walk_in(window_id, workspace):
    """Join a window that split nothing into its bsp spot."""
    for _ in range(len(tiled(workspace))):
        before = dict(tiled(workspace))
        direction = toward(window_id, workspace)
        if not direction:
            return
        try:
            aerospace('join-with', '--window-id', window_id, direction)
        except subprocess.CalledProcessError:
            return  # Nothing there after all, or the window just closed.
        now = dict(tiled(workspace))
        # Joining a window splits it, which turns its layout. Joining a group only
        # moves this one into the group, so go on there.
        if any(now.get(id) != layout for id, layout in before.items() if id != window_id):
            return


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
    if workspace == source or floating:
        return
    walk_in(window_id, workspace)


def tile(window_id):
    """AeroSpace adds a window that stops floating at the end of the workspace,
    like a moved one (no on-window-detected), so walk it in the same way."""
    rows = json.loads(aerospace('list-windows', '--all', '--json', '--format', '%{window-id} %{workspace} %{window-layout}'))
    row = next((r for r in rows if r['window-id'] == window_id), None)
    if row and row['window-layout'] in TOWARD:
        walk_in(window_id, row['workspace'])


def load_json(path):
    try:
        data = json.loads(path.read_text())
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def changed():
    # The poller starts this in the background; one run at a time, or two could
    # both send the same window home.
    MEMORY.parent.mkdir(parents=True, exist_ok=True)
    with open(MEMORY.with_suffix('.lock'), 'w') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        dragging = changed_locked()
    if dragging:
        give_up = time.time() + 30
        while mouse()[0] and time.time() < give_up:
            time.sleep(0.05)
        with tree_lock():
            settle()


def changed_locked():
    now = time.time()
    rows = json.loads(aerospace('list-windows', '--all', '--json',
                                '--format', '%{window-id} %{workspace} %{window-layout} %{app-name}'))
    memory = {id: entry for id, entry in load_json(MEMORY).items()
              if isinstance(entry, dict) and now - entry.get('at', 0) < FORGET_AFTER}
    returned = []
    for row in rows:
        entry = memory.get(str(row['window-id']))
        # Back after being gone (minimized) and somewhere else: AeroSpace put it
        # on the focused workspace. on-window-detected does not fire for this.
        if entry and not entry.get('present', True) and entry['workspace'] != row['workspace']:
            returned.append((row, entry['workspace']))
    # Windows that vanished keep their last workspace: they may only be minimized.
    for entry in memory.values():
        entry['present'] = False
    for row in rows:
        memory[str(row['window-id'])] = {'workspace': row['workspace'], 'app': row['app-name'],
                                         'at': now, 'present': True}
    for row, home in returned:
        memory[str(row['window-id'])]['workspace'] = home
    # The quick, visible work first: a returning window goes home, and every
    # workspace gets its split before the next window can arrive.
    with tree_lock():
        for row, home in returned:
            restore(row['window-id'], home, row['window-layout'])
        dragging = settle()
    # A vanished window is minimized only if its app reports a minimized window for
    # it. Apps such as GitHub Desktop or Spotify keep a closed window alive in
    # WindowServer; those, and windows of quit apps, are forgotten. Only running
    # apps are asked: System Events is slow to answer for one that is quitting.
    gone = [id for id, entry in memory.items() if not entry['present']]
    by_app = {}
    for id in gone:
        by_app.setdefault(memory[id].get('app') or '', []).append(id)
    running = set(aerospace('list-apps', '--format', '%{app-name}').splitlines()) if gone else set()
    asked = [app for app in by_app if app and app in running]
    counts = minimized_counts(asked) if asked else {}
    for app, ids in by_app.items():
        ids.sort(key=lambda id: memory[id]['at'], reverse=True)  # most recently seen first
        for id in ids[counts.get(app, 0):]:
            del memory[id]
    write_atomically(MEMORY, json.dumps(memory))
    # The bar shows minimized windows with an M, as the yabai bar did.
    write_atomically(MINIMIZED, ''.join(f"{id}|{entry['workspace']}|{entry.get('app', '')}|minimized\n"
                                        for id, entry in memory.items() if not entry['present']))
    subprocess.run(['sketchybar', '--trigger', 'aerospace_windows_change'], capture_output=True)
    return dragging


def minimized_counts(apps):
    """App name -> number of its windows that are minimized, from Accessibility."""
    script = ('var se = Application("System Events"), out = {};'
              'JSON.parse(%s).forEach(function (a) { out[a] = 0; try {'
              ' se.processes.byName(a).windows().forEach(function (w) { try {'
              '  if (w.attributes.byName("AXMinimized").value()) out[a]++; } catch (e) {} });'
              ' } catch (e) {} }); JSON.stringify(out);') % json.dumps(json.dumps(apps))
    try:
        return jxa(script)
    except (subprocess.CalledProcessError, ValueError):
        return {}


def write_atomically(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(text)
    os.replace(temp, path)


def restore(window_id, home, layout):
    """Put a window back from minimize on its own workspace and follow it, as macOS did."""
    aerospace('move-node-to-workspace', '--window-id', window_id, home)
    aerospace('workspace', home)
    aerospace('focus', '--window-id', window_id)
    if layout in TOWARD:
        walk_in(window_id, home)


def watch():
    """Settle right after a drag to another monitor ends; the poller would be up to a second late.

    Reads the button and cursor only, so it costs the dragged app nothing."""
    display, crossed, parent = None, False, os.getppid()
    while os.getppid() == parent:  # aerospace-poll.sh is gone otherwise
        down, at = mouse()
        if down:
            here = display_at(at)
            crossed = crossed or (display is not None and here != display)
            display = here
        else:
            if crossed:
                try:
                    with tree_lock():
                        settle()
                except (subprocess.CalledProcessError, ValueError, KeyError, OSError) as error:
                    print('aerospace-place watch:', error, file=sys.stderr, flush=True)
            display, crossed = None, False
        time.sleep(0.03 if down else 0.06)


def main(argv):
    if argv[:1] == ['send'] and len(argv) in (2, 3) and argv[2:] in ([], ['--follow']):
        with tree_lock():
            send(argv[1], argv[2:] == ['--follow'])
            settle()
    elif argv[:1] == ['tile'] and len(argv) == 2 and argv[1].isdigit():
        with tree_lock():
            tile(int(argv[1]))
            settle()
    elif argv == ['settle']:
        with tree_lock():
            settle()
    elif argv == ['watch']:
        watch()
    elif argv == ['changed']:
        changed()
    else:
        sys.exit('Usage: aerospace-place.py settle | changed | watch | tile ID | send WORKSPACE|prev|next [--follow]')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (subprocess.CalledProcessError, ValueError, KeyError, OSError) as error:
        sys.exit('aerospace-place: ' + str(getattr(error, 'stderr', '') or error).strip())

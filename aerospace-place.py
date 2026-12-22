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
  aerospace-place.py watch                 place a window while it is dragged to another
                                           monitor, and settle at once when the focus changes,
                                           as it does when one closes (started by
                                           aerospace-poll.sh)
  aerospace-place.py send WS [--follow]    move the focused window to workspace WS, prev or next
  aerospace-place.py send --monitor next|prev [--follow]
                                           move it to the next monitor
  aerospace-place.py tile|float ID         make a floating window tiled, in its bsp spot, or
                                           a tiled one floating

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

A window moved with the keyboard lands at the end of the target workspace instead
of next to a window. AeroSpace draws once per command, however many steps it has,
so the move, SPLIT_IN and keep_split go out as one: only the result is seen.
A window dragged in from another monitor lands in the row or column of the window
under the cursor, as a third equal part. watch puts it in its place as it crosses over, while it is still held, so nothing
moves when it is dropped; settle does the same for any arrival that split nothing.
"""
import atexit
from contextlib import contextmanager
import ctypes
import fcntl
from functools import lru_cache
import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys
import time

AEROSPACE = '/opt/homebrew/bin/aerospace'
TOWARD = {'h_tiles': 'left', 'v_tiles': 'up'}  # where the preceding neighbour sits
AWAY = {'left': 'right', 'up': 'down'}
AXES = {'h_tiles': (0, 1), 'v_tiles': (1, 0)}  # of a frame: along the row or column, across it
TILED = (*TOWARD, 'h_accordion', 'v_accordion')
MEMORY = Path.home() / '.local/state/dotfiles-wm/aerospace-workspaces.json'
MINIMIZED = Path.home() / '.local/state/dotfiles-wm/aerospace-minimized.txt'  # read by the bar
SPLITS = Path.home() / '.local/state/dotfiles-wm/aerospace-splits.json'
# Held while windows are moved and joined, so settle never sees a half-made
# split and takes it for one the user chose.
TREE_LOCK = Path.home() / '.local/state/dotfiles-wm/aerospace-tree.lock'
FORGET_AFTER = 24 * 3600  # a window minimized longer than this opens where you are


def split_in():
    """Commands that let a window split a neighbour, as a new one would.

    The window is AEROSPACE_WINDOW_ID and sits at the end of the workspace or after
    another window. Joining a window splits it. Joining a group only moves this one
    into the group, beside the window used last there, so join again: that one, or
    the next if this came first. In a pair the second join changes nothing. Alone
    with one window the pair must not turn, and resizing by 0 fails only then.
    AeroSpace carries fullscreen (Cmd+F) along, which would hide the split."""
    layouts = {'h_tiles': 'width', 'v_tiles': 'height'}
    cases = []
    for root, size in layouts.items():
        back, other = TOWARD[root], opposite(root)
        cases.append(f'test %{{window-parent-container-layout}} = {root} && ('
                     f'join-with {back} && (resize {size} +0 || layout {root}); '
                     f'test %{{window-layout}} = {other} && join-with {TOWARD[other]} || join-with {AWAY[back]}; true)')
    return 'fullscreen off; ' + ' || '.join(cases) + ' || true'


def keep_split(left, root):
    """Commands that keep a workspace's split when a window goes; LEFT is {id: layout} of the rest.

    With the full-height window gone a single group remains, and AeroSpace makes that
    the workspace. Turning the group first keeps the split. Resizing by 0 fails only
    for a window directly in a group that is alone, so nothing else is touched."""
    if root not in TOWARD or len(left) < 2:
        return []
    size = 'width' if root == 'h_tiles' else 'height'
    return [f'(resize --window-id {id} {size} +0 || layout --window-id {id} {root})'
            for id, layout in left.items() if layout == opposite(root)]


def opposite(root):
    return 'v_tiles' if root == 'h_tiles' else 'h_tiles'


def aerospace(*args, window=None):
    """Run a command; WINDOW is the one its steps are about, unless they name another."""
    env = {**os.environ, 'AEROSPACE_WINDOW_ID': str(window)} if window else None
    return subprocess.run([AEROSPACE, *map(str, args)], capture_output=True, text=True, check=True, env=env).stdout


def tiled(workspace, layouts=TOWARD):
    """Tiled windows of the workspace: [(id, layout)]. Sorted by app name, not by
    where they are; AeroSpace doesn't tell the tree order."""
    rows = json.loads(aerospace('list-windows', '--workspace', workspace, '--json',
                                '--format', '%{window-id} %{window-layout}'))
    return [(r['window-id'], r['window-layout']) for r in rows if r['window-layout'] in layouts]


def jxa(script):
    out = subprocess.run(['/usr/bin/osascript', '-l', 'JavaScript', '-e', script],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def frames(ids):
    """Window id -> [x, y, width, height], from WindowServer."""
    cg = quartz()
    number_key, bounds_key = (ctypes.c_void_p.in_dll(cg, key) for key in ('kCGWindowNumber', 'kCGWindowBounds'))
    rows, found = cg.CGWindowListCopyWindowInfo(0, 0), {}
    for i in range(cg.CFArrayGetCount(rows)):
        row, id, b = cg.CFArrayGetValueAtIndex(rows, i), ctypes.c_int64(), Rect()
        cg.CFNumberGetValue(cg.CFDictionaryGetValue(row, number_key), 4, ctypes.byref(id))  # kCFNumberSInt64Type
        if id.value in ids:
            cg.CGRectMakeWithDictionaryRepresentation(cg.CFDictionaryGetValue(row, bounds_key), ctypes.byref(b))
            found[id.value] = [b.x, b.y, b.width, b.height]
    cg.CFRelease(rows)
    return found


def screen_shapes():
    """NSScreen index (AeroSpace's monitor-appkit-nsscreen-screens-id, from 1) -> wide?"""
    rows = jxa('ObjC.import("AppKit"); var s = $.NSScreen.screens, out = [];'
               'for (var i = 0; i < s.count; i++) { var f = s.objectAtIndex(i).frame;'
               ' out.push(f.size.width >= f.size.height); } JSON.stringify(out);')
    return {i + 1: wide for i, wide in enumerate(rows)}


class Point(ctypes.Structure):
    _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double)]


class Rect(ctypes.Structure):
    _fields_ = [(name, ctypes.c_double) for name in ('x', 'y', 'width', 'height')]


@lru_cache(None)
def quartz():
    cg = ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')
    cg.CGEventSourceButtonState.argtypes = [ctypes.c_int32, ctypes.c_uint32]
    cg.CGEventSourceButtonState.restype = ctypes.c_bool
    cg.CGEventCreate.argtypes, cg.CGEventCreate.restype = [ctypes.c_void_p], ctypes.c_void_p
    cg.CGEventGetLocation.argtypes, cg.CGEventGetLocation.restype = [ctypes.c_void_p], Point
    cg.CGGetDisplaysWithPoint.argtypes = [Point, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32),
                                          ctypes.POINTER(ctypes.c_uint32)]
    cg.CGWindowListCopyWindowInfo.argtypes = [ctypes.c_uint32, ctypes.c_uint32]
    cg.CGRectMakeWithDictionaryRepresentation.argtypes = [ctypes.c_void_p, ctypes.POINTER(Rect)]
    cg.CGRectMakeWithDictionaryRepresentation.restype = ctypes.c_bool
    cg.CFArrayGetCount.argtypes, cg.CFArrayGetCount.restype = [ctypes.c_void_p], ctypes.c_long
    cg.CFArrayGetValueAtIndex.argtypes = [ctypes.c_void_p, ctypes.c_long]
    cg.CFDictionaryGetValue.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    for copy in (cg.CGWindowListCopyWindowInfo, cg.CFArrayGetValueAtIndex, cg.CFDictionaryGetValue):
        copy.restype = ctypes.c_void_p
    cg.CFNumberGetValue.argtypes = [ctypes.c_void_p, ctypes.c_long, ctypes.c_void_p]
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


def toward(window_id, workspace, drop):
    """Directions to try, best first, to reach the window that WINDOW_ID should split.

    DROP is where the mouse holds it or let go of it; None when it wasn't dragged, and then it
    is the last one of its row or column."""
    layouts = dict(tiled(workspace))
    if window_id not in layouts or len(layouts) < 3:
        return []  # Two windows are side by side already.
    layout = layouts.pop(window_id)
    back = TOWARD[layout]
    if drop:
        along, across = AXES[layout]
        # The windows of the row (or column) it landed in have the same layout. It
        # holds a place of its own there, so the cursor is beside the others.
        row = [f for f in frames({id for id, other in layouts.items() if other == layout}).values()
               if f[across] - 20 <= drop[across] <= f[across] + f[across + 2] + 20]
        if row:
            nearest = min(row, key=lambda f: max(f[along] - drop[along], drop[along] - f[along] - f[along + 2], 0))
            if drop[along] < nearest[along] + nearest[along + 2] / 2:
                return [AWAY[back], back]
    return [back, AWAY[back]]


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


def settle(drop=None):
    """Give every workspace its split; call with the tree lock held.

    DROP is where a dragged window was just dropped."""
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
            down, at = mouse()
            walk_in(int(arrivals[workspace]), workspace, at if down else drop)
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
            if split or (entry and layouts and entry.get('root') in TOWARD and entry.get('monitor') == row['monitor-id']):
                want = split or entry['root']
            else:
                defaults = defaults if defaults is not None else default_splits()
                want = defaults.get(row['monitor-id'], 'h_tiles')
            if root != want:
                aerospace('layout', '--workspace', workspace, '--root', want)
                layouts = {str(id): layout for id, layout in tiled(workspace, TILED)}
        splits[workspace] = {'layouts': layouts, 'root': want, 'monitor': row['monitor-id'], **({'split': split} if split else {})}
    write_atomically(SPLITS, json.dumps(splits))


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


def walk_in(window_id, workspace, drop=None):
    """Join a window that split nothing into its bsp spot."""
    for _ in range(len(tiled(workspace))):
        before = dict(tiled(workspace))
        for direction in toward(window_id, workspace, drop):
            try:
                aerospace('join-with', '--window-id', window_id, direction)
                break
            except subprocess.CalledProcessError:
                pass  # Nothing on that side.
        else:
            return
        now = dict(tiled(workspace))
        # Joining a window splits it, which turns its layout. Joining a group only
        # moves this one into the group, so go on there.
        if any(now.get(id) != layout for id, layout in before.items() if id != window_id):
            return


def send(target, follow, monitor=False):
    """Move the focused window to workspace TARGET, or to the prev or next workspace or monitor."""
    focused = json.loads(aerospace('list-windows', '--focused', '--json', '--format', '%{window-id} %{workspace}'))
    if not focused:
        return
    id, source = focused[0]['window-id'], focused[0]['workspace']
    if monitor:
        if len(json.loads(aerospace('list-monitors', '--json', '--format', '%{monitor-id}'))) < 2:
            return
        move = 'move-node-to-monitor --wrap-around'
    elif target == source:
        return
    else:
        move = 'move-node-to-workspace' + (' --no-stdin' if target in ('prev', 'next') else '')
    move += (' --focus-follows-window ' if follow else ' ') + target
    aerospace('eval', f"{move} && ({'; '.join([split_in(), *leaving(id)])})", window=id)


def leaving(window_id):
    """keep_split for the workspace WINDOW_ID is about to leave."""
    rows = json.loads(aerospace('list-windows', '--all', '--json', '--format', '%{window-id} %{workspace} '
                                '%{window-layout} %{workspace-root-container-layout}'))
    source = next(row for row in rows if row['window-id'] == window_id)
    if source['window-layout'] not in TILED:
        return []
    left = {row['window-id']: row['window-layout'] for row in rows
            if row['workspace'] == source['workspace'] and row['window-layout'] in TILED and row['window-id'] != window_id}
    return keep_split(left, source['workspace-root-container-layout'])


def tile(window_id):
    """Make a floating window tiled, in its bsp spot."""
    aerospace('eval', f'layout tiling && ({split_in()})', window=window_id)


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
        changed_locked()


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
            restore(row['window-id'], home)
        settle()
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


def float_(window_id):
    """Make a tiled window floating; the others close up without turning."""
    aerospace('eval', '; '.join(['layout floating', *leaving(window_id), 'true']), window=window_id)


def restore(window_id, home):
    """Put a window back from minimize on its own workspace and follow it, as macOS did."""
    aerospace('eval', f'move-node-to-workspace --focus-follows-window {home} && ({split_in()})', window=window_id)


def hold_splits(at):
    """Put back the split a workspace loses when a window is dragged out of it,
    in one quick command, so the two left behind aren't seen stacked. AT is the
    cursor; returns where it was last with the button down."""
    visible = aerospace('list-workspaces', '--monitor', 'all', '--visible').split()
    held = [f"layout --workspace {name} --root {entry['root']}" for name, entry in load_json(SPLITS).items()
            if name in visible and len(entry.get('layouts', ())) > 1 and entry.get('root') in TOWARD]
    held = '; '.join(held)
    until = time.monotonic() + 0.4
    while held and time.monotonic() < until:
        aerospace('eval', held)
        down, now = mouse()
        if not down:
            break
        at = now
    return at


def pick_up(at, window=None, source=None):
    """The tiled window at AT and what is on screen around it, or None. WINDOW and
    the SOURCE workspace it came from, if known already, are not looked for."""
    shown, roots = {}, {}
    for row in json.loads(aerospace('list-windows', '--all', '--json', '--format', '%{window-id} %{workspace} '
                                    '%{workspace-is-visible} %{window-layout} %{workspace-root-container-layout}')):
        if row['workspace-is-visible'] and row['window-layout'] in TOWARD:
            shown.setdefault(row['workspace'], {})[row['window-id']] = row['window-layout']
            roots[row['workspace']] = row['workspace-root-container-layout']
    f = frames({id for ids in shown.values() for id in ids})
    if window:
        return {'window': window, 'source': source, 'shown': shown, 'roots': roots, 'frames': f}
    for source, ids in shown.items():
        for id in ids:
            if id in f and f[id][0] <= at[0] <= f[id][0] + f[id][2] and f[id][1] <= at[1] <= f[id][1] + f[id][3]:
                return {'window': id, 'source': source, 'shown': shown, 'roots': roots, 'frames': f}
    return None


def moved(drag):
    """Whether the window came along with the cursor: text and files are dragged too."""
    was, now = drag['frames'][drag['window']], frames({drag['window']}).get(drag['window'])
    return bool(now) and abs(was[0] - now[0]) + abs(was[1] - now[1]) > 4


def place_among(window_id, workspace, others, root, second):
    """Commands that put a window beside the one other window, or in half of one of the two.

    OTHERS are in order along the row or column; SECOND picks the half or window.
    They work from whatever AeroSpace made of the drag so far, as it may get there
    first or have traded the window with one it passed over."""
    back, fwd = TOWARD[root], AWAY[TOWARD[root]]
    move = lambda id, direction: f'move --boundaries-action stop --window-id {id} {direction}'
    commands = [f'flatten-workspace-tree --workspace {workspace}', f'layout --workspace {workspace} --root {root}']
    # To the end in turn: first, second, this one.
    commands += [move(others[-1], fwd)] * 2 + [move(window_id, fwd)] * 2
    if not second:
        commands.append(move(window_id, back))
    if len(others) == 2:
        commands.append(f'join-with --window-id {window_id} {back}')
    return commands


def carry(drag, display, at):
    """Move the dragged window to the workspace on DISPLAY and into its place there.

    One command, so AeroSpace draws only the result: neither the row of three it
    makes itself nor the stacked pair it leaves behind is seen. Returns what
    follow needs, or None if there was nothing to do."""
    id, source, roots, f = drag['window'], drag['source'], drag['roots'], drag['frames']
    center = lambda id: (f[id][0] + f[id][2] / 2, f[id][1] + f[id][3] / 2)
    target, others = next(((name, [i for i in ids if i != id]) for name, ids in drag['shown'].items() if name != source
                           and any(i != id and display_at(center(i)) == display for i in ids)), (None, []))
    if not others or roots[target] not in TOWARD:
        return None
    along = AXES[roots[target]][0]
    others.sort(key=lambda i: f[i][along])
    ends = [f[others[0]][along], f[others[-1]][along] + f[others[-1]][along + 2]]
    a, b = f[others[0]][along + 2], f[others[-1]][along + 2]
    held = {'window': id, 'workspace': target, 'others': others, 'root': roots[target], 'display': display,
            'along': along, 'border': ends[0] + (ends[1] - ends[0]) * a / (a + b)}
    held['second'] = at[along] >= held['border']
    left = {i: layout for i, layout in drag['shown'].get(source, {}).items() if i != id}
    keep = [f'fullscreen off --window-id {id}', *keep_split(left, roots.get(source))]
    if len(others) > 2:
        split_under(id, target, drag['shown'][target], f, at, keep)
        return held
    aerospace('eval', '; '.join([f'move-node-to-workspace --window-id {id} --focus-follows-window {target}',
                                 *place_among(id, target, others, held['root'], held['second']), *keep, 'true']))
    return held


def split_under(window_id, workspace, layouts, f, at, keep):
    """Split the window under the cursor in a workspace of three or more.

    Only AeroSpace can put the dragged window next to one in the middle, which it
    does within a few milliseconds; joining it there right away needs no list of
    windows first, so the extra column is not left standing."""
    under = next((i for i in layouts if i != window_id and i in f and f[i][0] <= at[0] <= f[i][0] + f[i][2]
                  and f[i][1] <= at[1] <= f[i][1] + f[i][3]), None)
    if under:
        along = AXES[layouts[under]][0]
        back = TOWARD[layouts[under]]
        direction = back if at[along] >= f[under][along] + f[under][along + 2] / 2 else AWAY[back]
        join = f'test %{{workspace}} = {workspace} && join-with {direction}'
        until = time.monotonic() + 0.15
        while time.monotonic() < until:
            try:
                aerospace('eval', join + ''.join(' && ' + step for step in keep), window=window_id)
                return
            except subprocess.CalledProcessError:
                pass  # Not there yet.
    # Let go over a gap, or AeroSpace missed it: split the window used last there.
    aerospace('eval', f"move-node-to-workspace --focus-follows-window --fail-if-noop {workspace} && ({split_in()}); "
              + '; '.join([*keep, 'true']), window=window_id)
    walk_in(window_id, workspace, at)


def follow(held, at):
    """Keep the dragged window in half of whichever of the two windows it is over."""
    if len(held['others']) != 2 or display_at(at) != held['display']:
        return
    past = at[held['along']] - held['border']
    if abs(past) > 20 and (past > 0) != held['second']:
        held['second'] = past > 0
        with tree_lock():
            aerospace('eval', '; '.join(place_among(held['window'], held['workspace'], held['others'],
                                                    held['root'], held['second']) + ['true']))


def watch():
    """Place dragged windows as they go, and settle the moment the focus changes.

    Between events it only reads the mouse button and cursor, which costs no app anything."""
    parent, events = os.getppid(), None
    pressed = display = drag = held = None  # where the button went down; the monitor; what is dragged
    crossed, workspace, due = False, None, None  # due: when to settle after a focus change
    # Once: aerospace-poll.sh and launchd both send it.
    signal.signal(signal.SIGTERM, lambda *_: (signal.signal(signal.SIGTERM, signal.SIG_IGN), sys.exit()))
    atexit.register(lambda: events and events.kill())
    while os.getppid() == parent:  # aerospace-poll.sh is gone otherwise
        if events is None:
            events = subprocess.Popen([AEROSPACE, 'subscribe', '--no-send-initial', 'focus-changed'],
                                      stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        down, at = mouse()
        try:
            if down:
                here = display_at(at)
                if pressed is None:
                    pressed, display = at, here
                if drag is None and abs(at[0] - pressed[0]) + abs(at[1] - pressed[1]) > 4:
                    drag = pick_up(at) or {}
                if here != display:
                    display = here
                    if held:  # Across again, maybe back to where it came from.
                        drag = pick_up(at, held['window'], held['workspace'])
                    if drag and (crossed or moved(drag)):
                        crossed = True
                        with tree_lock():
                            held = carry(drag, here, at)
                            if not held:
                                at = hold_splits(at)
                elif held:
                    follow(held, at)
                last = at
            else:
                if crossed:
                    with tree_lock():
                        settle(last)
                pressed = display = drag = held = None
                crossed = False
            # A closed or moved window hands the focus on.
            if select.select([events.stdout], [], [], 0.01 if down else 0.05)[0]:
                news = os.read(events.stdout.fileno(), 65536)
                if not news:
                    events.wait()  # AeroSpace stopped or is restarting.
                    events = None
                    time.sleep(2)
                    continue
                seen = json.loads(news.splitlines()[-1]).get('workspace')
                # Not during a workspace switch: a query then can flip it back
                # (see aerospace-retile.sh). Nothing has moved there anyway.
                due = time.monotonic() + (0 if seen == workspace else 0.5)
                workspace = seen
            if due and time.monotonic() >= due:
                due = None
                with tree_lock():
                    settle()
        except (subprocess.CalledProcessError, ValueError, KeyError, OSError) as error:
            print('aerospace-place watch:', error, file=sys.stderr, flush=True)


def main(argv):
    follow = argv[-1:] == ['--follow']
    where = argv[1:-1] if follow else argv[1:]
    if argv[:1] == ['send'] and (len(where) == 1 or where in (['--monitor', 'next'], ['--monitor', 'prev'])):
        with tree_lock():
            send(where[-1], follow, monitor=len(where) == 2)
            if not follow:
                settle()  # Else watch does, once the switch is over.
    elif argv[:1] in (['tile'], ['float']) and len(argv) == 2 and argv[1].isdigit():
        with tree_lock():
            (tile if argv[0] == 'tile' else float_)(int(argv[1]))
            settle()
    elif argv == ['settle']:
        with tree_lock():
            settle()
    elif argv == ['watch']:
        watch()
    elif argv == ['changed']:
        changed()
    else:
        sys.exit('Usage: aerospace-place.py settle | changed | watch | tile|float ID | send WORKSPACE|prev|next|--monitor next|prev [--follow]')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (subprocess.CalledProcessError, ValueError, KeyError, OSError) as error:
        sys.exit('aerospace-place: ' + str(getattr(error, 'stderr', '') or error).strip())

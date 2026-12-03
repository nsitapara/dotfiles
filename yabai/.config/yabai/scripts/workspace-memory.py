#!/usr/bin/env python3
"""Remember each window's workspace and put windows back after display changes.

macOS merges, moves and recreates desktops on hotplug, so desktops cannot say
where a window belongs. Window IDs survive, so the workspace is saved per ID,
but only while the applied layout is intact. Hotplug churn never overwrites it.
"""
import fcntl
import json
import os
from pathlib import Path
import sys
import time


sys.path.insert(0, str(Path(__file__).resolve().parents[4]))
from wm_client import run

STATE = Path.home() / '.local/state/dotfiles-wm'
MEMORY = STATE / 'workspace-memory.json'
LAYOUT = STATE / 'display-layout.json'
SPACE_PROPS = 'index,display,label'
WINDOW_PROPS = 'id,space,is-sticky'
DISPLAY_PROPS = 'id,index'


def query(*args):
    result = run('yabai', '-m', 'query', *args, check=False, timeout=2)
    return json.loads(result.stdout) if result.returncode == 0 else None


def settled(spaces, displays, layout):
    """True when the screens and every workspace label match the applied layout."""
    if not layout or {d['id']: d['index'] for d in displays} != {s['id']: s['index'] for s in layout}:
        return False
    labels = {s['label']: s['display'] for s in spaces if s.get('label')}
    return all(labels.get(f'ws{n}') == screen['index']
               for screen in layout for n in screen['workspaces'])


def placements(spaces, windows):
    labels = {s['index']: s['label'] for s in spaces if s.get('label', '').startswith('ws')}
    return {str(w['id']): labels[w['space']] for w in windows
            if w.get('space') in labels and not w.get('is-sticky')}


def moves(memory, spaces, windows):
    """(window, label) pairs for remembered windows away from an existing workspace."""
    present = {s['label'] for s in spaces if s.get('label')}
    current = placements(spaces, windows)
    return [(int(wid), label) for wid, label in memory.items()
            if label in present and current.get(wid) != label
            and any(str(w['id']) == wid for w in windows)]


def load(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def save_once():
    spaces = query('--spaces', SPACE_PROPS)
    windows = query('--windows', WINDOW_PROPS)
    displays = query('--displays', DISPLAY_PROPS)
    if spaces is None or windows is None or displays is None:
        return 1
    if not settled(spaces, displays, load(LAYOUT)):
        return 0
    payload = json.dumps(placements(spaces, windows))
    try:
        if MEMORY.read_text() == payload:
            return 0
    except OSError:
        pass
    temp = MEMORY.with_suffix('.tmp')
    temp.write_text(payload)
    os.replace(temp, MEMORY)
    return 0


def save():
    """Coalesce bursts of focus/space events with one debounced worker."""
    STATE.mkdir(parents=True, exist_ok=True)
    pending = STATE / 'workspace-memory.pending'
    pending.touch()
    rc = 0
    with open(STATE / 'workspace-memory.lock', 'a+') as lock:
        while pending.exists():
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return 0  # The running worker will pick up this request.
            try:
                while pending.exists():
                    pending.unlink(missing_ok=True)
                    time.sleep(0.25)  # Let space switches land before querying yabai.
                    rc = save_once()
            finally:
                fcntl.flock(lock, fcntl.LOCK_UN)
    return rc


def main(action):
    if action == 'save':
        return save()
    if action == 'restore':
        if not MEMORY.exists():
            return 0
        STATE.mkdir(parents=True, exist_ok=True)
        with open(STATE / 'workspace-memory.lock', 'a+') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            spaces = query('--spaces', SPACE_PROPS)
            windows = query('--windows', WINDOW_PROPS)
            if spaces is None or windows is None:
                return 1
            for window, label in moves(load(MEMORY) or {}, spaces, windows):
                if run('yabai', '-m', 'window', str(window), '--space', label,
                       check=False, timeout=2).returncode == 0:
                    print(f'Restored window {window} to {label}.')
        return 0
    print('Usage: workspace-memory.py save|restore', file=sys.stderr)
    return 64


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else ''))
    except (RuntimeError, ValueError, OSError) as error:
        print('Workspace memory: ' + str(error), file=sys.stderr)
        sys.exit(1)

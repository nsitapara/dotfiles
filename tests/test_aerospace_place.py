"""aerospace-place.py: where windows land, and which way each workspace is split."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('aerospace_place', ROOT / 'aerospace-place.py')
assert SPEC and SPEC.loader
place = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(place)


class WalkInTests(unittest.TestCase):
    def test_toward(self):
        # Frames are [x, y, w, h]; W is id 9 on a 1200 x 900 monitor. AeroSpace lists
        # windows by app name, so W's place among them says nothing.
        H, V = 'h_tiles', 'v_tiles'
        left, middle, right = (H, [0, 0, 390, 900]), (H, [405, 0, 390, 900]), (H, [810, 0, 390, 900])
        cases = {
            # name: (other windows, W's layout, where it was dropped, first direction tried)
            'not dragged': ({1: left, 2: middle}, H, None, 'left'),
            'not dragged, in a column': ({1: (V, [0, 0, 1, 1]), 2: (V, [0, 0, 1, 1])}, V, None, 'up'),
            'dropped at the left end': ({1: middle, 2: right}, H, (200, 400), 'right'),
            'dropped at the right end': ({1: left, 2: middle}, H, (1000, 400), 'left'),
            'dropped in the middle, near the left window': ({1: left, 2: right}, H, (450, 400), 'left'),
            'dropped in the middle, near the right window': ({1: left, 2: right}, H, (750, 400), 'right'),
            # Let go before AeroSpace made room: the others still fill the row.
            'on the right half of the left window': ({1: (H, [0, 0, 592, 900]), 2: (H, [607, 0, 592, 900])}, H, (500, 400), 'left'),
            'on the left half of the right window': ({1: (H, [0, 0, 592, 900]), 2: (H, [607, 0, 592, 900])}, H, (700, 400), 'right'),
            # [1 | (W / 2 / 3)] and [1 | (2 / W / 3)], dropped near 3
            'top of a column': ({1: (H, [0, 0, 592, 900]), 2: (V, [607, 305, 592, 290]), 3: (V, [607, 610, 592, 290])}, V, (900, 100), 'down'),
            'inside a column': ({1: (H, [0, 0, 592, 900]), 2: (V, [607, 0, 592, 290]), 3: (V, [607, 610, 592, 290])}, V, (900, 550), 'down'),
        }
        for name, (others, layout, drop, expected) in cases.items():
            for order in (sorted, lambda ids: sorted(ids, reverse=True)):
                with self.subTest(name):
                    windows = {**others, 9: (layout, None)}
                    with patch.object(place, 'tiled', return_value=[(id, windows[id][0]) for id in order(windows)]), \
                            patch.object(place, 'frames', side_effect=lambda ids: {id: windows[id][1] for id in ids}):
                        directions = place.toward(9, '1', drop)
                    self.assertEqual(directions[0], expected)
                    self.assertEqual(len(set(directions)), 2)  # the other side if there is nothing there
        with patch.object(place, 'tiled', return_value=[(1, H), (9, H)]):
            self.assertEqual(place.toward(9, '1', (0, 0)), [])  # a pair stays side by side

    def test_tries_the_other_side_when_nothing_is_there(self):
        import subprocess
        joins = []
        def aerospace(*args):
            joins.append(args[-1])
            if args[-1] == 'left':
                raise subprocess.CalledProcessError(2, args)
        tiled = lambda ws: [(1, 'v_tiles' if 'right' in joins else 'h_tiles'), (2, 'h_tiles'), (9, 'h_tiles')]
        with patch.object(place, 'tiled', side_effect=tiled), patch.object(place, 'aerospace', side_effect=aerospace):
            place.walk_in(9, '1')
        self.assertEqual(joins, ['left', 'right'])

    def test_joins_until_a_window_is_split(self):
        # [1 | (2 / 3) | W] -> [1 | (2 / 3 / W)] -> [1 | (2 / (3 | W))]
        H, V = 'h_tiles', 'v_tiles'
        trees = [[(1, H), (2, V), (3, V), (9, H)], [(1, H), (2, V), (3, V), (9, V)], [(1, H), (2, V), (3, H), (9, H)]]
        joins = []
        def aerospace(*args):
            joins.append(args)
        with patch.object(place, 'tiled', side_effect=lambda ws: trees[len(joins)]), \
                patch.object(place, 'aerospace', side_effect=aerospace):
            place.walk_in(9, '1')
        self.assertEqual(joins, [('join-with', '--window-id', 9, 'left'), ('join-with', '--window-id', 9, 'up')])


class SettleTests(unittest.TestCase):
    def settle(self, windows, root, entry, wide=True, layout=None, dragging=False):
        """Run settle on workspace 1; return the root layout it set (or None) and what it remembers."""
        import json, tempfile
        calls = []
        def aerospace(*args):
            calls.append(args)
            if args[0] == 'list-monitors':
                return '[{"monitor-id": 1, "monitor-appkit-nsscreen-screens-id": 1}]'
            if args[0] == 'list-workspaces':
                return json.dumps([{'workspace': '1', 'monitor-id': 1,
                                    'workspace-root-container-layout': root}])
            if args[0] == 'list-windows':
                return json.dumps([{'window-id': id, 'workspace': '1', 'window-layout': layout or root,
                                    'workspace-root-container-layout': root} for id in windows]
                                  + [{'window-id': 99, 'workspace': '1', 'window-layout': 'floating',
                                      'workspace-root-container-layout': root}])
            return ''
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'splits.json'
            if entry is not None:
                path.write_text(json.dumps({'1': {**entry, 'layouts': {str(i): l for i, l in entry['layouts'].items()}}}))
            with patch.object(place, 'SPLITS', path), patch.object(place, 'aerospace', side_effect=aerospace), \
                    patch.object(place, 'walk_in', side_effect=lambda *args: self.walked.append(args)), \
                    patch.object(place, 'mouse', return_value=(dragging, (0, 0))), \
                    patch.object(place, 'screen_shapes', return_value={1: wide}):
                self.walked = []
                place.settle()
            saved = json.loads(path.read_text())['1']
        layouts = [c for c in calls if c[0] == 'layout']
        for call in layouts:
            self.assertEqual(call[:4], ('layout', '--workspace', '1', '--root'))
        self.assertLessEqual(len(layouts), 1)
        return (layouts[0][4] if layouts else None), saved.get('split')

    def test_settle(self):
        H, V = 'h_tiles', 'v_tiles'
        pair = {'layouts': dict.fromkeys([1, 2], H), 'root': H}
        toggled = {'layouts': dict.fromkeys([1, 2], V), 'root': V, 'split': V}
        # name: (windows now, root now, remembered, wide monitor, root set, split remembered)
        cases = {
            # One window or none: the wanted split is there before the next window is.
            'empty': ([], V, None, True, H, None),
            'single': ([1], V, {'layouts': dict.fromkeys([1, 2], V), 'root': V}, True, H, None),
            'single on a tall monitor': ([1], H, pair, False, V, None),
            'single keeps the toggled split': ([1], H, toggled, True, V, V),
            'empty forgets the toggled split': ([], V, toggled, True, H, None),
            # Windows came or went: back to the wanted split.
            'three to two left stacked': ([2, 3], V, {'layouts': dict.fromkeys([1, 2, 3], H), 'root': H}, True, H, None),
            'an arrival landed stacked': ([1, 2], V, {'layouts': dict.fromkeys([1], H), 'root': H}, True, H, None),
            'arrival keeps the toggled split': ([1, 2], H, {'layouts': dict.fromkeys([1], V), 'root': V, 'split': V}, True, V, V),
            'arrival on a tall monitor': ([1, 2], H, {'layouts': dict.fromkeys([1], V), 'root': V}, False, V, None),
            # Same windows, other root: the user turned it.
            'toggled to stacked': ([1, 2], V, pair, True, None, V),
            'toggled back': ([1, 2], H, toggled, True, None, H),
            'nothing happened': ([1, 2], H, pair, True, None, None),
            'moved to a tall monitor': ([1, 2], H, pair, False, None, None),
            # First run: learn what is there.
            'nothing remembered yet': ([1, 2], V, None, True, None, None),
            # Cmd+comma stacks: neither a split nor an empty workspace.
            'accordion is left alone': ([1, 2], 'h_accordion', pair, True, None, None),
            'arrival in an accordion': ([1, 2, 3], 'h_accordion', toggled, True, None, V),
        }
        for name, (windows, root, entry, wide, expected, split) in cases.items():
            with self.subTest(name):
                self.assertEqual(self.settle(windows, root, entry, wide), (expected, split))

    def test_an_arrival_that_split_nothing_is_walked_in(self):
        H, V = 'h_tiles', 'v_tiles'
        pair = {'layouts': {1: H, 2: H}, 'root': H}
        cases = {
            'squeezed into the row': ([1, 2, 9], pair, False, [(9, '1', None)]),
            # The callback or Cmd+Shift+number already split window 2.
            'already split a window': ([1, 2, 9], {'layouts': {1: H, 2: V}, 'root': H}, False, []),
            'second window': ([1, 9], {'layouts': {1: H}, 'root': H}, False, []),
            'three columns the user made': ([1, 2, 9], {'layouts': {1: H, 2: H, 9: H}, 'root': H}, False, []),
            # Still held: the cursor says which window it is over.
            'still being dragged': ([1, 2, 9], pair, True, [(9, '1', (0, 0))]),
        }
        for name, (windows, entry, dragging, walked) in cases.items():
            with self.subTest(name):
                self.settle(windows, H, entry, dragging=dragging)
                self.assertEqual(self.walked, walked)

    def test_nested_accordion_counts_as_windows(self):
        self.assertEqual(self.settle([1, 2, 3], 'h_tiles', {'layouts': dict.fromkeys([1, 2, 3], 'v_accordion'), 'root': 'h_tiles'},
                                     layout='v_accordion'), (None, None))


class CarryTests(unittest.TestCase):
    def test_carry(self):
        # Two 1200 x 900 monitors side by side. W (9) comes from workspace 3 on the left one.
        full, left, right = [1200, 0, 1200, 900], [1200, 0, 592, 900], [1807, 0, 592, 900]
        cases = {
            # name: (windows on 4 with frames, still on 3, cursor x, others in order, second, commands it must hold)
            'over the left of two': ({2: right, 1: left}, [5], 1500, [1, 2], False, ['join-with --window-id 9 left']),
            'over the right of two': ({2: right, 1: left}, [5], 2000, [1, 2], True, ['join-with --window-id 9 left']),
            'beside a single window': ({1: full}, [5], 1300, [1], False, []),
            'a stacked pair is left behind': ({1: full}, [5, 6], 2000, [1], True,
                                              ['(resize --window-id 5 width +0 || layout --window-id 5 h_tiles)',
                                               '(resize --window-id 6 width +0 || layout --window-id 6 h_tiles)']),
        }
        for name, (there, stay, x, others, second, held) in cases.items():
            with self.subTest(name):
                evals = []
                drag = {'window': 9, 'source': '3', 'shown': {'3': {**dict.fromkeys(stay, 'v_tiles'), 9: 'h_tiles'}, '4': dict.fromkeys(there, 'h_tiles')},
                        'roots': {'3': 'h_tiles', '4': 'h_tiles'},
                        'frames': {**there, 9: [0, 0, 400, 900], 5: [400, 0, 400, 900], 6: [800, 0, 400, 900]}}
                with patch.object(place, 'aerospace', side_effect=lambda *args: evals.append(args)), \
                        patch.object(place, 'display_at', side_effect=lambda at: 1 if at[0] < 1200 else 2):
                    result = place.carry(drag, 2, (x, 400))
                self.assertEqual((result['workspace'], result['others'], result['second']), ('4', others, second))
                self.assertEqual(len(evals), 1)  # one command, so only the result is drawn
                commands = evals[0][1].split('; ')
                self.assertEqual(commands[0], 'move-node-to-workspace --window-id 9 --focus-follows-window 4')
                for command in held:
                    self.assertIn(command, commands)

    def test_splits_the_window_under_the_cursor_among_three(self):
        import subprocess
        # [1 | (2 / 3)] on workspace 4; dropped on the top half of 3. AeroSpace takes a moment to bring W over.
        layouts = {1: 'h_tiles', 2: 'v_tiles', 3: 'v_tiles'}
        f = {1: [0, 0, 600, 900], 2: [600, 0, 600, 450], 3: [600, 450, 600, 450]}
        evals = []
        def aerospace(*args, window=None):
            evals.append((args[1], window))
            if len(evals) < 3:
                raise subprocess.CalledProcessError(1, args)
        with patch.object(place, 'aerospace', side_effect=aerospace):
            place.split_under(9, '4', layouts, f, (900, 500), ['KEEP'])
        self.assertEqual(evals, [('test %{workspace} = 4 && join-with down && KEEP', 9)] * 3)

    def test_carry_leaves_an_empty_monitor_to_aerospace(self):
        drag = {'window': 9, 'source': '3', 'shown': {'3': {5: 'h_tiles', 9: 'h_tiles'}}, 'roots': {'3': 'h_tiles'},
                'frames': {5: [0, 0, 1, 1], 9: [0, 0, 1, 1]}}
        with patch.object(place, 'aerospace', side_effect=AssertionError), patch.object(place, 'display_at', return_value=1):
            self.assertIsNone(place.carry(drag, 2, (0, 0)))


class SendTests(unittest.TestCase):
    def test_send_is_one_command(self):
        import json
        rows = [{'window-id': id, 'workspace': '1', 'window-layout': layout, 'workspace-root-container-layout': 'h_tiles'}
                for id, layout in ((9, 'h_tiles'), (5, 'v_tiles'), (6, 'v_tiles'))]
        cases = {
            'to a workspace': (('4', True), 'move-node-to-workspace --focus-follows-window 4 && ('),
            'without following': (('4', False), 'move-node-to-workspace 4 && ('),
            'to the next workspace': (('next', True), 'move-node-to-workspace --no-stdin --focus-follows-window next && ('),
            'to the next monitor': (('next', True, True), 'move-node-to-monitor --wrap-around --focus-follows-window next && ('),
            'to the workspace it is on': (('1', True), None),
        }
        for name, (args, expected) in cases.items():
            with self.subTest(name):
                evals = []
                def aerospace(*args, window=None):
                    if args[0] == 'eval':
                        evals.append((args[1], window))
                    if args[0] == 'list-monitors':
                        return '[{}, {}]'
                    return json.dumps(rows[:1] if '--focused' in args else rows)
                with patch.object(place, 'aerospace', side_effect=aerospace):
                    place.send(*args)
                self.assertEqual(len(evals), 1 if expected else 0)
                if expected:
                    command, window = evals[0]
                    self.assertEqual(window, 9)
                    self.assertTrue(command.startswith(expected + 'fullscreen off; '), command)
                    self.assertIn('(resize --window-id 5 width +0 || layout --window-id 5 h_tiles)', command)


class RestoreTests(unittest.TestCase):
    def test_a_window_back_from_minimize_returns_home(self):
        import json, tempfile, time
        cases = {
            # id 5 was on ws 6, vanished (minimized), reappears on the focused ws 1.
            'back from minimize': ({'5': {'workspace': '6', 'at': time.time(), 'present': False}}, [('5', '6')]),
            # Present all along and moved by the user: not a restore.
            'moved while visible': ({'5': {'workspace': '6', 'at': time.time(), 'present': True}}, []),
            # Gone longer than a day: opens where you are.
            'minimized long ago': ({'5': {'workspace': '6', 'at': time.time() - 2 * 86400, 'present': False}}, []),
            # Never seen: a new window.
            'new window': ({}, []),
        }
        for name, (memory, expected) in cases.items():
            with self.subTest(name), tempfile.TemporaryDirectory() as tmp:
                path = Path(tmp) / 'memory.json'
                path.write_text(json.dumps(memory))
                rows = json.dumps([{'window-id': 5, 'workspace': '1', 'window-layout': 'h_tiles', 'app-name': 'Terminal'}])
                restored = []
                with patch.object(place, 'MEMORY', path), patch.object(place, 'TREE_LOCK', Path(tmp) / 'tree.lock'), patch.object(place, 'settle'), \
                        patch.object(place, 'MINIMIZED', Path(tmp) / 'minimized.txt'), \
                        patch.object(place.subprocess, 'run'), \
                        patch.object(place, 'aerospace', return_value=rows), \
                        patch.object(place, 'restore', side_effect=lambda id, home: restored.append((str(id), home))):
                    place.changed()
                self.assertEqual(restored, expected)
                saved = json.loads(path.read_text())['5']
                self.assertEqual(saved['present'], True)
                self.assertEqual(saved['workspace'], expected[0][1] if expected else '1')


class MinimizedTests(unittest.TestCase):
    def test_vanished_windows_are_minimized_or_closed(self):
        import json, tempfile, time
        with tempfile.TemporaryDirectory() as tmp:
            path, listing = Path(tmp) / 'memory.json', Path(tmp) / 'minimized.txt'
            now = time.time()
            path.write_text(json.dumps({
                '7': {'workspace': '3', 'app': 'Slack', 'at': now, 'present': True},  # minimized now
                '8': {'workspace': '4', 'app': 'Mail', 'at': now, 'present': True},   # closed now
                '9': {'workspace': '4', 'app': 'Spotify', 'at': now, 'present': True},  # closed, kept alive
            }))
            rows = json.dumps([{'window-id': 5, 'workspace': '1', 'window-layout': 'h_tiles', 'app-name': 'Terminal'}])
            asked = []
            def counts(apps):
                asked.extend(apps)
                return {'Slack': 1}
            # Mail has quit; Slack and Spotify still run.
            answer = lambda *args: 'Slack\nSpotify\nTerminal\n' if args[0] == 'list-apps' else rows
            with patch.object(place, 'MEMORY', path), patch.object(place, 'TREE_LOCK', Path(tmp) / 'tree.lock'), patch.object(place, 'MINIMIZED', listing), \
                    patch.object(place, 'settle'), patch.object(place.subprocess, 'run'), \
                    patch.object(place, 'aerospace', side_effect=answer), \
                    patch.object(place, 'minimized_counts', side_effect=counts):
                place.changed()
            self.assertEqual(sorted(asked), ['Slack', 'Spotify'])  # a quit app is not asked
            saved = json.loads(path.read_text())
            self.assertEqual(sorted(saved), ['5', '7'])  # closed windows are forgotten
            self.assertEqual(listing.read_text(), '7|3|Slack|minimized\n')


if __name__ == '__main__':
    unittest.main()

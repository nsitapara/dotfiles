"""aerospace-place.py stops joining a moved window once it pairs with the last one."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('aerospace_place', ROOT / 'aerospace-place.py')
assert SPEC and SPEC.loader
place = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(place)


class PairedTests(unittest.TestCase):
    def test_paired(self):
        # Frames are [x, y, w, h]; W (id 9) is always last in tree order.
        cases = {
            # [1 | (2 / 9)]: W shares the right half with 2; 1 is twice as tall.
            'pair under a larger window': ({1: [0, 0, 500, 1000], 2: [500, 0, 500, 500], 9: [500, 500, 500, 500]}, True),
            # (1 / 2 / 9): a column of three equal windows, not a pair yet.
            'column of three': ({1: [500, 0, 500, 333], 2: [500, 333, 500, 333], 9: [500, 666, 500, 333]}, False),
            # [1 | 2 | 9]: W just arrived as a narrower or wider column.
            'not the same size': ({1: [0, 0, 400, 1000], 2: [400, 0, 400, 1000], 9: [800, 0, 200, 1000]}, False),
            # [1 | 9]: two windows side by side.
            'only two windows': ({1: [0, 0, 500, 1000], 9: [500, 0, 500, 1000]}, True),
        }
        for name, (frames, expected) in cases.items():
            with self.subTest(name):
                order = [(id, 'h_tiles') for id in frames]
                with patch.object(place, 'tiled', return_value=order), \
                        patch.object(place, 'frames', side_effect=lambda ids: {i: frames[i] for i in ids}):
                    self.assertEqual(place.paired(9, '1'), expected)


class PrimeTests(unittest.TestCase):
    def test_single_window_root_starts_opposite_the_wanted_split(self):
        # The second window's join flips the root: wide monitors end side by side.
        self.assertEqual(place.primed_root(True), 'v_tiles')
        self.assertEqual(place.primed_root(False), 'h_tiles')

    def test_prime_readies_empty_and_single_window_workspaces(self):
        workspaces = [{'workspace': '1', 'monitor-id': 1, 'workspace-root-container-layout': 'h_tiles'},
                      {'workspace': '2', 'monitor-id': 1, 'workspace-root-container-layout': 'h_tiles'},
                      {'workspace': '3', 'monitor-id': 1, 'workspace-root-container-layout': 'v_tiles'},
                      {'workspace': '4', 'monitor-id': 1, 'workspace-root-container-layout': 'h_tiles'}]
        counts = {'1': 1, '2': 2, '3': 1, '4': 0}
        calls = []
        def aerospace(*args):
            calls.append(args)
            if args[0] == 'list-monitors':
                return '[{"monitor-id": 1, "monitor-appkit-nsscreen-screens-id": 1}]'
            if args[0] == 'list-workspaces':
                import json
                return json.dumps(workspaces)
            return ''
        with patch.object(place, 'aerospace', side_effect=aerospace), \
                patch.object(place, 'screen_shapes', return_value={1: True}), \
                patch.object(place, 'tiled', side_effect=lambda ws: [(0, 'h_tiles')] * counts[ws]):
            place.prime()
        self.assertEqual([c for c in calls if c[0] == 'layout'], [('layout', '--workspace', '1', '--root', 'v_tiles'),
                                                                   ('layout', '--workspace', '4', '--root', 'v_tiles')])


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
                with patch.object(place, 'MEMORY', path), patch.object(place, 'prime'), \
                        patch.object(place, 'MINIMIZED', Path(tmp) / 'minimized.txt'), \
                        patch.object(place.subprocess, 'run'), \
                        patch.object(place, 'aerospace', return_value=rows), \
                        patch.object(place, 'restore', side_effect=lambda id, home, layout: restored.append((str(id), home))):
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
            with patch.object(place, 'MEMORY', path), patch.object(place, 'MINIMIZED', listing), \
                    patch.object(place, 'prime'), patch.object(place.subprocess, 'run'), \
                    patch.object(place, 'aerospace', side_effect=answer), \
                    patch.object(place, 'minimized_counts', side_effect=counts):
                place.changed()
            self.assertEqual(sorted(asked), ['Slack', 'Spotify'])  # a quit app is not asked
            saved = json.loads(path.read_text())
            self.assertEqual(sorted(saved), ['5', '7'])  # closed windows are forgotten
            self.assertEqual(listing.read_text(), '7|3|Slack|minimized\n')


if __name__ == '__main__':
    unittest.main()

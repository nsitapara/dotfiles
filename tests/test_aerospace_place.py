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


if __name__ == '__main__':
    unittest.main()

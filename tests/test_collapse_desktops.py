"""collapse-desktops.sh opens Mission Control only when a display has extra desktops."""
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def spaces_plist(per_display):
    """per_display: one list of Space types per display (0 = desktop, 4 = full-screen app)."""
    monitors = [{'Display Identifier': f'display-{n}',
                 'Spaces': [{'ManagedSpaceID': n * 10 + i, 'type': t} for i, t in enumerate(types)]}
                for n, types in enumerate(per_display)]
    return plistlib.dumps({'SpacesDisplayConfiguration': {'Management Data': {'Monitors': monitors}}})


class CollapseDesktopsTests(unittest.TestCase):
    def run_script(self, per_display):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / 'wm').mkdir()
            shutil.copy2(ROOT / 'scripts/wm/collapse-desktops.sh', tmp / 'wm/collapse-desktops.sh')
            (tmp / 'spaces.plist').write_bytes(spaces_plist(per_display))
            (tmp / 'defaults').write_text(f'#!/bin/bash\ncat "{tmp}/spaces.plist"\n')
            (tmp / 'osascript').write_text(f'#!/bin/bash\necho "$@" > "{tmp}/osascript-called"\n')
            for tool in ('defaults', 'osascript'):
                (tmp / tool).chmod(0o755)
            env = dict(os.environ, PATH=f'{tmp}:/usr/bin:/bin')
            result = subprocess.run(['/bin/bash', str(tmp / 'wm/collapse-desktops.sh')],
                                    env=env, capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stderr)
            return (tmp / 'osascript-called').exists()

    def test_opens_mission_control_only_for_extra_desktops(self):
        cases = {
            'one desktop per display': ([[0], [0]], False),
            'full-screen app beside one desktop': ([[0, 4], [0]], False),
            'yabai leftovers': ([[0, 0, 0], [0, 0, 0]], True),
            'one display with a second desktop': ([[0], [0, 0]], True),
        }
        for name, (per_display, expected) in cases.items():
            with self.subTest(name):
                self.assertEqual(self.run_script(per_display), expected)


if __name__ == '__main__':
    unittest.main()

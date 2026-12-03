"""Signal actions must not hold the yabai client sockets they inherit.

yabai forks an action with every client socket it has accepted but not yet
answered. Until the action closes its copy, that client sees no end of reply.
"""
import os
from pathlib import Path
import re
import select
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
YABAIRC = (ROOT / 'yabai/.config/yabai/yabairc').read_text()


def release():
    definition = re.search(r"^release='exec'\n.*?^release=\"\$release; \"$", YABAIRC, re.M | re.S)
    assert definition, 'yabairc no longer defines release'
    return subprocess.run(['/bin/bash', '-c', definition.group(0) + '\nprintf %s "$release"'],
                          capture_output=True, text=True, check=True).stdout


class SignalActionTests(unittest.TestCase):
    def test_every_action_starts_by_closing_inherited_descriptors(self):
        starts = re.findall(r'action=(.{11})', YABAIRC)
        self.assertGreaterEqual(len(starts), 10)
        self.assertEqual(set(starts), {'"$release"\''})

    def test_closing_a_window_runs_the_focus_repair(self):
        events = re.search(r'^for event in (.*); do\n\s+yabai -m signal --add label="dotfiles-focus-\$event"',
                           YABAIRC, re.M)
        assert events, 'yabairc no longer registers the focus repair'
        self.assertIn('window_destroyed', events.group(1).split())

    def test_client_sees_end_of_reply_while_the_action_still_runs(self):
        reader, writer = os.pipe()
        inherited = 20  # yabai's accepted sockets get the lowest free numbers.
        os.dup2(writer, inherited)
        os.close(writer)
        action = subprocess.Popen(['/usr/bin/env', 'sh', '-c', release() + 'sleep 10'],
                                  pass_fds=[inherited])
        try:
            os.close(inherited)  # The daemon answers and closes its own copy.
            ready, _, _ = select.select([reader], [], [], 5)
            self.assertTrue(ready, 'the running action still holds the client socket')
            self.assertEqual(os.read(reader, 1), b'')
            self.assertIsNone(action.poll())
        finally:
            action.kill()
            action.wait()
            os.close(reader)


if __name__ == '__main__':
    unittest.main()

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parent.parent / "scripts/setup-cachyos-system"
CONFIG = '[terminal]\nvt = 1\n\n[default_session]\ncommand = "greeter"\nuser = "greeter"\n'
PAM = """#%PAM-1.0

auth       required     pam_securetty.so
auth       requisite    pam_nologin.so
auth       include      system-local-login
account    include      system-local-login
session    include      system-local-login
"""


class SetupCachyosSystem(unittest.TestCase):
    def check(self, pam=PAM, *args):
        with tempfile.TemporaryDirectory() as temporary:
            etc = Path(temporary)
            (etc / "greetd").mkdir()
            (etc / "pam.d").mkdir()
            (etc / "greetd/config.toml").write_text(CONFIG)
            (etc / "pam.d/greetd").write_text(pam)
            result = subprocess.run((SCRIPT, "--check", *args), text=True, capture_output=True,
                                    env={**os.environ, "ETC": temporary, "SUDO_USER": "someone"})
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((etc / "greetd/config.toml").read_text(), CONFIG)
            self.assertEqual((etc / "pam.d/greetd").read_text(), pam)
            return result

    def test_shows_changes_without_making_them(self):
        output = self.check().stdout
        self.assertIn('+user = "someone"', output)
        self.assertIn(" auth       include      system-local-login\n+-auth ", output)
        self.assertIn(" session    include      system-local-login\n+-session ", output)

    def test_no_autologin(self):
        self.assertNotIn("initial_session", self.check(PAM, "--no-autologin").stdout)

    def test_leaves_an_unusual_pam_file_alone(self):
        self.assertIn("wasn't added", self.check("auth required pam_unix.so\n").stderr)


if __name__ == "__main__":
    unittest.main()

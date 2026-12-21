#!/usr/bin/env python3
"""Check Play version plans, and optionally exercise an offline Android stage."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = Path(sys.argv.pop()).resolve() if len(sys.argv) == 2 and sys.argv[-1].endswith(".zip") else None


def plan(version="1.0.0", code="1", *args):
    return subprocess.run(
        [sys.executable, "-IB", "tools/play.py", "--version", version, "--code", code, *args],
        cwd=ROOT, capture_output=True, text=True,
    )


class PlayVersion(unittest.TestCase):
    def setUp(self):
        self.original = {p: p.read_bytes() for p in (ROOT / "project.godot", ROOT / "export_presets.cfg")}

    def tearDown(self):
        for path, expected in self.original.items():
            self.assertEqual(path.read_bytes(), expected, path.name)

    def test_plan(self):
        result = plan("1.0.0", "1", "--plan")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("com.seancheren.gamemind  1.0.0  Android version code 1", result.stdout)
        self.assertIn("google-play/android/1.0.0", result.stdout)
        self.assertEqual(plan("2.10.99", "2100000000", "--plan").returncode, 0)

    def test_invalid(self):
        for version in ("", "0.1.0", "1.2", "1.02.0", "v1.0.0", "1.0.0/other"):
            self.assertEqual(plan(version, "1", "--plan").returncode, 2, version)
        for code in ("-1", "0", "2100000001", "1.0"):
            self.assertEqual(plan("1.0.0", code, "--plan").returncode, 2, code)
        for options in ((), ("--stage", "."), ("--plan", "--upload")):
            self.assertEqual(plan("1.0.0", "1", *options).returncode, 2)

    @unittest.skipUnless(TEMPLATE, "pass android_source.zip to check staging")
    def test_stage(self):
        with tempfile.TemporaryDirectory() as scratch:
            dest = Path(scratch) / "stage"
            result = plan("81.0.7", "99", "--stage", dest, "--template", TEMPLATE)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn('config/version="81.0.7"', (dest / "project.godot").read_text())
            preset = (dest / "export_presets.cfg").read_text().split("[preset.6]")[-1].splitlines()
            for line in ('name="Android"', 'version/name="81.0.7"', 'version/code=99',
                         'gradle_build/target_sdk="36"', 'gradle_build/export_format=1',
                         'package/signed=false', 'user_data_backup/allow=false', 'permissions/internet=false'):
                self.assertIn(line, preset)
            self.assertTrue((dest / "android/build/gradlew").is_file())
            notices = (dest / "data/LICENSE-android.txt").read_bytes()
            self.assertEqual(notices, (ROOT / "tools/LICENSE-android.txt").read_bytes())
            self.assertIn(b"LLVM Exceptions to the Apache 2.0 License", notices)


if __name__ == "__main__":
    unittest.main()

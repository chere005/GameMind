"""tools/stage.py and the checkout's own content: GameMind stages as it is, an edition overlay (here a made-up
neutral one) brings its files, additions, removals and names; the checkout holds only GameMind's deck; the iOS icon is
opaque RGB. Run from the checkout: py -I tests/test_editions.py (python3 -I on the Mac); temp folders are deleted."""
import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import struct
import sys
import unittest

sys.dont_write_bytecode = True  # no __pycache__ in tools/
src = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("stage", src / "tools/stage.py")
stage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stage)


def png_header(path):
    """(colour type, chunk names) of a PNG."""
    data = Path(path).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", path
    chunks, at = [], 8
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        chunks.append(kind.decode())
        at += 12 + size
    return data[25], chunks


def files(root):
    return {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()}


def overlay(folder, **changes):
    """A made-up edition overlay: TestMind, deck "tame", one extra word and clue."""
    folder.mkdir(parents=True)
    (folder / "edition.gd").write_text('class_name Edition\nconst NAME := "TestMind"\n', encoding="utf-8")
    (folder / "icon.svg").write_text("<svg/>", encoding="utf-8")
    (folder / "export/icons").mkdir(parents=True)
    (folder / "export/icons/ios.png").write_bytes(b"png")
    (folder / "data").mkdir()
    (folder / "data/more.txt").write_text("zzzyx\n", encoding="utf-8")
    (folder / "data/clues.txt").write_text("zyx !Made-up clue\n", encoding="utf-8")
    manifest = {"name": "TestMind", "slug": "testmind", "bundle_id": "com.example.testmind", "user_dir": "TestData",
                "copy": {"edition.gd": "core/edition.gd", "icon.svg": "icon.svg", "export/icons": "export/icons"},
                "append": {"data/more.txt": "data/words.txt", "data/clues.txt": "data/mini.txt"},
                "remove": ["data/mini_tame.txt"]}
    manifest.update(changes)
    (folder / "edition.json").write_text(json.dumps(manifest), encoding="utf-8")
    return folder


class Editions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = TemporaryDirectory()
        cls.base = Path(cls.temp.name)
        cls.game = stage.stage(cls.base / "GameMind")
        cls.overlay = overlay(cls.base / "overlay")
        cls.test = stage.stage(cls.base / "TestMind", cls.overlay)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_refuses_an_existing_or_inner_folder_and_bad_overlays(self):
        with self.assertRaises(ValueError):
            stage.stage(self.game)
        with self.assertRaises(ValueError):
            stage.stage(src / "build/stage-test")
        self.assertFalse((src / "build/stage-test").exists())
        with self.assertRaises(ValueError):
            stage.stage(self.base / "escape", overlay(self.base / "bad1", copy={"../x": "core/x.gd"}))
        with self.assertRaises(ValueError):
            stage.stage(self.base / "nameless", overlay(self.base / "bad2", bundle_id=""))
        self.assertFalse((self.base / "escape").exists() or (self.base / "nameless").exists())

    def test_info(self):
        self.assertEqual([stage.manifest(None)[k] for k in ("name", "slug", "bundle_id")], ["GameMind", "gamemind", "com.seancheren.sudokumind"])
        self.assertEqual(stage.manifest(self.overlay)["slug"], "testmind")

    def test_gamemind_stage_is_the_checkout(self):
        g = self.game
        for rel in ("project.godot", "export_presets.cfg", "icon.svg", "core/edition.gd", "data/words.txt", "data/mini.txt"):
            self.assertEqual((g / rel).read_bytes(), (src / rel).read_bytes(), rel)
        self.assertEqual(files(g / "export/icons"), files(src / "export/icons"))
        self.assertEqual(files(g / "core"), {f for f in files(src / "core") if "__pycache__" not in f})
        for rel in stage.LEFT_OUT:
            self.assertFalse((g / rel).exists(), rel)
        self.assertFalse((g / ".git").exists() or (g / ".godot").exists() or (g / "build").exists())
        self.assertTrue((g / "export/icons/.gdignore").exists() and (g / "tools/linux.sh").exists())
        for f in ("body.ttf", "title.ttf", "strong.ttf", "OFL.txt"):
            self.assertTrue((g / "fonts" / f).exists(), f)

    def test_overlay_files_additions_removals_and_names(self):
        t, o = self.test, self.overlay
        self.assertEqual((t / "core/edition.gd").read_bytes(), (o / "edition.gd").read_bytes())
        self.assertEqual((t / "icon.svg").read_bytes(), (o / "icon.svg").read_bytes())
        self.assertEqual((t / "export/icons/ios.png").read_bytes(), b"png")
        self.assertTrue((t / "data/words.txt").read_bytes().startswith((src / "data/words.txt").read_bytes()))
        self.assertTrue((t / "data/words.txt").read_text(encoding="utf-8").endswith("\nzzzyx\n"))
        self.assertTrue((t / "data/mini.txt").read_text(encoding="utf-8").endswith("zyx !Made-up clue\n"))
        self.assertFalse((t / "data/mini_tame.txt").exists())
        project = (t / "project.godot").read_text(encoding="utf-8")
        presets = (t / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertIn('config/name="TestMind"', project)
        self.assertIn('config/custom_user_dir_name="TestData"', project)
        self.assertEqual(presets.count('application/bundle_identifier="com.example.testmind"'), 2)  # macOS, iOS
        for line in ('application/product_name="TestMind"', 'export_path="build/mac/TestMind.app"',
                     'export_path="build/ios/TestMind.ipa"', 'export_path="build/windows/TestMind.exe"',
                     'export_path="build/linux-arm64/TestMind"'):
            self.assertIn(line, presets)
        for text in (project, presets):
            for old in ("GameMind", "gamemind", "SudokuMind", "sudokumind"):
                self.assertNotIn(old, text)
        # Shared code is untouched.
        for rel in ("ui/app.gd", "core/words.gd", "tests/test.gd", "main.tscn"):
            self.assertEqual((t / rel).read_bytes(), (src / rel).read_bytes(), rel)

    def test_checkout_holds_gamemind_deck_only(self):
        self.assertEqual(sorted(p.name for p in (src / "core/lists").glob("*.gd")), ["tame.gd"])
        self.assertFalse((src / "editions").exists())
        self.assertEqual(sorted(p.name for p in (src / "data").glob("mini_*.txt")), ["mini_tame.txt"])
        self.assertFalse((src / "data/blocked.txt").exists())
        clues = (src / "data/mini.txt").read_text(encoding="utf-8").splitlines()
        self.assertTrue(clues and not [c for c in clues if c.split(" ", 1)[1].startswith("!")])
        self.assertIn('TONE := "tame"', (src / "core/edition.gd").read_text(encoding="utf-8"))

    def test_dictionary_has_no_slurs(self):
        words_spec = importlib.util.spec_from_file_location("words", src / "tools/words.py")
        words = importlib.util.module_from_spec(words_spec)
        words_spec.loader.exec_module(words)
        listed = (src / "data/words.txt").read_text(encoding="utf-8").split()
        self.assertGreater(len(listed), 50000)
        self.assertEqual(len(words.SLURS), 34)
        self.assertEqual([w for w in listed if words.fingerprint(w) in words.SLURS], [])

    def test_ios_icon_has_no_alpha(self):
        colour, chunks = png_header(src / "export/icons/ios.png")
        self.assertEqual(colour, 2, "colour type %d: App Store Connect wants RGB" % colour)
        self.assertNotIn("tRNS", chunks)
        self.assertIn('icons/icon_1024x1024="res://export/icons/ios.png"', (src / "export_presets.cfg").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Copy an isolated Godot project: GameMind, or an edition from an overlay folder.

    py -I tools/stage.py <new dir>                          GameMind (the checkout as it is)
    py -I tools/stage.py <overlay dir> <new dir>            an edition
    py -I tools/stage.py --edition <overlay dir> <new dir>  the same
    py -I tools/stage.py --info [--edition <overlay dir>]   prints "<name> <slug> <bundle id>" (for the lanes)

(python3 -I on the Mac.) The new dir must not exist and must be outside the checkout. An overlay holds edition.json:

    {"name": "...", "slug": "...", "bundle_id": "...", "user_dir": "...",
     "copy": {"<overlay path>": "<stage path>", ...},    files or folders, replacing what is there
     "append": {"<overlay path>": "<stage path>", ...},  added to the end of a staged file (words, clues)
     "remove": ["<stage path>", ...]}                    files the edition does not ship

and the stage gets the edition's name (config/name and every export name), site slug, bundle id and user data folder
in project.godot and export_presets.cfg. Nothing from .git, .godot, build/ or user data; the checkout-only tools stay
out.
"""
import argparse
import json
from pathlib import Path, PurePosixPath
import shutil

ROOT = Path(__file__).resolve().parents[1]
BASE = {"name": "GameMind", "slug": "gamemind", "bundle_id": "com.seancheren.sudokumind", "user_dir": "SudokuMind"}
FOLDERS = ("core", "ui", "data", "fonts", "palette", "export", "tests", "tools")
FILES = ("main.tscn", "project.godot", "export_presets.cfg", "icon.svg", "icon.svg.import", "LICENSE")
# Checkout-only tools and their test.
LEFT_OUT = {"tools/words.py", "tools/mini.py", "tools/stage.py", "tests/test_editions.py"}


STORE_BUNDLE = "com.seancheren.gamemind"


def manifest(edition):
    """The edition's settings ({} keys filled from GameMind's for none)."""
    if edition is None:
        return dict(BASE, copy={}, append={}, remove=[])
    data = json.loads((Path(edition) / "edition.json").read_text(encoding="utf-8"))
    for key in BASE:
        if not isinstance(data.get(key), str) or not data[key]:
            raise ValueError("edition.json needs %s" % key)
    data.setdefault("copy", {})
    data.setdefault("append", {})
    data.setdefault("remove", [])
    for rel in list(data["copy"]) + list(data["copy"].values()) + list(data["append"]) + list(data["append"].values()) + data["remove"]:
        if PurePosixPath(rel).is_absolute() or ".." in PurePosixPath(rel).parts:
            raise ValueError("edition.json path must stay inside its folder: %s" % rel)
    return data


def stage(output, edition=None):
    info = manifest(edition)
    dest = Path(output).resolve()
    if dest.exists() or dest == ROOT or ROOT in dest.parents:
        raise ValueError("Choose a new directory outside the checkout")
    dest.mkdir(parents=True)
    for folder in FOLDERS:
        for file in sorted((ROOT / folder).rglob("*")):
            relative = file.relative_to(ROOT).as_posix()
            if not file.is_file() or file.is_symlink() or relative in LEFT_OUT or relative.startswith("tools/githooks/"):
                continue
            if file.name.startswith(".") and file.name != ".gdignore" or "__pycache__" in file.parts:
                continue
            _copy(file, dest / relative)
    for f in FILES:
        _copy(ROOT / f, dest / f)
    if edition is None:
        return dest
    overlay = Path(edition).resolve()
    for source, target in info["copy"].items():
        src = overlay / source
        if src.is_dir():
            for file in sorted(src.rglob("*")):
                if file.is_file():
                    _copy(file, dest / target / file.relative_to(src))
        else:
            _copy(src, dest / target)
    for source, target in info["append"].items():
        staged = dest / target
        text = staged.read_bytes()
        if text and not text.endswith(b"\n"):
            text += b"\n"
        staged.write_bytes(text + (overlay / source).read_bytes())
    for rel in info["remove"]:
        (dest / rel).unlink(missing_ok=True)
    renames = [(BASE["name"], info["name"]), (BASE["slug"], info["slug"]), (BASE["bundle_id"], info["bundle_id"]),
               ('config/custom_user_dir_name="%s"' % BASE["user_dir"], 'config/custom_user_dir_name="%s"' % info["user_dir"])]
    for rel in ("project.godot", "export_presets.cfg"):
        target = dest / rel
        text = target.read_bytes().decode("utf-8")  # bytes: line ends stay as they are
        for old, new in renames:
            text = text.replace(old, new)
        target.write_bytes(text.encode("utf-8"))
    return dest


def _copy(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--edition", type=Path, help="overlay folder holding edition.json")
    parser.add_argument("--app-store", action="store_true", help="use the registered iOS ID in the GameMind store stage")
    parser.add_argument("--info", action="store_true", help='print "<name> <slug> <bundle id>" and stop')
    parser.add_argument("paths", nargs="*", type=Path, help="[overlay dir] <new dir>")
    args = parser.parse_args()
    edition, paths = args.edition, list(args.paths)
    if len(paths) == 2 and edition is None:
        edition = paths.pop(0)
    if args.app_store and edition is not None:
        parser.error("GameMind's store identifier cannot be used by another edition")
    if args.info:
        if paths:
            parser.error("--info takes no paths")
        m = manifest(edition)
        print(m["name"], m["slug"], STORE_BUNDLE if args.app_store else m["bundle_id"])
    elif len(paths) != 1:
        parser.error("give one new directory (and at most one overlay)")
    else:
        dest = stage(paths[0], edition)
        if args.app_store:
            presets = dest / "export_presets.cfg"
            config = presets.read_text(encoding="utf-8")
            before, marker, rest = config.partition('platform="iOS"')
            ios, sep, after = rest.partition("\n[preset.3]")
            field = 'application/bundle_identifier="%s"'
            if not marker or not sep or ios.count(field % BASE["bundle_id"]) != 1:
                parser.error("Unexpected iOS preset")
            ios = ios.replace(field % BASE["bundle_id"], field % STORE_BUNDLE)
            presets.write_text(before + marker + ios + sep + after, encoding="utf-8")
        print(dest)

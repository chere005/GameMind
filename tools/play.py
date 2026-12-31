#!/usr/bin/env python3
"""Plan or stage an unsigned Google Play AAB without changing any website presets.

Supply an unmodified Godot 4.8 stable Android source template and a new stage
outside the checkout. tools/android.sh bundle does the rest: it exports the stage
as a release bundle, signs and checks it. No credentials or uploads here.
"""
import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = "com.seancheren.gamemind"


def preset(version, code):
    return f'''
[preset.6]

name="Android"
platform="Android"
runnable=false
advanced_options=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="data/*,fonts/*.txt,palette/palette.json,LICENSE"
exclude_filter="tests/*, tools/*, export/*, android/*"
export_path="../GameMind-{version}-{code}.aab"
script_export_mode=2

[preset.6.options]

gradle_build/use_gradle_build=true
gradle_build/export_format=1
gradle_build/min_sdk="24"
gradle_build/target_sdk="36"
architectures/armeabi-v7a=true
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=true
version/code={code}
version/name="{version}"
package/unique_name="{PACKAGE}"
package/name="GameMind"
package/signed=false
launcher_icons/main_192x192="res://export/icons/web-192.png"
launcher_icons/adaptive_foreground_432x432="res://export/icons/android-foreground.png"
launcher_icons/adaptive_background_432x432="res://export/icons/android-background.png"
user_data_backup/allow=false
permissions/internet=false
'''


def replace_one(path, original, new):
    text = path.read_text(encoding="utf-8")
    if text.count(original) != 1:
        raise ValueError(f"Unexpected template in {path.name}, expected {original}")
    path.write_text(text.replace(original, new), encoding="utf-8")


def stage(dest, template, version, code):
    if dest.exists() or dest == ROOT or ROOT in dest.parents:
        raise ValueError("Use a new directory outside this checkout")
    if not template.is_file():
        raise ValueError("Missing Godot Android source template")
    subprocess.run([sys.executable, "-I", str(ROOT / "tools/stage.py"), str(dest)], check=True)
    project = dest / "project.godot"
    content = project.read_text(encoding="utf-8")
    if 'config/name="GameMind"' not in content:
        raise ValueError("Unexpected edition")
    old = re.search(r'^config/version="[^"]+"$', content, re.M).group()
    replace_one(project, old, f'config/version="{version}"')
    exports = dest / "export_presets.cfg"
    if "[preset.6]" in exports.read_text(encoding="utf-8"):
        raise ValueError("Android preset would conflict")
    with exports.open("a", encoding="utf-8") as stream:
        stream.write(preset(version, code))
    shutil.copyfile(ROOT / "tools/LICENSE-android.txt", dest / "data/LICENSE-android.txt")
    android = dest / "android"
    android.mkdir()
    (android / ".gdignore").touch()
    (android / ".build_version").write_text("4.8.stable\n", encoding="utf-8")
    build = android / "build"
    with zipfile.ZipFile(template) as archive:
        archive.extractall(build)
    (build / "gradlew").chmod(0o755)
    # The installed tools. The NDK only strips libraries here, and Godot ships them stripped.
    config = build / "config.gradle"
    replace_one(config, "buildTools         : '36.1.0'", "buildTools         : '36.0.0'")
    replace_one(config, "ndkVersion         : '29.0.14206865'", "ndkVersion         : '27.1.12297006'")
    # Never let the build install SDK packages by itself: their licences are Sean's to accept.
    with (build / "gradle.properties").open("a", encoding="utf-8") as stream:
        stream.write("\nandroid.builder.sdkDownload=false\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", required=True)
    parser.add_argument("--code", type=int, required=True)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--plan", action="store_true")
    mode.add_argument("--stage", type=Path)
    parser.add_argument("--template", type=Path)
    args = parser.parse_args()
    if not re.fullmatch(r"[1-9][0-9]*(?:\.(?:0|[1-9][0-9]*)){2}", args.version):
        parser.error("Expected a version like 1.0.0")
    if not 1 <= args.code <= 2100000000:
        parser.error("Version code out of range")
    if args.stage and not args.template:
        parser.error("Supply --template with --stage")
    print(f"{PACKAGE}  {args.version}  Android version code {args.code}")
    print(f"Private tag once live: google-play/android/{args.version}")
    if args.stage:
        stage(args.stage.resolve(), args.template.resolve(), args.version, args.code)


if __name__ == "__main__":
    main()

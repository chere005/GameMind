#!/bin/bash
# iPhone lane: export iOS preset, theme-follow launch screen, build, install.
# Usage: tools/ios.sh [--edition <overlay dir>] [build dir] [--patch-only]   (stops after export + patch; no mount needed with a dir)
# Exports a stage (tools/stage.py) of GameMind, or of the edition in the overlay.
# Default dir is in the ClaudeDev build image (APFS, ~/Library/Developer/ClaudeDev).
# Adds tap to share (export/ios/tap-share.swift) and its URL scheme, the edition's slug.
# Godot writes one fixed launch colour; the patch swaps it for a dark (#0f1115)/light (#f6f5f2) set matching Style.
# Needs Godot 4.8 iOS template, Xcode, a signed-in Apple Development team.
set -euo pipefail
here=$PWD
cd "$(dirname "$0")/.."

godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
area=${MIND_BUILD_AREA:-$HOME/Library/Developer/ClaudeDev}
. tools/signing.sh
if [ -z "${APPLE_TEAM_ID:-}" ]; then select_developer_id; fi
team=$APPLE_TEAM_ID
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { echo "Invalid APPLE_TEAM_ID" >&2; exit 1; }

overlay= patch_only=0 args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --patch-only) patch_only=1 ;;
    --edition) [ -d "${2:-}" ] || { echo "--edition needs an overlay folder" >&2; exit 1; }; overlay=$(cd "$here" && cd "$2" && pwd); shift ;;
    *) args+=("$1") ;;
  esac
  shift
done
store_flag=
if [ -n "${MIND_STORE_VERSION:-}" ] && [ -z "$overlay" ]; then store_flag=--app-store; fi
read -r edition slug bundle < <(python3 -I tools/stage.py --info $store_flag ${overlay:+--edition "$overlay"})
[ -n "$bundle" ] || { echo "no edition settings" >&2; exit 1; }
dir=${args[0]:-$area/$edition/ios}
case "$dir" in /*) ;; *) dir=$here/$dir ;; esac  # the export runs from the stage

if [ -z "${args[0]:-}" ]; then
  mount | grep -q " on $area (apfs" || { echo "APFS build image is not mounted at $area" >&2; exit 1; }
fi

echo "== stage $edition"
proj_root=$(mktemp -d "${TMPDIR:-/tmp}/$edition-ios-stage.XXXXXXXX")
trap 'rm -rf "$proj_root"' EXIT
python3 -I tools/stage.py $store_flag ${overlay:+--edition "$overlay"} "$proj_root/$edition" > /dev/null
cd "$proj_root/$edition"
if [ -n "${MIND_STORE_VERSION:-}" ]; then
  # Set the displayed version in the temporary project only, before Godot reads it.
  [ "$patch_only" = 1 ] && [[ "$MIND_STORE_VERSION" =~ ^[1-9][0-9]*\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || exit 1
  sed -i '' "s|^config/version=.*|config/version=\"$MIND_STORE_VERSION\"|" project.godot
  grep -Fxq "config/version=\"$MIND_STORE_VERSION\"" project.godot
fi
"$godot" --headless --editor --import --path . > /dev/null 2>&1 || true
grep -q "^config/name=\"$edition\"$" project.godot || { echo "this project is not $edition" >&2; exit 1; }

echo "== export"
rm -rf "$dir/$edition" "$dir/$edition.xcodeproj" && mkdir -p "$dir"
# The team id is not in the repo: the iOS preset gets it for this export only, then is put back.
presets=$(mktemp)
cp export_presets.cfg "$presets"
trap 'rm -f "$presets"; rm -rf "$proj_root"' EXIT
sed -i '' "s/^application\/app_store_team_id=\"\"$/application\/app_store_team_id=\"$team\"/" export_presets.cfg
grep -q "^application/app_store_team_id=\"$team\"$" export_presets.cfg
"$godot" --headless --path . --export-release iOS "$dir/$edition.ipa" > "$dir/export.log" 2>&1
cp "$presets" export_presets.cfg
test -d "$dir/$edition.xcodeproj"
# Godot's iOS Info.plist declares no non-exempt encryption (App Store Connect then skips the export-compliance question).
plist=$(find "$dir/$edition" -maxdepth 2 -name '*-Info.plist' | head -1)
[ "$(plutil -extract ITSAppUsesNonExemptEncryption raw "$plist")" = false ] || { echo "$plist does not set ITSAppUsesNonExemptEncryption false" >&2; exit 1; }

echo "== launch screen follows the theme"
python3 -I - "$dir/$edition" <<'PY'
import json, re, sys, pathlib
root = pathlib.Path(sys.argv[1])
def color(h):
    return {"color-space": "srgb", "components": {"alpha": "1.000", "red": "0x" + h[0:2], "green": "0x" + h[2:4], "blue": "0x" + h[4:6]}}
def entry(h, mode=None):
    e = {"color": color(h), "idiom": "universal"}
    if mode:
        e["appearances"] = [{"appearance": "luminosity", "value": mode}]
    return e
dark, light = "0F1115", "F6F5F2"
colorset = root / "Images.xcassets/LaunchBackground.colorset"
colorset.mkdir(parents=True, exist_ok=True)
(colorset / "Contents.json").write_text(json.dumps({
    "colors": [entry(dark), entry(dark, "dark"), entry(light, "light")],
    "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
board = root / "Launch Screen.storyboard"
xml = board.read_text()
xml, n = re.subn(r'(<view key="view"[^\n]*>.*?)<color key="backgroundColor"[^\n]*/>',
                 r'\1<color key="backgroundColor" name="LaunchBackground"/>', xml, count=1, flags=re.S)
f = lambda h: 'red="%.6f" green="%.6f" blue="%.6f"' % tuple(int(h[i:i+2], 16) / 255 for i in (0, 2, 4))
named = '<namedColor name="LaunchBackground"><color %s alpha="1" colorSpace="custom" customColorSpace="sRGB"/></namedColor>' % f(dark)
xml, m = re.subn(r'(<resources>\n)', r'\1        ' + named + '\n', xml, count=1)
if n != 1 or m != 1:
    sys.exit("launch screen storyboard has an unexpected layout")
board.write_text(xml)
PY
echo "== tap to share"
# Godot's template compiles an empty dummy.swift and a dummy.cpp: the Swift file takes the first one's place, the second starts it.
[ "$(grep -vcE '^/\*.*\*/$|^$' "$dir/$edition/dummy.swift")" = 1 ] || { echo "dummy.swift is not the empty one this lane replaces" >&2; exit 1; }
cp export/ios/tap-share.swift "$dir/$edition/dummy.swift"
cat >> "$dir/$edition/dummy.cpp" <<'CPP'

// tools/ios.sh: tap to share, in dummy.swift
extern "C" void tap_share_start(void);
__attribute__((constructor)) static void tap_share_load() { tap_share_start(); }
CPP
if plutil -extract CFBundleURLTypes xml1 -o /dev/null "$plist" 2>/dev/null; then echo "$plist already has URL types" >&2; exit 1; fi
plutil -insert CFBundleURLTypes -json "[{\"CFBundleURLName\":\"$bundle\",\"CFBundleURLSchemes\":[\"$slug\"]}]" "$plist"
if [ "$patch_only" = 1 ]; then echo "patched $dir"; exit 0; fi

echo "== build"
xcodebuild -project "$dir/$edition.xcodeproj" -scheme "$edition" -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$dir/DerivedData" \
  CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM="$team" -allowProvisioningUpdates build > "$dir/build.log" 2>&1
app=$dir/DerivedData/Build/Products/Release-iphoneos/$edition.app
test -d "$app"

echo "== install"
# Paired, reachable devices that already have the app; others skipped.
json=$(mktemp)
xcrun devicectl list devices --json-output "$json" > /dev/null 2>&1
python3 -I -c '
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    c = d["connectionProperties"]
    if c.get("pairingState") == "paired" and c.get("tunnelState") != "unavailable":
        print(d["identifier"])' "$json" | while read -r id; do
  xcrun devicectl device info apps --device "$id" 2>/dev/null | grep -q "$bundle" || continue
  xcrun devicectl device install app --device "$id" "$app" > /dev/null 2>&1 && echo "installed on $id" || true
done
rm -f "$json"

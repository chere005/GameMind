#!/bin/bash
# Usage: tools/dtp.sh [--check-signing] [--edition <overlay dir>]   (GameMind without one; an edition overlay is a separate repo)
# Release lane for one app, built from a stage (tools/stage.py: an isolated copy, with the overlay's files if any): test, export, publish web + Mac (arm64, Intel) + Windows (zip + setup.exe) + Linux (x86_64, arm64 tar.gz) + Android (apk, GameMind only) downloads, a signed SHA256SUMS.txt, install Mac app, tag, push, build/install iPhone app.
# dtp = tdtp: tests always run.
# Needs a clean `main` with an untagged config/version, Godot 4.8 + Web/macOS/Windows(x86_64)/Linux(x86_64, arm64)/iOS templates,
# ssh to the web host, the Developer ID cert, Xcode (iPhone step), makensis (brew install makensis) for the Windows setup,
# the Android SDK, Java and GameMind's Android key (tools/android.sh),
# and the update signing key (default ~/.mindgames/update-key.pem or $MIND_UPDATE_KEY; README: Updates).
# Downloads + release.json (read by the seancheren.com installers page) sit in /<slug>/downloads/ (slug: gamemind, or
# the overlay's edition.json); GitHub serves none. Only the GameMind run tags and pushes; an edition ships the same
# version from the same main (and a clean overlay). A private edition publishes nothing and tags its overlay.
# Rollback: restore /home/protected/<slug>-previous-<version> to /home/public/<slug>.
set -euo pipefail

overlay=
check_only=0
if [ "${1:-}" = --check-signing ]; then check_only=1; shift; fi
case "${1:-}" in
  "") ;;
  --edition) [ -d "${2:-}" ] || { echo "usage: tools/dtp.sh [--edition <overlay dir>]" >&2; exit 1; }; overlay=$(cd "$2" && pwd) ;;
  *) echo "usage: tools/dtp.sh [--edition <overlay dir>]" >&2; exit 1 ;;
esac
cd "$(dirname "$0")/.."
read -r name slug bundle < <(python3 -I tools/stage.py --info ${overlay:+--edition "$overlay"})
# A private edition ("private": true in edition.json) is never published: no web build, downloads, feed or
# installers row; it is built, installed here and on the phone, and its overlay repo gets the tag.
private=0
if [ -n "$overlay" ]; then
  private=$(python3 -I -c 'import json, sys; print(int(bool(json.load(open(sys.argv[1])).get("private", False))))' "$overlay/edition.json")
fi
[ -n "$bundle" ] || { echo "no edition settings" >&2; exit 1; }

godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
. tools/signing.sh
host=ssh.nyc1.nearlyfreespeech.net
url=https://seancheren.com/$slug
app=build/mac/$name.app
# The deploy lock, if this Mac has one: DEPLOY_LOCK_ON (a file that exists while it is on) and DEPLOY_LOCK_PUSH (its
# upload command) in the environment or the untracked machine settings, as in BoardMind.
machine=${MIND_MACHINE_ENV:-.local/machine.env}
setting() { [ ! -f "$machine" ] || sed -n "s/^$1=//p" "$machine" | tail -1 | sed -e 's/^"\(.*\)"$/\1/' -e "s|^\\\$HOME/|$HOME/|"; }
lock_on=${DEPLOY_LOCK_ON:-$(setting DEPLOY_LOCK_ON)}
lock_push=${DEPLOY_LOCK_PUSH:-$(setting DEPLOY_LOCK_PUSH)}
locked() { [ -n "$lock_on" ] && [ -e "$lock_on" ]; }
! locked || [ -x "$lock_push" ] || { echo "the deploy lock is on, but DEPLOY_LOCK_PUSH is not a command" >&2; exit 1; }
updatekey=${MIND_UPDATE_KEY:-$HOME/.mindgames/update-key.pem}  # private, outside every repo; signs SHA256SUMS.txt
updatepub=data/update-key.pub.pem  # its public half, committed, built into the app
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)

if [ "$check_only" = 1 ]; then
  check_release_signing
  echo "Signing prerequisites passed for $name"
  exit 0
fi

[ "$(git branch --show-current)" = main ] || { echo "release from main" >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "commit or remove local changes first" >&2; exit 1; }
[ -z "$overlay" ] || [ -z "$(git -C "$overlay" status --porcelain)" ] || { echo "commit or remove the overlay's local changes first" >&2; exit 1; }
if [ "$private" = 1 ] && git -C "$overlay" rev-parse -q --verify "refs/tags/$version" >/dev/null; then
  echo "$name $version is already tagged in the overlay: bump config/version" >&2; exit 1
fi
if [ -z "$overlay" ] && git rev-parse -q --verify "refs/tags/$version" >/dev/null; then
  echo "$version is already tagged: bump config/version" >&2; exit 1
fi

[ -n "$overlay" ] || tools/android.sh check
command -v makensis >/dev/null || { echo "makensis is missing: brew install makensis" >&2; exit 1; }
check_release_signing
echo "== stage $name"
checkout=$PWD
proj_root=$(mktemp -d "${TMPDIR:-/tmp}/$slug-stage.XXXXXXXX")
python3 -I tools/stage.py ${overlay:+--edition "$overlay"} "$proj_root/$name" > /dev/null
cd "$proj_root/$name"

echo "== import"
import_log=$(mktemp)
if ! "$godot" --headless --editor --import --path . > "$import_log" 2>&1 || grep -Eq '^(SCRIPT )?ERROR:' "$import_log"; then
  cat "$import_log" >&2
  rm -f "$import_log"
  exit 1
fi
rm -f "$import_log"

echo "== test"
tests/lane.sh
"$godot" --headless --path . -s tests/test.gd 2>&1 | awk '
  { print }
  /^(SCRIPT )?ERROR:/ { error=1 }
  $0 == "0 failed" { passed=1 }
  END { exit !(passed && !error) }
' 
# The edition's own checks, when the overlay brings them.
if [ -f tests/edition.gd ]; then
  "$godot" --headless --path . -s tests/edition.gd 2>&1 | awk '
    { print }
    /^(SCRIPT )?ERROR:/ { error=1 }
    $0 == "0 failed" { passed=1 }
    END { exit !(passed && !error) }
  '
fi
# The updater (Mac, Windows, Linux asset choice, signatures, the Linux swap); loopback only.
"$godot" --headless --path . -s tests/update.gd 2>&1 | awk '
  /^(SCRIPT )?ERROR:|^FAIL/ { print; error=1 }
  $0 == "0 failed" { print; passed=1 }
  END { exit !(passed && !error) }
'
# Rounded corners: the lint, then every screen drawn and measured on four screen scales (no pixelated curve ships).
tools/round-check.sh --full

echo "== export $version"
# .gdignore stops Godot importing its own output.
rm -rf build && mkdir -p build/web/downloads build/mac build/windows build/linux-x86_64 build/linux-arm64 && touch build/.gdignore
"$godot" --headless --path . --export-release Web build/web/index.html > build/export-web.log 2>&1
"$godot" --headless --path . --export-release macOS "$app" > build/export-mac.log 2>&1
"$godot" --headless --path . --export-release Windows "build/windows/$name.exe" > build/export-windows.log 2>&1
"$godot" --headless --path . --export-release Linux "build/linux-x86_64/$name" > build/export-linux-x86_64.log 2>&1
"$godot" --headless --path . --export-release "Linux arm64" "build/linux-arm64/$name" > build/export-linux-arm64.log 2>&1
test -s build/web/index.wasm && test -s build/web/index.pck && test -x "$app/Contents/MacOS/$name" && test -s "build/windows/$name.exe"
test -x "build/linux-x86_64/$name" && test -x "build/linux-arm64/$name"
# Licence requires notices in every build.
"$godot" --headless --path . -s tools/notices.gd -- build/web/COPYRIGHT.txt
cp build/web/COPYRIGHT.txt "$app/Contents/Resources/"
# Universal template; check both archs.
for arch in arm64 x86_64; do lipo "$app/Contents/MacOS/$name" -verify_arch "$arch"; done  # some lipo versions refuse two at once
codesign --force --options runtime --timestamp --sign "$identity" "$app"
codesign --verify --deep --strict "$app"

dl=build/web/downloads
if [ "$private" = 1 ]; then
  echo "== private edition: no downloads, no publish"
  # Private editions skip the download loop, so submit the installed universal bundle here.
  ditto -c -k --keepParent "$app" build/notarize-universal.zip
  xcrun notarytool submit build/notarize-universal.zip --keychain-profile "$profile" --wait > build/notarize-universal.log 2>&1 \
    && grep -q "status: Accepted" build/notarize-universal.log || { cat build/notarize-universal.log >&2; exit 1; }
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  spctl --assess --type execute "$app"
  test ! -e data/update-key.pub.pem || { echo "a private edition must not ship the update key (edition.json remove)" >&2; exit 1; }
else
echo "== downloads"
# One signed app per arch, cut from the universal build.
for arch in arm64 x86_64; do
  thin=build/mac-$arch/$name.app
  mkdir -p "build/mac-$arch" && ditto "$app" "$thin"
  lipo "$app/Contents/MacOS/$name" -thin "$arch" -output "$thin/Contents/MacOS/$name"
  codesign --force --options runtime --timestamp --sign "$identity" "$thin"
  codesign --verify --deep --strict "$thin"
  ditto -c -k --keepParent "$thin" "build/notarize-$arch.zip"
  xcrun notarytool submit "build/notarize-$arch.zip" --keychain-profile "$profile" --wait > "build/notarize-$arch.log" 2>&1 \
    && grep -q "status: Accepted" "build/notarize-$arch.log" || { cat "build/notarize-$arch.log" >&2; echo "$arch was not notarized" >&2; exit 1; }
  xcrun stapler staple "$thin" > /dev/null
  xcrun stapler validate "$thin" > /dev/null
  codesign --verify --deep --strict "$thin"
  ditto -c -k --keepParent "$thin" "$dl/$name-$version-macOS-$arch.zip"
done
cp build/web/COPYRIGHT.txt build/windows/
(cd build/windows && zip -q "../../$dl/$name-$version-windows-x64.zip" "$name.exe" COPYRIGHT.txt)
# Windows: per-user setup (the in-app updater runs it with /S /UPDATE); the bare-exe zip stays for compatibility.
LC_ALL=en_US.UTF-8 makensis -V2 -DAPP_NAME="$name" -DAPP_VERSION="$version" -DSRC_DIR="$PWD/build/windows" \
  -DOUT_FILE="$PWD/$dl/$name-$version-windows-x64-setup.exe" tools/windows/installer.nsi
test -s "$dl/$name-$version-windows-x64-setup.exe"
# Linux: one folder per arch (binary with embedded pck, .desktop, icon, README, notices); the updater replaces it in place.
for arch in x86_64 arm64; do
  LINUX_WORK=build tools/linux.sh package "$name" "$version" "$arch" "build/linux-$arch/$name" export/icons/linux.png build/web/COPYRIGHT.txt "$dl" > /dev/null
  LINUX_WORK=build tools/linux.sh verify "$dl/$name-$version-linux-$arch.tar.gz" "$name" "$arch"
done
# Android: GameMind only, from the checkout (a stage has no tools/stage.py), signed with its own key.
apk=
if [ -z "$overlay" ]; then
  "$checkout/tools/android.sh" build "$PWD/build/android" > /dev/null
  apk=$name-$version-android.apk
  cp "build/android/$apk" "$dl/"
fi
# The apps verify this signature with the key built into them before they trust any download.
(cd "$dl" && shasum -a 256 *.zip *-setup.exe *.tar.gz $apk > SHA256SUMS.txt \
  && openssl dgst -sha256 -sign "$updatekey" -out SHA256SUMS.txt.sig SHA256SUMS.txt)
openssl dgst -sha256 -verify "$updatepub" -signature "$dl/SHA256SUMS.txt.sig" "$dl/SHA256SUMS.txt" > /dev/null
# release.json mimics a GitHub release (what the installers page reads).
python3 -I - "$dl" "$version" "$url/downloads" <<'PY'
import json, pathlib, sys, time
dl, version, base = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
assets = [{"name": f.name, "size": f.stat().st_size, "browser_download_url": f"{base}/{f.name}"}
          for f in sorted(dl.glob("*")) if f.name != "release.json"]
release = {"tag_name": version, "published_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "assets": assets}
(dl / "release.json").write_text(json.dumps(release, indent=1) + "\n")
PY

# Keep the web runtime notices with the web export, separate from desktop packages.
printf '\n' >> build/web/COPYRIGHT.txt
cat tools/LICENSE-web.txt >> build/web/COPYRIGHT.txt
echo "== publish $url/"
# Where a deploy lock is on, only its gate can reach the website: it checks the signed downloads and uploads them, the
# site, then the feed, and refreshes the installers page. Earlier downloads stay.
if locked; then
  "$lock_push" "$slug" site=build/web
else
# Upload beside live, verify, swap; keep one previous copy.
stage=$(ssh -o BatchMode=yes "$host" "mktemp -d /home/protected/$slug-stage.XXXXXXXX")
case "$stage" in
  /home/protected/"$slug"-stage.????????) ;;
  *) echo "unexpected stage path: $stage" >&2; exit 1 ;;
esac
trap 'ssh -o BatchMode=yes "$host" rm -rf "$stage"' EXIT
rsync -rptz -e 'ssh -o BatchMode=yes' build/web/ "$host:$stage/"
ssh -o BatchMode=yes "$host" sh -s -- "$stage" "$version" "$slug" <<'REMOTE'
set -eu
stage=$1
live=/home/public/$3
previous=/home/protected/$3-previous-$2
test -s "$stage/index.html" && test -s "$stage/index.wasm" && test -s "$stage/index.pck" && test -s "$stage/downloads/release.json"
chmod 755 "$stage"
test ! -e "$previous" && test ! -L "$previous"
if [ -e "$live" ]; then
  test -d "$live" && test ! -L "$live"
  mv "$live" "$previous"
fi
mv "$stage" "$live" || { if [ -d "$previous" ]; then mv "$previous" "$live"; fi; exit 1; }
REMOTE
trap - EXIT
fi
# Live only when the site serves the built bytes. The edge cache serves old copies for minutes, so ask for ?x=<random>.
fresh() { echo "$1?x=$(openssl rand -hex 8)"; }
for f in index.html index.js index.wasm index.pck COPYRIGHT.txt; do
  served=$(curl -fsS --retry 5 --retry-delay 2 "$(fresh "$url/$f")" | shasum -a 256)
  [ "$served" = "$(shasum -a 256 < "build/web/$f")" ] || { echo "$url/$f is not this build" >&2; exit 1; }
done
for f in "$dl"/*; do
  size=$(curl -fsSI --retry 5 --retry-delay 2 "$(fresh "$url/downloads/$(basename "$f")")" | tr -d '\r' | sed -n 's/^[Cc]ontent-[Ll]ength: //p' | tail -1)
  [ "$size" = "$(stat -f %z "$f")" ] || { echo "$url/downloads/$(basename "$f") is not this build" >&2; exit 1; }
done

locked || ssh -o BatchMode=yes "$host" 'touch /home/protected/installers-refresh'  # the gate does it itself
fi

echo "== install /Applications/$name.app"
# Replace only the puzzle bundle. An unrelated app can share a display name.
target=/Applications/$name.app
backup=$(mktemp -d "$HOME/CLAUDIO/$name-before-$version.XXXXXXXX")
stage=$(mktemp -d "/Applications/.$slug-install.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$name.app"
codesign --verify --deep --strict "$stage/$name.app"
puzzle_bundle() {
  [ ! -L "$1" ] && [ "$(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist")" = "$bundle" ]
}
puzzle_bundle "$stage/$name.app"
if [ -e "$target" ] || [ -L "$target" ]; then
  puzzle_bundle "$target" || { echo "Another app occupies $target" >&2; exit 1; }
  mv "$target" "$backup/"
fi
if ! mv "$stage/$name.app" "$target" || ! codesign --verify --deep --strict "$target"; then
  if [ -d "$target" ] && puzzle_bundle "$target"; then mv "$target" "$backup/unverified.app"; fi
  if [ -d "$backup/$name.app" ]; then mv "$backup/$name.app" "$target"; fi
  exit 1
fi
for former in /Applications/PuzzleMind.app /Applications/SudokuMind.app; do
  if [ -z "$overlay" ] && [ -d "$former" ] && puzzle_bundle "$former"; then mv "$former" "$backup/"; fi
done
rmdir "$stage"
trap - EXIT

cd "$checkout"
if [ -z "$overlay" ]; then
  echo "== tag and push $version"
  git tag "$version"
  git push --atomic origin main "$version"
  echo "Released $name $version: $url/"
elif [ "$private" = 1 ]; then
  echo "== tag the overlay $version"
  git -C "$overlay" tag "$version"
  git -C "$overlay" push --atomic origin HEAD "$version"
  echo "Released $name $version privately (installed here; overlay tagged $version)"
else
  echo "Released $name $version: $url/"
fi

echo "== iPhone"
# Release is out; this only refreshes the phone. Runs whenever Xcode is present; builds in the ClaudeDev image.
if xcodebuild -version > /dev/null 2>&1; then
  tools/ios.sh ${overlay:+--edition "$overlay"} || echo "iPhone build did not finish"
else
  echo "skipped: Xcode is not available"
fi
rm -rf "$proj_root"

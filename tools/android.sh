#!/bin/bash
# The Android download: GameMind-<version>-android.apk, signed with GameMind's own Android key (not Google Play: tools/play.py).
#   tools/android.sh build <new folder>    stages, exports (ARM, 32 and 64 bit), signs and verifies; prints the APK path
#   tools/android.sh check                 the key, SDK and Java are here (tools/dtp.sh asks before it starts)
#   tools/android.sh verify <apk>          package, version, no permissions, architectures, alignment, signature, notices
# Needs Godot 4.8 with its Android templates, Java 17 or newer, the Android SDK's build-tools (35 or newer) and platform-tools
# (in ~/.config/gamemind/android-sdk, or the SDK of $GAMEMIND_ANDROID_SDK) and the key:
# ~/.config/gamemind/android-release.keystore with its password in android-release.keystore.password, or
# $GAMEMIND_ANDROID_KEYSTORE. Android refuses an update signed with another key, so never replace it. Its certificate:
CERTIFICATE=f441f4933c16eb5d43fc48a3623be114473ede5953e0fc8186c12058410d2c1a
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
ANDROID_HOME=${GAMEMIND_ANDROID_SDK:-$HOME/.config/gamemind/android-sdk}
JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home}
export ANDROID_HOME JAVA_HOME
PATH=$JAVA_HOME/bin:$PATH
package=com.seancheren.gamemind
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
key=${GAMEMIND_ANDROID_KEYSTORE:-$HOME/.config/gamemind/android-release.keystore}
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)
IFS=. read -r major minor patch <<< "$version"
code=$((major * 10000 + minor * 100 + patch))  # 2.13.0 is 21300: every release is higher than the last

die() { echo "$*" >&2; exit 1; }
tool() { # the newest build-tools copy of a program
  local found
  found=$(ls -d "$ANDROID_HOME"/build-tools/*/"$1" 2>/dev/null | sort -V | tail -1)
  [ -n "$found" ] || die "no $1 in $ANDROID_HOME/build-tools"
  echo "$found"
}

verify() {
  local apk=$1 facts certificates names
  facts=$("$(tool aapt2)" dump badging "$apk")
  grep -q "^package: name='$package' versionCode='$code' versionName='$version'" <<< "$facts" || die "$apk: wrong package or version"
  # AndroidX declares one permission for the app's own receivers; the game asks the phone for nothing.
  ! grep "^uses-permission" <<< "$facts" | grep -qv "name='$package\.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'" || die "$apk: asks for permissions"
  ! grep -q "^application-debuggable" <<< "$facts" || die "$apk: debuggable"
  grep -q "^native-code: 'arm64-v8a' 'armeabi-v7a'$" <<< "$facts" || die "$apk: wrong architectures"
  "$(tool zipalign)" -c -P 16 4 "$apk" > /dev/null || die "$apk: not aligned"
  certificates=$("$(tool apksigner)" verify --print-certs "$apk") || die "$apk: bad signature"
  grep -q "certificate SHA-256 digest: $CERTIFICATE$" <<< "$certificates" || die "$apk: not signed with GameMind's Android key"
  names=$(unzip -Z1 "$apk")
  for f in assets/data/LICENSE-android.txt assets/data/words.txt assets/LICENSE; do
    grep -qx "$f" <<< "$names" || die "$apk: $f is missing"
  done
}

check() {
  [ -s "$key" ] && [ -s "$key.password" ] || die "the Android key or its password is missing: $key"
  [ -x "$JAVA_HOME/bin/java" ] || die "no Java in $JAVA_HOME"
  tool aapt2 > /dev/null; tool zipalign > /dev/null; tool apksigner > /dev/null
  [ -s "$HOME/Library/Application Support/Godot/export_templates/4.8.stable/android_release.apk" ] || die "Godot 4.8's Android template is missing"
}

build() {
  local out=$1 work stage settings apk f
  [ ! -e "$out" ] || die "choose a new folder"
  check
  mkdir -p "$out"
  out=$(cd "$out" && pwd)
  work=$out/work
  stage=$work/GameMind
  python3 -I tools/stage.py "$stage" > /dev/null
  cp tools/LICENSE-android.txt "$stage/data/"
  cat >> "$stage/export_presets.cfg" <<PRESET

[preset.6]

name="Android"
platform="Android"
runnable=false
advanced_options=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="data/*,fonts/*.txt,palette/palette.json,LICENSE"
exclude_filter="tests/*, tools/*, export/*"
export_path=""
script_export_mode=2

[preset.6.options]

gradle_build/use_gradle_build=false
gradle_build/export_format=0
architectures/armeabi-v7a=true
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code=$code
version/name="$version"
package/unique_name="$package"
package/name="GameMind"
package/signed=false
launcher_icons/main_192x192="res://export/icons/web-192.png"
launcher_icons/adaptive_foreground_432x432="res://export/icons/android-foreground.png"
launcher_icons/adaptive_background_432x432="res://export/icons/android-background.png"
user_data_backup/allow=false
permissions/internet=false
PRESET
  ! grep -c '^\[preset\.6\]$' "$stage/export_presets.cfg" | grep -qv '^1$' || die "preset 6 is taken"
  # Godot reads the SDK and Java folders from the editor's settings only: a home folder of its own leaves Sean's alone.
  settings="$work/home/Library/Application Support/Godot"
  mkdir -p "$settings"
  ln -s "$HOME/Library/Application Support/Godot/export_templates" "$settings/export_templates"
  printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' \
    "$work/sdk" "$JAVA_HOME" > "$settings/editor_settings-4.8.tres"
  # Godot 4.8 insists on these folders even for an unsigned export, which runs nothing from them. The tools that align
  # and sign below are the real SDK's.
  mkdir -p "$work/sdk/build-tools" "$work/sdk/platforms/android-36" "$work/sdk/cmdline-tools/latest" "$work/sdk/cmake/3.22.1"
  ln -s "$ANDROID_HOME/platform-tools" "$work/sdk/platform-tools"
  ln -s "$(dirname "$(tool apksigner)")" "$work/sdk/build-tools/36.1.0"
  local step
  for step in import export; do
    set -- --import
    [ $step = import ] || set -- --export-release Android "$work/unsigned.apk"
    if ! HOME="$work/home" "$godot" --headless --path "$stage" "$@" > "$work/$step.log" 2>&1 \
      || grep -Eq '^(SCRIPT )?ERROR:' "$work/$step.log"; then
      tail -40 "$work/$step.log" >&2; die "Android $step failed"
    fi
  done
  test -s "$work/unsigned.apk" || die "no APK came out"
  apk=$out/GameMind-$version-android.apk
  "$(tool zipalign)" -P 16 4 "$work/unsigned.apk" "$work/aligned.apk"
  "$(tool apksigner)" sign --ks "$key" --ks-pass "file:$key.password" --v4-signing-enabled false --out "$apk" "$work/aligned.apk"
  (cd "$root" && verify "$apk")
  rm -rf "$work"
  echo "$apk"
}

case "${1:-}" in
  check) check ;;
  build) [ $# = 2 ] || die "usage: tools/android.sh build <new folder>"; build "$2" ;;
  verify) [ $# = 2 ] && [ -f "$2" ] || die "usage: tools/android.sh verify <apk>"; verify "$2" ;;
  *) die "usage: tools/android.sh check | build <new folder> | verify <apk>" ;;
esac

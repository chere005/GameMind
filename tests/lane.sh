#!/bin/bash
# Lane checks without Godot, network or signing: tools/linux.sh packages and verifies the Linux archives (fake ELF
# binaries), and tools/dtp.sh + export_presets.cfg build, package, list and sign them beside the Mac and Windows ones.
# Run: tests/lane.sh   (exit 0 only if every check passes; prints "0 failed")
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; failed=$((failed+1)); fi; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/gamemind-lane.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export LINUX_WORK=$tmp

# A 64-byte ELF64 header for the machine (62 x86-64, 183 aarch64), a body naming the game's files, the GDPC trailer.
# The fourth argument "pie" makes the position-independent kind Godot 4.8 builds: a dynamic section flagged PIE.
fake_elf() {
  python3 -I - "$1" "$2" "${3:-1}" "${4:-}" <<'PY'
import struct, sys
path, machine, pck, pie = sys.argv[1], int(sys.argv[2]), sys.argv[3] == "1", sys.argv[4] == "pie"
head = b"\x7fELF" + bytes([2, 1, 1, 0]) + bytes(8) + struct.pack("<HHIQQQIHHHHHH", 3 if pie else 2, machine, 1, 0x400000, 64 if pie else 0, 0, 0, 64, 56, int(pie), 64, 0, 0)
if pie:
    head += struct.pack("<IIQQQQQQ", 2, 6, 120, 120, 120, 32, 32, 8) + struct.pack("<QQQQ", 0x6ffffffb, 0x08000000, 0, 0)
body = b"GDPC main.tscn ui/app.gdc data/words.txt project.binary GDPC" if pck else b"no pack here"
open(path, "wb").write(head + bytes(64) + body)
PY
  chmod 755 "$1"
}
# The binary's tar entry: mode, owner and group as listed by tar -tv.
binary_entry() { [ "$(tar -tvzf "$1" | awk '$NF == "GameMind/GameMind" { print $1, $2, $3 }')" = "-rwxr-xr-x 0 0" ]; }
# The first tar entry is the GameMind/ folder, as in BoardMind's archives (the PC found it missing).
folder_entry() { [ "$(tar -tvzf "$1" | head -1 | awk '{ print $1, $2, $3, $NF }')" = "drwxr-xr-x 0 0 GameMind/" ]; }
mkdir -p "$tmp/out" "$tmp/x86_64" "$tmp/arm64"
fake_elf "$tmp/x86_64/GameMind" 62
fake_elf "$tmp/arm64/GameMind" 183
printf 'notices\n' > "$tmp/COPYRIGHT.txt"

for arch in x86_64 arm64; do
  archive=$(tools/linux.sh package GameMind 9.8.0 "$arch" "$tmp/$arch/GameMind" export/icons/linux.png "$tmp/COPYRIGHT.txt" "$tmp/out")
  check "linux $arch: archive named for the updater" '[ "$(basename "$archive")" = "GameMind-9.8.0-linux-$arch.tar.gz" ] && [ -s "$tmp/out/GameMind-9.8.0-linux-$arch.tar.gz" ]'
  check "linux $arch: layout, ELF arch, pck verified" 'tools/linux.sh verify "$archive" GameMind "$arch" 2>/dev/null'
  check "linux $arch: one GameMind folder, numeric root owner, executable binary" 'binary_entry "$archive" && ! tar -tzf "$archive" | grep -qv "^GameMind/"'
  check "linux $arch: the GameMind/ folder entry comes first, 755, root" 'folder_entry "$archive"'
  check "linux $arch: README says how to run it" 'tar -xzOf "$archive" GameMind/README.txt | grep -q "Run: ./GameMind"'
done
# The README's menu-entry line, run from an unpacked folder whose path has a space, writes a quoted Exec.
menu_entry() {
  local d="$tmp/My Games" home="$tmp/home"
  mkdir -p "$d" "$home" && d=$(cd "$d" && pwd) && tar -xzf "$tmp/out/GameMind-9.8.0-linux-x86_64.tar.gz" -C "$d" || return 1
  (cd "$d/GameMind" && HOME=$home sh -c "$(sed -n 's/^Menu entry: //p' README.txt)") || return 1
  grep -qx "Exec=\"$d/GameMind/GameMind\"" "$home/.local/share/applications/GameMind.desktop" \
    && grep -qx "Icon=$d/GameMind/GameMind.png" "$home/.local/share/applications/GameMind.desktop"
}
check "linux: the README's menu entry quotes the program's path" menu_entry
for arch in x86_64 arm64; do
  fake_elf "$tmp/$arch/GameMind" "$([ $arch = arm64 ] && echo 183 || echo 62)" 1 pie
  mkdir -p "$tmp/pie"
  archive=$(tools/linux.sh package GameMind 9.8.0 "$arch" "$tmp/$arch/GameMind" export/icons/linux.png "$tmp/COPYRIGHT.txt" "$tmp/pie")
  check "linux $arch: a position-independent binary (Godot 4.8) is verified" 'file -b "$tmp/$arch/GameMind" | grep -q "pie executable" && tools/linux.sh verify "$archive" GameMind "$arch" 2>/dev/null'
done
check "linux: the wrong architecture is refused, position-independent too" '! tools/linux.sh verify "$tmp/pie/GameMind-9.8.0-linux-arm64.tar.gz" GameMind x86_64 2>/dev/null'
check "linux: the wrong architecture is refused" '! tools/linux.sh verify "$tmp/out/GameMind-9.8.0-linux-arm64.tar.gz" GameMind x86_64 2>/dev/null'
check "linux: unknown architectures are refused" '! tools/linux.sh package GameMind 9.8.0 x86_32 "$tmp/x86_64/GameMind" export/icons/linux.png "$tmp/COPYRIGHT.txt" "$tmp/out" 2>/dev/null'
fake_elf "$tmp/x86_64/GameMind" 62 0
nopck=$(tools/linux.sh package GameMind 9.7.0 x86_64 "$tmp/x86_64/GameMind" export/icons/linux.png "$tmp/COPYRIGHT.txt" "$tmp/out")
check "linux: a binary without the game's pck is refused" '! tools/linux.sh verify "$nopck" GameMind x86_64 2>/dev/null'
mkdir -p "$tmp/extra/GameMind" && (cd "$tmp/extra" && tar -xzf "$tmp/out/GameMind-9.8.0-linux-x86_64.tar.gz" && touch GameMind/extra.sh && tar -czf ../extra.tar.gz GameMind)
(cd "$tmp/extra" && rm GameMind/extra.sh && tar --no-recursion -czf ../nodir.tar.gz GameMind/GameMind GameMind/GameMind.desktop GameMind/GameMind.png GameMind/COPYRIGHT.txt GameMind/README.txt)
check "linux: an archive without the GameMind/ folder entry is refused" '! tools/linux.sh verify "$tmp/nodir.tar.gz" GameMind x86_64 2>/dev/null'
check "linux: an extra file in the archive is refused" '! tools/linux.sh verify "$tmp/extra.tar.gz" GameMind x86_64 2>/dev/null'

# The lane and the presets.
# Linux presets: name -> architecture, only those with the pck embedded.
linux_presets() {
  awk '/^\[preset\.[0-9]+\]$/ { name=""; linux=0 } /^name=/ { name=$0; sub(/^name="/, "", name); sub(/"$/, "", name) }
    /^platform="Linux"$/ { linux=1; n=name } /^binary_format\/embed_pck=true$/ && linux { e[n]=1 }
    /^binary_format\/architecture=/ && linux { a=$0; sub(/.*="/, "", a); sub(/"$/, "", a); arch[n]=a }
    END { for (k in arch) if (e[k]) print k ": " arch[k] }' export_presets.cfg | LC_ALL=C sort
}
check "presets: Linux x86_64 and arm64, pck embedded" '[ "$(linux_presets)" = "$(printf "Linux arm64: arm64\nLinux: x86_64")" ]'
check "dtp: the web build adds Emscripten and musl notices after packaging" 'grep -Fqx "cat tools/LICENSE-web.txt >> build/web/COPYRIGHT.txt" tools/dtp.sh && grep -Fq "Emscripten authors" tools/LICENSE-web.txt && grep -Fq "Rich Felker" tools/LICENSE-web.txt'
check "dtp: exports both Linux presets" 'grep -q -- "--export-release Linux \"build/linux-x86_64/\$name\"" tools/dtp.sh && grep -q -- "--export-release \"Linux arm64\" \"build/linux-arm64/\$name\"" tools/dtp.sh'
check "dtp: packages and verifies each Linux arch" 'grep -q "for arch in x86_64 arm64; do" tools/dtp.sh && grep -q "tools/linux.sh package \"\$name\"" tools/dtp.sh && grep -q "tools/linux.sh verify" tools/dtp.sh'
check "dtp: GameMind by default, an edition from --edition <overlay>, each from its own stage" 'grep -q -- "--edition) \[ -d" tools/dtp.sh && grep -q "tools/stage.py --info \${overlay:+--edition \"\$overlay\"}" tools/dtp.sh && grep -q "tools/stage.py \${overlay:+--edition \"\$overlay\"} \"\$proj_root/\$name\"" tools/dtp.sh'
check "dtp: only the GameMind run tags and pushes" 'grep -B3 "git tag \"\$version\"" tools/dtp.sh | grep -q "if \[ -z \"\$overlay\" \]; then"'
check "dtp: a private edition publishes nothing and tags only its overlay" 'grep -q "\"private\", False" tools/dtp.sh && grep -q "private edition: no downloads, no publish" tools/dtp.sh && grep -q "git -C \"\$overlay\" tag \"\$version\"" tools/dtp.sh'
check "dtp: notarizes the private universal bundle before installation" 'sed -n "/private edition: no downloads/,/^else$/p" tools/dtp.sh | grep -q "notarytool submit build/notarize-universal.zip --keychain-profile" && grep -q "stapler validate" tools/dtp.sh'
check "dtp: runs an edition's own tests when the stage has them" 'grep -q "tests/edition.gd" tools/dtp.sh'
check "ios: takes an overlay, stages it, checks the export-compliance key" 'grep -q -- "--edition) \[ -d" tools/ios.sh && grep -Fq "tools/stage.py \$store_flag \${overlay:+--edition \"\$overlay\"}" tools/ios.sh && grep -q "ITSAppUsesNonExemptEncryption" tools/ios.sh'
check "ios: adds tap to share and its link; both halves name the same two files" 'grep -Fxq "cp export/ios/tap-share.swift \"\$dir/\$edition/dummy.swift\"" tools/ios.sh && grep -q "plutil -insert CFBundleURLTypes" tools/ios.sh && grep -q "tap_share_start" tools/ios.sh && [ "$(cat core/tap_share.gd export/ios/tap-share.swift | grep -oE "\"tap-(offer|seed)\.txt\"" | sort | uniq -c | awk "\$1 == 2" | wc -l | tr -d " ")" = 2 ]'
check "stage: GameMind by default (checkout only: a stage has no stage.py)" '[ ! -f tools/stage.py ] || [ "$(python3 -I tools/stage.py --info)" = "GameMind gamemind com.seancheren.sudokumind" ]'
check "lanes: both scripts parse" 'bash -n tools/dtp.sh && bash -n tools/ios.sh && bash -n tools/linux.sh && bash -n tools/android.sh'
check "dtp: the signed sums list the Linux archives" 'grep -q "shasum -a 256 \*.zip \*-setup.exe \*.tar.gz \$apk > SHA256SUMS.txt" tools/dtp.sh'
check "dtp: GameMind's Android app is built, checked for its key first, and only for GameMind" 'grep -Fqx "[ -n \"\$overlay\" ] || tools/android.sh check" tools/dtp.sh && grep -B1 "tools/android.sh\" build" tools/dtp.sh | grep -Fq "if [ -z \"\$overlay\" ]"'
check "play: the bundle is signed with the pinned key, and its build installs no SDK packages by itself" 'grep -Fq "= \$CERTIFICATE ] || die \"not signed" tools/android.sh && grep -Fq "android.builder.sdkDownload=false" tools/play.py'
check "android: the certificate is pinned and the key stays outside the repository" 'grep -Eqx "CERTIFICATE=[0-9a-f]{64}" tools/android.sh && ! git ls-files 2>/dev/null | grep -q "\.keystore"'
check "dtp: release.json lists every download" 'grep -q "for f in sorted(dl.glob(\"\*\")) if f.name != \"release.json\"" tools/dtp.sh'
check "dtp: runs these lane checks and the updater tests" 'grep -qx "tests/lane.sh" tools/dtp.sh && grep -q "tests/update.gd" tools/dtp.sh'

check "dtp: a deploy lock sends the site through its gate instead of ssh" 'sed -n "/^if locked; then$/,/^else$/p" tools/dtp.sh | grep -Fqx "  \"\$lock_push\" \"\$slug\" site=build/web" && grep -q "^locked || ssh" tools/dtp.sh'
check "signing: a private edition gets the notary profile too" 'grep -B1 "if \[ \"\$private\" = 0 \]; then" tools/signing.sh | grep -q "profile="'

check "signing: one Developer ID, team, profile and matching update key" "bash tests/signing.sh"
echo "$failed failed"
[ "$failed" = 0 ]

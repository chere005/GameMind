#!/bin/bash
# Linux downloads: package and verify <App>-<version>-linux-<arch>.tar.gz (one folder <App>/ holding the binary with
# its embedded pck, <App>.desktop, <App>.png, README.txt, COPYRIGHT.txt). The in-app updater replaces exactly these.
#   tools/linux.sh package <App> <version> <arch> <binary> <png> <COPYRIGHT.txt> <out dir>   prints the archive path
#   tools/linux.sh verify <archive> <App> <arch>    layout, ELF arch (file(1)), the pck holds the game
# Scratch folders go in $LINUX_WORK (default $TMPDIR). Run by tools/dtp.sh; tests/lane.sh covers both.
set -euo pipefail
work=${LINUX_WORK:-${TMPDIR:-/tmp}}

files() { printf '%s\n' "$1/" "$1/$1" "$1/$1.desktop" "$1/$1.png" "$1/COPYRIGHT.txt" "$1/README.txt"; }

# What file(1) says of a binary, as an extended regular expression. Godot 4.8 builds a "pie executable", 4.6 did not.
elf_arch() {
  case "$1" in
    x86_64) echo "ELF 64-bit LSB (pie )?executable, x86-64" ;;
    arm64) echo "ELF 64-bit LSB (pie )?executable, ARM aarch64" ;;
    *) echo "unknown architecture $1" >&2; return 1 ;;
  esac
}

package() {
  local app=$1 version=$2 arch=$3 binary=$4 png=$5 notices=$6 out
  out=$(cd "$7" && pwd)
  elf_arch "$arch" > /dev/null
  local stage
  stage=$(mktemp -d "$work/linux-package.XXXXXXXX")
  local dir=$stage/$app
  mkdir "$dir" && chmod 755 "$dir"
  cp "$binary" "$dir/$app" && chmod 755 "$dir/$app"
  cp "$png" "$dir/$app.png"
  cp "$notices" "$dir/COPYRIGHT.txt"
  cat > "$dir/$app.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$app
Exec=$app
Icon=$app
Terminal=false
Categories=Game;
EOF
  cat > "$dir/README.txt" <<EOF
$app $version for Linux ($arch). Run: ./$app
Menu entry: mkdir -p ~/.local/share/applications && sed "s|^Exec=.*|Exec=\\"\$PWD/$app\\"|; s|^Icon=.*|Icon=\$PWD/$app.png|" $app.desktop > ~/.local/share/applications/$app.desktop
EOF
  chmod 644 "$dir/$app.png" "$dir/COPYRIGHT.txt" "$dir/$app.desktop" "$dir/README.txt"
  local archive=$out/$app-$version-linux-$arch.tar.gz
  # ustar, no macOS metadata or xattrs, numeric root owner: GNU tar unpacks it without warnings. The <App>/ folder entry
  # comes first (755), as in BoardMind's archives.
  (cd "$stage" && COPYFILE_DISABLE=1 tar --format ustar --no-mac-metadata --no-xattrs --uid 0 --gid 0 --numeric-owner \
    --no-recursion -czf "$archive.part" "$app" "$app/$app" "$app/$app.desktop" "$app/$app.png" "$app/COPYRIGHT.txt" \
    "$app/README.txt" 2>/dev/null \
    || tar --format ustar --owner 0 --group 0 --numeric-owner --no-recursion -czf "$archive.part" "$app" "$app/$app" \
      "$app/$app.desktop" "$app/$app.png" "$app/COPYRIGHT.txt" "$app/README.txt")
  rm -rf "$stage"
  mv "$archive.part" "$archive"
  echo "$archive"
}

verify() {
  local archive=$1 app=$2 arch=$3 want
  want=$(elf_arch "$arch")
  local listed
  listed=$(tar -tzf "$archive" | sed 's|^\./||' | sort)
  # The <App>/ folder entry and every file must be there, and nothing else.
  [ "$listed" = "$(files "$app" | sort)" ] \
    || { echo "$archive: unexpected layout:" >&2; echo "$listed" >&2; return 1; }
  local tmp
  tmp=$(mktemp -d "$work/linux-verify.XXXXXXXX")
  tar -xzf "$archive" -C "$tmp"
  local bin=$tmp/$app/$app ok=1
  [ -x "$bin" ] || { echo "$archive: $app is not executable" >&2; ok=0; }
  file -b "$bin" | grep -Eq "^$want" || { echo "$archive: $(file -b "$bin") is not $want" >&2; ok=0; }
  # Embedded pck: the file ends with the GDPC magic and lists the game's own files.
  [ "$(tail -c 4 "$bin")" = GDPC ] || { echo "$archive: no embedded pck" >&2; ok=0; }
  for f in main.tscn ui/app.gdc data/words.txt project.binary; do
    LC_ALL=C grep -aqF "$f" "$bin" || { echo "$archive: the pck lacks $f" >&2; ok=0; }
  done
  file -b "$tmp/$app/$app.png" | grep -q '^PNG image data' || { echo "$archive: $app.png is not a PNG" >&2; ok=0; }
  grep -qx "Exec=$app" "$tmp/$app/$app.desktop" || { echo "$archive: bad $app.desktop" >&2; ok=0; }
  rm -rf "$tmp"
  [ "$ok" = 1 ]
}

cmd=${1:-}
shift || true
case "$cmd" in
  package) [ $# -eq 7 ] || { echo "usage: $0 package <App> <version> <arch> <binary> <png> <COPYRIGHT.txt> <out dir>" >&2; exit 2; }; package "$@" ;;
  verify) [ $# -eq 3 ] || { echo "usage: $0 verify <archive> <App> <arch>" >&2; exit 2; }; verify "$@" ;;
  *) echo "usage: $0 package|verify ..." >&2; exit 2 ;;
esac

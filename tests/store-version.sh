#!/bin/bash
# No signing, network, or working-tree changes.
set -euo pipefail
cd "$(dirname "$0")/.."
before=$(cksum project.godot export_presets.cfg)
planned=$(tools/appstore.sh --version 81.0.3 --plan)
grep -q 'app-store/ios/81.0.3$' <<<"$planned"
grep -Fxq 'Bundle ID: com.seancheren.gamemind' <<<"$planned"
for bad in "" 0.9.0 1.2 1.02.0 v1.0.0 1.0.0-beta '1.0.0/other'; do
  if tools/appstore.sh --version "$bad" --plan >/dev/null 2>&1; then exit 1; fi
done
if tools/appstore.sh --plan --upload --version 81.0.3 >/dev/null 2>&1; then exit 1; fi
test "$(cksum project.godot export_presets.cfg)" = "$before"
echo "Store version plans leave the website version unchanged"

# Stop at the first export, after reading the staged project. Never use Xcode or credentials.
scratch=$(mktemp -d "${TMPDIR:-/tmp}/store-test.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
cat > "$scratch/godot" <<'STUB'
#!/bin/bash
grep '^config/version=' project.godot > "$STORE_TEST_CAPTURE"
grep '^application/bundle_identifier=' export_presets.cfg > "$STORE_TEST_CAPTURE.ids"
exit 79
STUB
chmod +x "$scratch/godot"
for expected in 81.0.3 ""; do
  result=0
  STORE_TEST_CAPTURE="$scratch/captured" APPLE_TEAM_ID=TEAMID0000 GODOT="$scratch/godot" MIND_STORE_VERSION="$expected" tools/ios.sh "$scratch/out" --patch-only > "$scratch/ios.log" 2>&1 || result=$?
  [ "$result" = 79 ] || { cat "$scratch/ios.log"; exit 1; }
  ios_id=com.seancheren.sudokumind
  if [ -n "$expected" ]; then ios_id=com.seancheren.gamemind; fi
  printf 'application/bundle_identifier="%s"\n' com.seancheren.sudokumind "$ios_id" |cmp - "$scratch/captured.ids"
  if [ -z "$expected" ]; then
    grep '^config/version=' project.godot | cmp - "$scratch/captured"
  else
    grep -Fxq "config/version=\"$expected\"" "$scratch/captured"
  fi
  test "$(cksum project.godot export_presets.cfg)" = "$before"
done
echo "Verified staged iOS versions for both release destinations"

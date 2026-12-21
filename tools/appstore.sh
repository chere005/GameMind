#!/bin/bash
# App Store lane: export the iOS project (tools/ios.sh --patch-only), archive, export a
# Distribution-signed .ipa for App Store Connect, and with --upload send it to App Store Connect.
# Usage: tools/appstore.sh --version X.Y.Z [--edition <overlay dir>] [--plan | --check | --upload]
# The archive is signed for development (Godot sets a Release identity that conflicts with automatic
# signing); the export re-signs it. Signing is Xcode's automatic signing with the signed-in Xcode account (cloud-managed
# Distribution certificate); the team id is read like tools/ios.sh, never stored in the repo.
# Without an Xcode account, an App Store Connect API key (Admin) signs and uploads instead:
# ASC_KEY_ID and ASC_ISSUER_ID, key at ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8.
# CFBundleVersion is the UTC time (yymmdd.HHMM), so every upload has a higher build number;
# Set CFBundleShortVersionString only in the disposable iOS stage.
set -euo pipefail
here=$PWD
cd "$(dirname "$0")/.."

area=${MIND_BUILD_AREA:-$HOME/Library/Developer/ClaudeDev}
overlay= upload=0 store_version= mode=build
while [ $# -gt 0 ]; do
  case "$1" in
    --version) store_version=${2:-}; [ $# -gt 1 ] || exit 1; shift ;;
    --upload|--plan|--check)
      [ "$mode" = build ] || { echo "Choose only one of --plan, --check, --upload" >&2; exit 1; }
      mode=${1#--}
      if [ "$mode" = upload ]; then upload=1; fi ;;
    --edition) [ -d "${2:-}" ] || { echo "--edition needs an overlay folder" >&2; exit 1; }; overlay=$(cd "$here" && cd "$2" && pwd); shift ;;
    *) echo "unknown argument $1" >&2; exit 1 ;;
  esac
  shift
done
if [ -n "$overlay" ]; then
  python3 -I -c 'import json,sys; sys.exit(1 if json.load(open(sys.argv[1])).get("private", True) else 0)' "$overlay/edition.json" || {
    echo "A private edition cannot use the App Store lane" >&2
    exit 1
  }
fi
store_flag=
if [ -z "$overlay" ]; then store_flag=--app-store; fi
read -r edition _ bundle < <(python3 -I tools/stage.py --info $store_flag ${overlay:+--edition "$overlay"})
[ -n "$bundle" ] || { echo "no edition settings" >&2; exit 1; }
if ! [[ "$store_version" =~ ^[1-9][0-9]*\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Set the App Store marketing version explicitly with --version X.Y.Z" >&2
  exit 1
fi
tag=app-store/ios/$store_version
echo "$edition for iPhone and iPad, version $store_version"
echo "Bundle ID: $bundle"
echo "Release tag after publication: $tag"
if git show-ref --verify --quiet "refs/tags/$tag"; then
  echo "Already released: $tag" >&2
  exit 1
fi
[ "$mode" != plan ] || exit 0

# Apple requires the iOS 26 SDK for submissions as of April 28, 2026.
# Check before any credential lookup, provisioning, archive, or upload.
xcode=$(xcodebuild -version | awk '/^Xcode /{print $2}')
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
echo "Xcode $xcode, iOS SDK $sdk"
if ! [[ "$xcode" =~ ^[0-9]+ && "$sdk" =~ ^[0-9]+ ]] || [ "${xcode%%.*}" -lt 26 ] || [ "${sdk%%.*}" -lt 26 ]; then
  echo "App Store submission needs Xcode 26 or later and iOS SDK 26 or later" >&2
  exit 1
fi
mount | grep -F " on $area (apfs" >/dev/null || { echo "APFS build image is not mounted at $area" >&2; exit 1; }
[ "$mode" != check ] || exit 0
. tools/signing.sh
if [ -z "${APPLE_TEAM_ID:-}" ]; then select_developer_id; fi
team=$APPLE_TEAM_ID
[ -n "$team" ] || { echo "no Apple team id: set APPLE_TEAM_ID or install the Developer ID certificate" >&2; exit 1; }

auth=()
if [ -n "${ASC_KEY_ID:-}" ]; then
  key=$HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8
  [ -f "$key" ] && [ -n "${ASC_ISSUER_ID:-}" ] || { echo "ASC_KEY_ID needs ASC_ISSUER_ID and $key" >&2; exit 1; }
  auth=(-authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

dir=$area/$edition/appstore
build=$(date -u +%y%m%d.%H%M)
MIND_STORE_VERSION="$store_version" tools/ios.sh ${overlay:+--edition "$overlay"} "$dir" --patch-only
archive=$dir/$edition.xcarchive
rm -rf "$archive" "$dir/export"

echo "== archive $edition build $build"
xcodebuild -project "$dir/$edition.xcodeproj" -scheme "$edition" -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$dir/DerivedData" -archivePath "$archive" \
  CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$build" -allowProvisioningUpdates archive > "$dir/archive.log" 2>&1 \
  || { tail -20 "$dir/archive.log" >&2; exit 1; }
info=$archive/Products/Applications/$edition.app/Info.plist
[ "$(plutil -extract CFBundleVersion raw "$info")" = "$build" ]
[ "$(plutil -extract CFBundleShortVersionString raw "$info")" = "$store_version" ]
[ "$(plutil -extract CFBundleIdentifier raw "$info")" = "$bundle" ]
[ "$(plutil -extract ITSAppUsesNonExemptEncryption raw "$info")" = false ]

echo "== export$([ $upload = 1 ] && echo ' and upload')"
opts=$(mktemp)
trap 'rm -f "$opts"' EXIT
cat > "$opts" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$([ $upload = 1 ] && echo upload || echo export)</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$dir/export" -exportOptionsPlist "$opts" \
  -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} > "$dir/export.log" 2>&1 || { tail -20 "$dir/export.log" >&2; exit 1; }
if [ $upload = 1 ]; then
  echo "uploaded $edition $(plutil -extract CFBundleShortVersionString raw "$info") ($build)"
else
  ipa=$dir/export/$edition.ipa
  test -f "$ipa"
  codesign -dv --verbose=2 "$archive/Products/Applications/$edition.app" 2>&1 | grep "^TeamIdentifier=$team$" >/dev/null
  echo "exported $ipa ($build); run with --upload to send it to App Store Connect"
fi

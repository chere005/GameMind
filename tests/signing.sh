#!/bin/bash
# Disposable identities and commands. No Keychain, network or private keys.
set -euo pipefail
cd "$(dirname "$0")/.."
unset MIND_SIGN_IDENTITY MAC_SIGN_IDENTITY CODESIGN_IDENTITY APPLE_TEAM_ID NOTARY_PROFILE MIND_NOTARY_PROFILE
. tools/signing.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
security() { cat "$tmp/identities"; }
xcrun() { [ "$*" = "notarytool history --keychain-profile Shared Profile" ]; }
openssl() { cat "$updatekey"; }
reject() { if "$@" 2>/dev/null; then echo "unexpected success: $1" >&2; exit 1; fi; }
private=0
updatekey=$tmp/key
updatepub=$tmp/public
echo fixture > "$updatekey"
cp "$updatekey" "$updatepub"
a=$(printf '%040d' 1)
b=$(printf '%040d' 2)
team=$(printf '%010d' 3)
name="Developer ID Application: Fixture ($team)"
MIND_NOTARY_PROFILE="Shared Profile"
NOTARY_PROFILE=unused
echo "  1) $a \"Apple Development: Fixture ($team)\"" > "$tmp/identities"
reject check_release_signing
echo "  2) $a \"$name\"" >> "$tmp/identities"
check_release_signing
[ "$identity" = "$a" ] && [ "$APPLE_TEAM_ID" = "$team" ] || exit 1
echo "  3) $b \"$name\"" >> "$tmp/identities"
reject check_release_signing
CODESIGN_IDENTITY=$name
reject check_release_signing
MIND_SIGN_IDENTITY=$b
check_release_signing
[ "$identity" = "$b" ]
APPLE_TEAM_ID=$(printf '%010d' 4) reject check_release_signing
echo wrong > "$updatekey"
reject check_release_signing
cp "$updatepub" "$updatekey"
MIND_NOTARY_PROFILE=missing reject check_release_signing
private=1
rm "$updatekey"
check_release_signing

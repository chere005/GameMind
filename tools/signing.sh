# Shared by the release and phone lanes. Keep credentials outside the checkout.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ] && ! xcodebuild -version >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

select_developer_id() {
  local selector matches
  selector=${MIND_SIGN_IDENTITY:-${CODESIGN_IDENTITY:-${MAC_SIGN_IDENTITY:-}}}
  # Resolve a name once. Renewals can have identical names but different fingerprints.
  matches=$(security find-identity -v -p codesigning | python3 -I -c '
import re, sys
selector, team = sys.argv[1:]
matches = set()
for line in sys.stdin:
    m = re.fullmatch(r"""\s*\d+\) ([a-fA-F0-9]{40}) "(Developer ID Application: .+ \(([A-Z0-9]{10})\))"\s*""", line)
    if not m:
        continue
    fingerprint, name, owner = m.groups()
    if selector and selector != name and selector.upper() != fingerprint.upper():
        continue
    if not team or owner == team:
        matches.add((fingerprint.upper(), owner))
if len(matches) != 1:
    sys.exit("Expected one matching Developer ID Application identity, found %d. Check APPLE_TEAM_ID or pin MIND_SIGN_IDENTITY to a certificate fingerprint." % len(matches))
print(*matches.pop())
' "$selector" "${APPLE_TEAM_ID:-}") || return 1
  read -r identity APPLE_TEAM_ID <<< "$matches"
  export APPLE_TEAM_ID
}

check_release_signing() {
  local failed=0 public
  select_developer_id || failed=1
  profile=${MIND_NOTARY_PROFILE:-${NOTARY_PROFILE:-DisplayMind}}  # private editions are notarized too
  if [ "$private" = 0 ]; then
    if ! xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1; then
      echo "Cannot access notarization history. Check Xcode, network and MIND_NOTARY_PROFILE." >&2
      failed=1
    fi
    if [ ! -r "$updatekey" ] || ! public=$(openssl pkey -in "$updatekey" -pubout </dev/null 2>/dev/null) ||
       [ ! -s "$updatepub" ] || [ "$public" != "$(cat "$updatepub")" ]; then
      echo "Missing or mismatched updater key. Restore the original MIND_UPDATE_KEY matching the shipped public key." >&2
      failed=1
    fi
  fi
  return "$failed"
}

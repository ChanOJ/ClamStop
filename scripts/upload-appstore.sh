#!/bin/bash
# Validates a signed Mac App Store package and uploads it to App Store Connect, where it only
# becomes a build to choose (TestFlight, submission): nothing is published.
# Needs Xcode (`altool`), which the CI runners have; without Xcode, use Apple's Transporter app.
# Usage: scripts/upload-appstore.sh <path to .pkg>
#
# Environment (App Store Connect team API key):
#   APPSTORE_API_KEY_P8_BASE64  content of AuthKey_<id>.p8, base64 encoded
#   APPSTORE_API_KEY_ID         key ID
#   APPSTORE_API_ISSUER_ID      issuer ID
# With none of the three set, the script does nothing and succeeds.

set -euo pipefail
source "$(dirname "$0")/lib.sh"

key=${APPSTORE_API_KEY_P8_BASE64:-}
key_id=${APPSTORE_API_KEY_ID:-}
issuer=${APPSTORE_API_ISSUER_ID:-}
if [ -z "$key$key_id$issuer" ]; then
    log "Upload skipped: no App Store Connect API key"
    exit 0
fi
[ -n "$key" ] && [ -n "$key_id" ] && [ -n "$issuer" ] ||
    die "set all of APPSTORE_API_KEY_P8_BASE64, APPSTORE_API_KEY_ID and APPSTORE_API_ISSUER_ID, or none"
[[ $key_id =~ ^[0-9A-Z]+$ ]] || die "invalid APPSTORE_API_KEY_ID"
pkg=${1:-}
[ -n "$pkg" ] && [ -f "$pkg" ] || die "usage: upload-appstore.sh <path to .pkg>"
pkgutil --check-signature "$pkg" >/dev/null || die "$pkg is not signed: it cannot be uploaded"
xcrun -f altool >/dev/null 2>&1 || die "altool not found (it comes with Xcode): use the Transporter app"

keys=$(mktemp -d)
trap 'rm -rf "${keys:?}"' EXIT
(umask 077 && printf '%s' "$key" | base64 --decode >"$keys/AuthKey_$key_id.p8")
export API_PRIVATE_KEYS_DIR=$keys
auth=(--apiKey "$key_id" --apiIssuer "$issuer")

log "Validating $(basename "$pkg")"
retry_transient 4 "$NETWORK_ERRORS" xcrun altool --validate-app -f "$pkg" -t macos "${auth[@]}" ||
    die "validation failed"
log "Uploading $(basename "$pkg") to App Store Connect"
retry_transient 3 "$NETWORK_ERRORS" xcrun altool --upload-app -f "$pkg" -t macos "${auth[@]}" ||
    die "upload failed"
log "Uploaded: the build appears in App Store Connect after Apple has processed it"

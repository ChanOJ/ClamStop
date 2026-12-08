#!/bin/bash
# Checks that an assembled Mac App Store bundle holds nothing App Review refuses.
# Usage: scripts/verify-appstore.sh ["path/to/ClamStop Lite.app"]

set -euo pipefail
source "$(dirname "$0")/lib.sh"

APP=${1:-$DIST/appstore/$STORE_NAME.app}
CONTENTS="$APP/Contents"
[ -d "$APP" ] || die "$APP not found (run scripts/build-appstore.sh first)"
info="$CONTENTS/Info.plist"
binary="$CONTENTS/MacOS/$APP_NAME"

# value <plist> <key>
value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }
expect() {
    local actual
    actual=$(value "$info" "$1") || die "$info: missing key $1"
    [ "$actual" = "$2" ] || die "$info: $1 is '$actual', expected '$2'"
}

log "Property lists"
plutil -lint "$info"
expect CFBundleExecutable "$APP_NAME"
expect CFBundleName "$STORE_NAME"
expect CFBundleDisplayName "$STORE_NAME"
expect LSUIElement true
expect LSMinimumSystemVersion "$MIN_MACOS"
expect LSApplicationCategoryType public.app-category.utilities
expect ITSAppUsesNonExemptEncryption false
[ "$(value "$info" CFBundleIdentifier)" != "$(identifier appBundleID)" ] ||
    die "the Store edition has its own bundle identifier"
if grep -q '<key>SU' "$info"; then die "$info: Sparkle keys"; fi
[ -f "$CONTENTS/Resources/AppIcon.icns" ] || die "missing AppIcon.icns"
plutil -lint -s "$CONTENTS/Resources/PrivacyInfo.xcprivacy" || die "missing or invalid PrivacyInfo.xcprivacy"

python3 "$ROOT/scripts/store-strings.py" --check "$CONTENTS/Resources"

log "Contents: one executable, no daemon, no framework"
[ "$(ls "$CONTENTS/MacOS")" = "$APP_NAME" ] || die "unexpected files in Contents/MacOS: $(ls "$CONTENTS/MacOS")"
for part in Library Frameworks XPCServices Helpers PlugIns; do
    [ ! -e "$CONTENTS/$part" ] || die "unexpected Contents/$part"
done
# App Store Connect refuses files that only root can read once installed (error 90255).
unreadable=$(find "$APP" ! -perm -o+r)
[ -z "$unreadable" ] || die "not readable by everyone: $unreadable"
for arch in "${ARCHS[@]}"; do
    lipo "$binary" -verify_arch "$arch" || die "missing $arch slice"
    minos=$(vtool -arch "$arch" -show-build "$binary" | awk '$1 == "minos" { print $2 }')
    [ "$minos" = "$MIN_MACOS" ] || die "$arch: deployment target '$minos', expected $MIN_MACOS"
done

log "No private API, updater, command or donation link in the executable"
linked=$(otool -L "$binary")
if grep -E 'Sparkle|PrivateFrameworks' <<<"$linked"; then die "forbidden library linked"; fi
text=$(strings -a "$binary")
for forbidden in PrivateFrameworks MediaRemote DisplayServices SACLockScreenImmediate \
    SPUStandardUpdaterController buy.stripe.com /usr/bin/pmset /usr/bin/log \
    github.com/ChanOJ AXEnhancedUserInterface LaunchDaemons responsibility_get_pid_responsible_for_pid; do
    # Not `grep -q` in a pipe: it would stop reading and fail the pipe.
    if grep -F -- "$forbidden" <<<"$text" >/dev/null; then die "the executable mentions $forbidden"; fi
done

log "Signature and entitlements"
codesign --verify --deep --strict --verbose=2 "$APP"
entitlements=$(codesign --display --entitlements - --xml "$APP" 2>/dev/null | plutil -convert xml1 -o - -)
keys=$(sed -n 's/.*<key>\(.*\)<\/key>.*/\1/p' <<<"$entitlements")
grep -qx 'com.apple.security.app-sandbox' <<<"$keys" || die "not sandboxed"
extra=$(grep -vxE 'com\.apple\.(security\.app-sandbox|application-identifier|developer\.team-identifier)' <<<"$keys" || true)
[ -z "$extra" ] || die "unexpected entitlements: $extra"

log "$APP is valid"

#!/bin/bash
# Packs dist/SleepSteward.app and an Applications link into dist/SleepSteward-<version>.dmg, which opens
# as a designed install window (background drawn by scripts/make-dmg-background.swift, layout in
# scripts/dmg-settings.py). Prints the DMG path on standard output.
#
# Needs python3 >= 3.10: dmgbuild (exact versions and hashes in scripts/dmg-requirements.txt) is
# installed in a virtual environment under tmp/.
#
# Optional environment:
#   VERSION        used in the file name (default: the version of the app)
#   SIGN_IDENTITY  signs the DMG with this Developer ID certificate

set -euo pipefail
source "$(dirname "$0")/lib.sh"

APP="$DIST/$APP_NAME.app"
[ -d "$APP" ] || die "$APP not found (run scripts/build-app.sh first)"
if [ -z "${VERSION:-}" ]; then
    VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
        "$APP/Contents/Info.plist")
fi
VERSION=${VERSION#v}
DMG="$DIST/$APP_NAME-$VERSION.dmg"
REQUIREMENTS="$ROOT/scripts/dmg-requirements.txt"
BACKGROUND="$ROOT/Resources/DMG/background.png"
[ -f "$BACKGROUND" ] && [ -f "${BACKGROUND%.png}@2x.png" ] ||
    die "DMG background missing (run swift scripts/make-dmg-background.swift)"

# dmgbuild in its own virtual environment, rebuilt when the pinned requirements change.
VENV="$ROOT/tmp/dmgbuild-venv"
stamp=$(shasum -a 256 "$REQUIREMENTS" | cut -d' ' -f1)
if [ "$(cat "$VENV/requirements.sha256" 2>/dev/null)" != "$stamp" ]; then
    python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' ||
        die "dmgbuild needs python3 3.10 or later ($(python3 --version 2>&1))"
    log "Installing dmgbuild in $VENV"
    rm -rf "$VENV"
    python3 -m venv "$VENV"
    retry_transient 3 "$NETWORK_ERRORS" \
        "$VENV/bin/python" -m pip install --quiet --disable-pip-version-check \
        --require-hashes --only-binary=:all: -r "$REQUIREMENTS" >&2
    echo "$stamp" >"$VENV/requirements.sha256"
fi

log "Creating $DMG"
rm -f "$DMG"
# The volume, and so the title of its Finder window, is "SleepSteward <version>".
# "Resource busy" happens now and then on CI runners (hdiutil).
retry_transient 5 'resource busy|resource temporarily unavailable' \
    "$VENV/bin/dmgbuild" -s "$ROOT/scripts/dmg-settings.py" \
    -D app="$APP" -D background="$BACKGROUND" "$APP_NAME $VERSION" "$DMG" >&2

if has_signing_identity; then
    log "Signing the DMG"
    sign "$DMG" >&2
fi
hdiutil verify -quiet "$DMG"

echo "$DMG"

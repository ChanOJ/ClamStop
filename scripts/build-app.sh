#!/bin/bash
# Builds the universal (arm64 + x86_64) SleepSteward.app into dist/ and signs it.
# Works with the Command Line Tools alone; where a universal build asks for Xcode, NATIVE_ARCH=1
# builds this Mac's architecture only (unsigned trials).
#
# Optional environment:
#   VERSION        marketing version, e.g. 1.2.3 or 1.2.3-rc.1 (default: latest v* tag, else 0.0.0)
#   BUILD_NUMBER   CFBundleVersion (default: number of commits)
#   SIGN_IDENTITY  "Developer ID Application" certificate name or SHA-1 (default: ad-hoc)
#   SPARKLE_FEED_URL        appcast URL (default: the one in Resources/Info.plist)
#   SPARKLE_PUBLIC_ED_KEY   EdDSA public key for updates (default: Resources/sparkle-public-ed-key.txt;
#                           without a key the app builds with updates turned off)
#
# With CLAMSTOP_EDITION=appstore (use scripts/build-appstore.sh, which also signs and packages),
# assembles the Mac App Store edition unsigned into dist/appstore/ as "ClamStop Lite.app":
# no daemon, no Sparkle.

set -euo pipefail
source "$(dirname "$0")/lib.sh"
cd "$ROOT"

if [ -z "${VERSION:-}" ]; then
    VERSION=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || echo 0.0.0)
fi
VERSION=${VERSION#v}
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] ||
    die "invalid VERSION '$VERSION' (expected x.y.z or x.y.z-suffix)"
BUILD_NUMBER=${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}
[[ $BUILD_NUMBER =~ ^[0-9]+$ ]] || die "invalid BUILD_NUMBER '$BUILD_NUMBER'"

APP_ID=$(identifier appBundleID)
DAEMON_ID=$(identifier daemonLabel)
DAEMON_PLIST=$(identifier daemonPlistName)

build_flags=(-c release)
for arch in "${ARCHS[@]}"; do build_flags+=(--arch "$arch"); done
appstore=
bundle_name=$APP_NAME
if [ "${CLAMSTOP_EDITION:-}" = appstore ]; then
    appstore=1
    DIST="$DIST/appstore"
    bundle_name=$STORE_NAME
    scratch=.build/appstore
    build_flags+=(--scratch-path "$scratch")
    # The keys of the strings, for scripts/store-strings.py.
    mkdir -p "$scratch/stringsdata"
    build_flags+=(-Xswiftc -emit-localized-strings
        -Xswiftc -emit-localized-strings-path -Xswiftc "$ROOT/$scratch/stringsdata")
    # Screenshot build only (build-appstore.sh never signs it for distribution): lets snapshots
    # draw switches and window buttons in color.
    if [ "${APPSTORE_SANDBOX:-1}" = 0 ]; then
        build_flags+=(-Xswiftc -DSCREENSHOTS)
    fi
    # Without Sparkle, SwiftPM rewrites Package.resolved: put it back.
    resolved=$(mktemp)
    cp Package.resolved "$resolved"
fi
# One EXIT trap for every cleanup (a second `trap ... EXIT` would replace the first).
cleanups=()
on_exit() { for c in ${cleanups[@]+"${cleanups[@]}"}; do eval "$c"; done; }
trap on_exit EXIT
if [ -n "$appstore" ]; then
    cleanups+=('cp "$resolved" "$ROOT/Package.resolved"')
fi
log "Building $bundle_name $VERSION ($BUILD_NUMBER), ${ARCHS[*]}${appstore:+, Mac App Store edition}"
swift build "${build_flags[@]}"
BIN=$(swift build "${build_flags[@]}" --show-bin-path)

APP="$DIST/$bundle_name.app"
CONTENTS="$APP/Contents"
log "Assembling $APP"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
executables=("$APP_NAME:$BIN_APP")
if [ -z "$appstore" ]; then
    mkdir -p "$CONTENTS/Library/LaunchDaemons" "$CONTENTS/Frameworks"
    executables+=("$DAEMON_NAME:$BIN_DAEMON")
fi

SDK_VERSION=$(xcrun --sdk macosx --show-sdk-version)
for pair in "${executables[@]}"; do
    name="${pair%%:*}"
    src="${pair##*:}"
    binary="$CONTENTS/MacOS/$name"
    cp "$BIN/$src" "$binary"
    # Some Command Line Tools releases record the deployment target as the SDK version, which
    # makes macOS run the app in compatibility mode (old look). Restore the real SDK version.
    recorded=$(vtool -show-build "$binary" | awk '$1 == "sdk" { print $2 }' | sort -u)
    if [ "$recorded" = "$MIN_MACOS" ] && [ "$SDK_VERSION" != "$MIN_MACOS" ]; then
        log "Setting the SDK version of $name to $SDK_VERSION"
        vtool -set-build-version macos "$MIN_MACOS" "$SDK_VERSION" -replace \
            -output "$binary.tmp" "$binary"
        mv "$binary.tmp" "$binary"
        chmod 755 "$binary"
    fi
done

if [ -z "$appstore" ]; then
    # Sparkle (updates): the framework with its helpers (Autoupdate, Updater.app, XPC services).
    # SwiftPM links it as @rpath/Sparkle.framework but only adds @loader_path: add Frameworks/.
    ditto "$BIN/Sparkle.framework" "$CONTENTS/Frameworks/Sparkle.framework"
    install_name_tool -add_rpath @executable_path/../Frameworks "$CONTENTS/MacOS/$APP_NAME"
    cp "$ROOT/Resources/$DAEMON_PLIST" "$CONTENTS/Library/LaunchDaemons/$DAEMON_PLIST"
fi

cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
cp "$ROOT/Resources/PrivacyInfo.xcprivacy" "$CONTENTS/Resources/PrivacyInfo.xcprivacy"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$CONTENTS/Resources/THIRD_PARTY_NOTICES.md"
printf 'APPL????' >"$CONTENTS/PkgInfo"

# Localizations of the main bundle (app strings, then packaging ones such as
# InfoPlist.strings), then any SwiftPM resource bundle, which Bundle.module looks up in
# Contents/Resources.
shopt -s nullglob
for lproj in "$ROOT/Sources/SleepSteward/Localization"/*.lproj "$ROOT"/Resources/*.lproj; do
    ditto "$lproj" "$CONTENTS/Resources/$(basename "$lproj")"
done
for bundle in "$BIN"/*.bundle; do
    log "Adding resource bundle $(basename "$bundle")"
    cp -R "$bundle" "$CONTENTS/Resources/"
done
shopt -u nullglob
if [ -n "$appstore" ]; then
    python3 "$ROOT/scripts/store-strings.py" "$CONTENTS/Resources" "$ROOT/$scratch"
fi

plist="$CONTENTS/Info.plist"
if [ -n "$appstore" ]; then
    plutil -replace CFBundleName -string "$bundle_name" "$plist"
    plutil -replace CFBundleDisplayName -string "$bundle_name" "$plist"
    # The Store edition keeps its name as it is until Apple approves it.
    plutil -remove LSHasLocalizedDisplayName "$plist"
fi
# CFBundleShortVersionString only accepts numbers: drop any pre-release suffix.
plutil -replace CFBundleShortVersionString -string "${VERSION%%-*}" "$plist"
plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$plist"
# Optional override (local update tests).
set_string() { plutil -replace "$1" -string "$2" "$plist"; }
[ -z "${SPARKLE_FEED_URL:-}" ] || set_string SUFeedURL "$SPARKLE_FEED_URL"
key_file="$ROOT/Resources/sparkle-public-ed-key.txt"
if [ -z "${SPARKLE_PUBLIC_ED_KEY:-}" ] && [ -f "$key_file" ]; then
    SPARKLE_PUBLIC_ED_KEY=$(tr -d '[:space:]' <"$key_file")
fi
if [ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]; then
    set_string SUPublicEDKey "$SPARKLE_PUBLIC_ED_KEY"
else
    log "No Sparkle public key (Resources/sparkle-public-ed-key.txt): updates turned off"
fi
# Without this list, macOS keeps the resource bundles in the development language.
languages=$(find "$CONTENTS/Resources" -type d -name '*.lproj' ! -name 'Base.lproj' \
    -exec basename {} .lproj \; | sort -u)
if [ -n "$languages" ]; then
    json=$(printf '%s\n' "$languages" | sed 's/.*/"&"/' | paste -sd, -)
    plutil -replace CFBundleLocalizations -json "[$json]" "$plist"
fi

# Extended attributes (quarantine, Finder info) break code signatures.
xattr -cr "$APP"

# A build in dist/ registered with Launch Services hides the installed copy from the Apps
# launcher, which shows one app per bundle identifier (MacBook, macOS 27.2, 2026-12-09). Taken
# out of the register when the script ends, whatever registered it meanwhile (signing, a run).
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
unregister() { [ -x "$lsregister" ] && "$lsregister" -u "$APP" 2>/dev/null || true; }
cleanups+=(unregister)

if [ -n "$appstore" ]; then
    # No updater; scripts/build-appstore.sh signs.
    for key in SUFeedURL SUEnableAutomaticChecks SUScheduledCheckInterval SURequireSignedFeed SUVerifyUpdateBeforeExtraction SUPublicEDKey; do
        plutil -remove "$key" "$plist" 2>/dev/null || true
    done
    log "Assembled $APP (not signed)"
    exit 0
fi

if has_signing_identity; then
    log "Signing with Developer ID"
    options=(--options runtime)
else
    log "Signing ad-hoc (SIGN_IDENTITY not set)"
    options=()
fi
# Inside out: Sparkle's helpers, then the framework, the daemon, and the bundle last (which
# signs the app executable). Order and options from Sparkle's "Sandboxing and code signing" docs.
sparkle="$CONTENTS/Frameworks/Sparkle.framework/Versions/B"
sign "$sparkle/XPCServices/Installer.xpc" ${options[@]+"${options[@]}"}
sign "$sparkle/XPCServices/Downloader.xpc" --preserve-metadata=entitlements ${options[@]+"${options[@]}"}
sign "$sparkle/Autoupdate" ${options[@]+"${options[@]}"}
sign "$sparkle/Updater.app" ${options[@]+"${options[@]}"}
sign "$CONTENTS/Frameworks/Sparkle.framework" ${options[@]+"${options[@]}"}
sign "$CONTENTS/MacOS/$DAEMON_NAME" --identifier "$DAEMON_ID" ${options[@]+"${options[@]}"}
sign "$APP" --identifier "$APP_ID" ${options[@]+"${options[@]}"}

log "Built $APP"

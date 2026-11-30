#!/bin/bash
# Builds the sandboxed Mac App Store edition into dist/appstore/"ClamStop Lite.app" (universal), signs
# it and packages it as a .pkg. Never uploads anything (see scripts/upload-appstore.sh).
# Works with the Command Line Tools alone; docs/app-store-edition.md says what needs more.
#
# Optional environment:
#   VERSION, BUILD_NUMBER   as in scripts/build-app.sh (each upload needs a new BUILD_NUMBER)
#   APPSTORE_IDENTITY       "Apple Distribution" certificate name or SHA-1 (default: ad-hoc,
#                           which runs on this Mac but cannot be uploaded)
#   APPSTORE_INSTALLER_IDENTITY  "3rd Party Mac Developer Installer" certificate (Apple calls it
#                           "Mac Installer Distribution"), to sign the .pkg
#   APPSTORE_PROFILE        Mac App Store provisioning profile (.provisionprofile);
#                           required with APPSTORE_IDENTITY
#   APPSTORE_BUNDLE_ID      default: io.github.chanoj.clamstop.appstore
#   APPSTORE_SANDBOX=0      ad-hoc screenshot build: no sandbox (images written to any folder) and
#                           -DSCREENSHOTS (private window drawing calls): never to be submitted

set -euo pipefail
source "$(dirname "$0")/lib.sh"
cd "$ROOT"

APPSTORE_BUNDLE_ID=${APPSTORE_BUNDLE_ID:-io.github.chanoj.clamstop.appstore}
identity=${APPSTORE_IDENTITY:-}
installer=${APPSTORE_INSTALLER_IDENTITY:-}
profile=${APPSTORE_PROFILE:-}
sandbox=${APPSTORE_SANDBOX:-1}
if [ -n "$identity" ]; then
    [ -f "$profile" ] || die "APPSTORE_PROFILE must name the provisioning profile"
    [ "$sandbox" = 1 ] || die "a distribution build is always sandboxed"
elif [ -n "$installer$profile" ]; then
    die "APPSTORE_INSTALLER_IDENTITY and APPSTORE_PROFILE need APPSTORE_IDENTITY"
fi

CLAMSTOP_EDITION=appstore "$ROOT/scripts/build-app.sh"

OUT="$DIST/appstore"
APP="$OUT/$STORE_NAME.app"
plist="$APP/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$APPSTORE_BUNDLE_ID" "$plist"
# Export compliance: no encryption of its own.
plutil -replace ITSAppUsesNonExemptEncryption -bool false "$plist"

# What Xcode records about the tools; App Store Connect checks it. Only with Xcode (CI).
if xcodebuild -version >/dev/null 2>&1; then
    xcode=$(xcodebuild -version | awk '/^Xcode/ { print $2 }')
    IFS=. read -r major minor patch <<<"$xcode"
    xcode_build=$(xcodebuild -version | awk '/^Build version/ { print $3 }')
    sdk=$(xcrun --sdk macosx --show-sdk-version)
    sdk_build=$(xcrun --sdk macosx --show-sdk-build-version)
    for pair in "DTXcode=$(printf '%02d%d%d' "$major" "${minor:-0}" "${patch:-0}")" \
        "DTXcodeBuild=$xcode_build" "DTPlatformName=macosx" "DTPlatformVersion=$sdk" \
        "DTPlatformBuild=$sdk_build" "DTSDKName=macosx$sdk" "DTSDKBuild=$sdk_build" \
        "DTCompiler=com.apple.compilers.llvm.clang.1_0" "BuildMachineOSBuild=$(sw_vers -buildVersion)"; do
        plutil -replace "${pair%%=*}" -string "${pair#*=}" "$plist"
    done
else
    log "No Xcode: Info.plist lacks the DT* keys; upload a build made by the App Store workflow"
fi

work=$(mktemp -d)
entitlements="$work/entitlements.plist"
cp "$ROOT/Resources/AppStore/ClamStop.entitlements" "$entitlements"

if [ -n "$identity" ]; then
    security cms -D -i "$profile" >"$work/profile.plist" || die "cannot read $profile"
    read_profile() {
        /usr/libexec/PlistBuddy -c "Print :Entitlements:$1" "$work/profile.plist" 2>/dev/null ||
            die "$profile: no $1 (is it a Mac App Store profile?)"
    }
    application=$(read_profile com.apple.application-identifier)
    team=$(read_profile com.apple.developer.team-identifier)
    [ "$application" = "$team.$APPSTORE_BUNDLE_ID" ] ||
        die "$profile is for $application, not $team.$APPSTORE_BUNDLE_ID"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $application" \
        -c "Add :com.apple.developer.team-identifier string $team" "$entitlements"
    # The profile may be private on disk (umask 077 in CI): App Store Connect refuses files that
    # only root can read (error 90255).
    install -m 0644 "$profile" "$APP/Contents/embedded.provisionprofile"
fi
# Also drops the quarantine of a downloaded profile, which App Store Connect refuses.
xattr -cr "$APP"

if [ -n "$identity" ]; then
    log "Signing for the Mac App Store"
    retry_transient 5 "timestamp|$NETWORK_ERRORS" codesign --force --sign "$identity" --timestamp \
        --entitlements "$entitlements" "$APP"
elif [ "$sandbox" = 1 ]; then
    log "Signing ad-hoc, sandboxed (APPSTORE_IDENTITY not set)"
    codesign --force --sign - --entitlements "$entitlements" "$APP"
else
    log "Signing ad-hoc WITHOUT the sandbox (screenshots only)"
    codesign --force --sign - "$APP"
fi

version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
if [ -n "$installer" ]; then
    pkg="$OUT/${STORE_NAME// /}-appstore-$version-$build.pkg"
    retry_transient 5 "timestamp|$NETWORK_ERRORS" \
        productbuild --component "$APP" /Applications --sign "$installer" --timestamp "$pkg"
    pkgutil --check-signature "$pkg"
else
    pkg="$OUT/${STORE_NAME// /}-appstore-$version-$build-unsigned.pkg"
    productbuild --component "$APP" /Applications "$pkg"
fi

if [ "$sandbox" = 1 ]; then
    "$ROOT/scripts/verify-appstore.sh" "$APP"
fi
log "Built $APP and $pkg"

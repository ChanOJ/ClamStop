#!/bin/bash
# CI only: imports the Mac App Store certificates and provisioning profile into a temporary
# keychain and exports APPSTORE_IDENTITY, APPSTORE_INSTALLER_IDENTITY, APPSTORE_PROFILE and
# APPSTORE_KEYCHAIN to the following GitHub Actions steps (scripts/build-appstore.sh).
#
# Environment (docs/app-store-edition.md):
#   APPSTORE_CERTIFICATES_P12_BASE64  one .p12 with both identities ("Apple Distribution" and
#                                     "Mac Installer Distribution"), base64 encoded
#   APPSTORE_CERTIFICATES_PASSWORD    password of that .p12
#   APPSTORE_PROFILE_BASE64           Mac App Store provisioning profile, base64 encoded
# With none of the three set, the script does nothing and succeeds (ad-hoc build).

set -euo pipefail
source "$(dirname "$0")/lib.sh"

certificates=${APPSTORE_CERTIFICATES_P12_BASE64:-}
password=${APPSTORE_CERTIFICATES_PASSWORD:-}
profile=${APPSTORE_PROFILE_BASE64:-}
if [ -z "$certificates$password$profile" ]; then
    log "No App Store certificates: the build will be signed ad-hoc"
    exit 0
fi
[ -n "$certificates" ] && [ -n "$password" ] && [ -n "$profile" ] ||
    die "set all of APPSTORE_CERTIFICATES_P12_BASE64, APPSTORE_CERTIFICATES_PASSWORD and APPSTORE_PROFILE_BASE64, or none"
# This changes the keychain search list: never run it on a personal Mac.
[ -n "${GITHUB_ENV:-}" ] && [ -n "${RUNNER_TEMP:-}" ] || die "meant for GitHub Actions only"

keychain="$RUNNER_TEMP/sleepsteward-appstore.keychain-db"
keychain_password=$(openssl rand -hex 24)
p12="$RUNNER_TEMP/sleepsteward-appstore.p12"
profile_file="$RUNNER_TEMP/sleepsteward.provisionprofile"
trap 'rm -f "$RUNNER_TEMP/sleepsteward-appstore.p12"' EXIT
(umask 077 && printf '%s' "$certificates" | base64 --decode >"$p12")
(umask 077 && printf '%s' "$profile" | base64 --decode >"$profile_file")

echo "APPSTORE_KEYCHAIN=$keychain" >>"$GITHUB_ENV"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
# import_item <file> <security import options...>: an item already in a keychain is not an error.
import_item() {
    local output
    output=$(security import "$@" -k "$keychain" 2>&1) && return 0
    case $output in
        *"already exists"*) log "$(basename "$1"): already in a keychain" ;;
        *) echo "$output" >&2; return 1 ;;
    esac
}
import_item "$p12" -P "$password" -f pkcs12 -T /usr/bin/codesign -T /usr/bin/productbuild
# Both certificates come from one signing request, so they share one private key: the import
# may keep the key and one certificate only. Import each certificate again (LibreSSL reads the
# legacy .p12 encryption of Keychain Access); each one pairs with the key.
certificates_dir="$RUNNER_TEMP/sleepsteward-appstore-certificates"
mkdir -p "$certificates_dir"
APPSTORE_CERTIFICATES_PASSWORD=$password /usr/bin/openssl pkcs12 -in "$p12" -nokeys \
    -passin env:APPSTORE_CERTIFICATES_PASSWORD |
    awk -v dir="$certificates_dir" '/BEGIN CERTIFICATE/ { n++ } n { print > (dir "/" n ".pem") }'
for certificate in "$certificates_dir"/*.pem; do
    import_item "$certificate" -f openssl -t cert
done
# Apple's intermediate for both certificates (Worldwide Developer Relations G3, from
# https://www.apple.com/certificateauthority/); runners may already have it.
intermediate="$ROOT/Resources/AppStore/AppleWWDRCAG3.cer"
[ "$(shasum -a 256 "$intermediate" | cut -d' ' -f1)" = \
    dcf21878c77f4198e4b4614f03d696d89c66c66008d4244e1b99161aac91601f ] ||
    die "unexpected $intermediate"
import_item "$intermediate" -f x509 -t cert
security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
    -k "$keychain_password" "$keychain" >/dev/null
# Prepend to the search list, keeping the existing keychains.
existing=()
while IFS= read -r line; do
    line=${line#*\"}
    existing+=("${line%\"*}")
done < <(security list-keychains -d user)
security list-keychains -d user -s "$keychain" ${existing[@]+"${existing[@]}"}

# identity <name pattern> [find-identity options...]: SHA-1 of the first matching identity.
find_identity() {
    local pattern=$1
    shift
    security find-identity -v "$@" "$keychain" | awk -v p="\"($pattern): " '$0 ~ p { print $2; exit }'
}
application=$(find_identity 'Apple Distribution|3rd Party Mac Developer Application' -p codesigning)
# Installer certificates are not code signing ones: no policy filter.
installer=$(find_identity '3rd Party Mac Developer Installer|Mac Installer Distribution')
if [ -z "$application" ] || [ -z "$installer" ]; then
    # Names and validity only: helps tell a missing identity from an untrusted one.
    log "Certificates in the keychain:"
    security find-certificate -a "$keychain" | sed -n 's/^ *"labl"<blob>=//p' >&2
    log "Identities:"
    security find-identity "$keychain" | sed -n 's/^ *[0-9]*) [0-9A-F]* //p' >&2
fi
[ -n "$application" ] || die "no valid 'Apple Distribution' identity in the .p12"
[ -n "$installer" ] || die "no valid 'Mac Installer Distribution' identity in the .p12"
{
    echo "APPSTORE_IDENTITY=$application"
    echo "APPSTORE_INSTALLER_IDENTITY=$installer"
    echo "APPSTORE_PROFILE=$profile_file"
} >>"$GITHUB_ENV"
log "App Store certificates and profile imported"

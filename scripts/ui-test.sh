#!/bin/bash
# Captures every screenshot of a UI test plan (docs/test-plans/), so that a review session only
# reads the plan and the images. Builds the edition first, then calls scripts/screenshots.sh.
#
#   scripts/ui-test.sh full <folder>   Sleep Steward (Developer ID edition), docs/test-plans/full.md
#   scripts/ui-test.sh lite <folder>   ClamStop Lite (Mac App Store edition), docs/test-plans/lite.md
#
# Writes <folder>/<lang>/<shot>-<appearance>.png: every shot in English in light and dark, every
# shot in light in de, es, fr, ja and zh-Hans (layout and truncation), and <folder>/run.txt
# (edition, commit, version). A relative <folder> is taken from the repository root (tmp/ is
# ignored by git).
#
# Options: --no-build (reuse the app already in dist/), --lang "en fr" (default: all six).
# Nothing shows on screen, no permission is needed. The Lite build is an ad-hoc screenshot build
# without the sandbox (APPSTORE_SANDBOX=0): never submit it.

set -euo pipefail
# Screenshots need this Mac's architecture only (a universal build asks for Xcode on some Macs).
export NATIVE_ARCH=1
source "$(dirname "$0")/lib.sh"
cd "$ROOT"

[ $# -ge 2 ] || die "usage: scripts/ui-test.sh full|lite <folder> [--no-build] [--lang \"en fr\"]"
EDITION=$1
OUT=$2
shift 2
BUILD=1
LANGUAGES="en de es fr ja zh-Hans"
while [ $# -gt 0 ]; do
    case $1 in
        --no-build) BUILD=0 ;;
        --lang)
            [ $# -ge 2 ] || die "--lang needs a value"
            LANGUAGES=$2
            shift
            ;;
        *) die "unknown option $1" ;;
    esac
    shift
done

# Shots of each plan (names of scripts/screenshots.sh). Lite has no background service: no
# service approval, no agents, and its first-run assistant is a single screen ("welcome").
case $EDITION in
    full)
        APP="$DIST/$APP_NAME.app"
        SHOTS="general general-adapter sessions rules rule-editor safety diagnostics app about
            lid-help agent-help codex-help hooks-confirm hibernate-confirm welcome-1 welcome-2 welcome-3 approval until journal awake menu
            menu-session general-desktop sessions-desktop diagnostics-desktop about-desktop welcome-1-desktop
            welcome-3-desktop journal-desktop menu-desktop menu-blockers"
        ;;
    lite)
        APP="$DIST/appstore/$STORE_NAME.app"
        SHOTS="general general-adapter sessions rules rule-editor safety diagnostics app about
            lid-help welcome until journal awake menu menu-session"
        ;;
    *) die "edition must be full or lite, not $EDITION" ;;
esac

if [ "$BUILD" = 1 ]; then
    # build-app.sh puts Package.resolved back after the Lite build (SwiftPM drops Sparkle from it).
    resolved=$(mktemp)
    cp Package.resolved "$resolved"
    trap 'cp "$resolved" "$ROOT/Package.resolved"; rm -f "$resolved"' EXIT
    if [ "$EDITION" = full ]; then
        "$ROOT/scripts/build-app.sh"
    else
        APPSTORE_SANDBOX=0 "$ROOT/scripts/build-appstore.sh"
    fi
fi
[ -x "$APP/Contents/MacOS/$APP_NAME" ] || die "$APP not built (run without --no-build)"

mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
{
    echo "edition: $EDITION"
    echo "app: $APP"
    echo "version: $(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
    echo "commit: $(git rev-parse --short HEAD)$(git diff --quiet HEAD -- Sources || echo ' (with local changes)')"
    echo "date: $(date '+%Y-%m-%d %H:%M')"
    echo "languages: $LANGUAGES"
} >"$OUT/run.txt"

for language in $LANGUAGES; do
    if [ "$language" = en ]; then appearances="light dark"; else appearances=light; fi
    # shellcheck disable=SC2086 # the shot names are separate words
    "$ROOT/scripts/screenshots.sh" --app "$APP" --all "$OUT" --lang "$language" \
        --appearance "$appearances" --shots "$(echo $SHOTS)"
done
log "Screenshots in $OUT; review them with docs/test-plans/$EDITION.md"

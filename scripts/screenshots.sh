#!/bin/bash
# Takes the screenshots of the app in every language, from a built app and its development flags
# (no Screen Recording permission needed). Nothing shows on screen and the focus does not move:
# the app renders its windows out of sight, in 2x.
#
#   scripts/screenshots.sh                  refresh the committed images (run at release time):
#                                           in the website's clone (ChanOJ/SleepSteward-site,
#                                           next to this repository's main checkout, or
#                                           SLEEPSTEWARD_SITE) site/img/settings-<lang>-<appearance>.png,
#                                           site/img/{stay-awake,safety}-<lang>-<appearance>.png
#                                           (the website's guides),
#                                           site/img/og-<lang>.png and, in English, the README's
#                                           docs/images/settings-<appearance>.png (framed as a
#                                           macOS window capture, scripts/window-frame.swift) and
#                                           docs/images/allow-background-service-<appearance>.png
#                                           then run the website's scripts/menu-animation.sh
#   scripts/screenshots.sh --all <folder>   every window, into <folder>/<lang>/ (review, store)
#
# Options: --lang "fr ja", --appearance "light", --shots "general about" (with --all),
#          --app path/to/SleepSteward.app (default: dist/SleepSteward.app, see scripts/build-app.sh).

set -euo pipefail
source "$(dirname "$0")/lib.sh"

LANGUAGES="en de es fr ja zh-Hans"
APPEARANCES="light dark"
APP="$DIST/$APP_NAME.app"
ALL=""
SHOTS="general general-adapter sessions rules rule-editor safety diagnostics app about lid-help
    agent-help codex-help hibernate-confirm hibernate-paused welcome welcome-1 welcome-2 welcome-3 approval until journal awake illustration
    general-desktop sessions-desktop diagnostics-desktop about-desktop welcome-1-desktop welcome-3-desktop
    journal-desktop"
while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "$1 needs a value"
    case $1 in
        --all) ALL=$2 ;;
        --lang) LANGUAGES=$2 ;;
        --appearance) APPEARANCES=$2 ;;
        --shots) SHOTS=$2 ;;
        --app) APP=$2 ;;
        *) die "unknown option $1" ;;
    esac
    shift 2
done
BINARY="$APP/Contents/MacOS/$APP_NAME"
[ -x "$BINARY" ] || die "$BINARY not found (run scripts/build-app.sh first)"
# The website's clone: next to the main checkout of this repository (also from a git worktree).
if [ -z "$ALL" ]; then
    SITE=${SLEEPSTEWARD_SITE:-$(cd "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)/../.." && pwd)/SleepSteward-site}
    [ -d "$SITE/site/img" ] || die "$SITE is not a clone of ChanOJ/SleepSteward-site (or set SLEEPSTEWARD_SITE)"
fi

WORK=$(mktemp -d)
PID=""
cleanup() {
    [ -z "$PID" ] || kill "$PID" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

locale_of() {
    case $1 in
        en) echo en_US ;;
        de) echo de_DE ;;
        es) echo es_ES ;;
        fr) echo fr_FR ;;
        ja) echo ja_JP ;;
        zh-Hans) echo zh_CN ;;
        *) die "unknown language $1" ;;
    esac
}

# run_app <language> <flags...>: starts the app in that language. The preferences it shares with
# the installed app are overridden for this run only (arguments are not saved).
run_app() {
    local language=$1 locale
    locale=$(locale_of "$language")
    shift
    "$BINARY" "$@" -AppleLanguages "($language)" -AppleLocale "$locale" \
        -showMenuBarIcon YES -menuBarIconStyle appIcon -showTimeLeftInMenuBar NO \
        -animateMenuBarBadge NO -lockOnLidClose NO -sleepReport NO \
        -SUEnableAutomaticChecks YES >"$WORK/log" 2>&1 &
    PID=$!
}

# wait_for <file>: until the app has quit, which it does once it has written the file.
wait_for() {
    local tries=0
    while kill -0 "$PID" 2>/dev/null; do
        tries=$((tries + 1))
        [ "$tries" -le 150 ] || die "the app does not quit (an older build?): $1"
        sleep 0.2
    done
    wait "$PID" 2>/dev/null || true
    PID=""
    [ -s "$1" ] || {
        cat "$WORK/log" >&2
        die "no image written: $1"
    }
}

# shot <language> <appearance> <name> <png>. A name ending in -desktop shows the shot of that
# name as on a desktop Mac (a Mac mini: no lid, no battery).
shot() {
    local language=$1 appearance=$2 name=$3 target=$4 flags desktop=""
    case $name in
        *-desktop)
            desktop=--desktop
            name=${name%-desktop}
            ;;
    esac
    case $name in
        illustration)
            rm -f "$WORK/shot.png"
            run_app "$language" --appearance "$appearance" --export-illustration "$WORK/shot.png"
            wait_for "$WORK/shot.png"
            cp "$WORK/shot.png" "$target"
            return
            ;;
        menu | menu-session | menu-blockers)
            # The menu bar menu as text (an open menu cannot be captured without Screen Recording):
            # <name>-<appearance>.txt next to the images.
            flags="--preview-settings"
            [ "$name" = menu-session ] && flags="$flags --preview-session"
            [ "$name" = menu-blockers ] && flags="$flags --preview-blockers"
            rm -f "$WORK/menu.txt"
            # shellcheck disable=SC2086 # the flags are separate words
            run_app "$language" $flags $desktop --appearance "$appearance" --dump-menu "$WORK/menu.txt"
            wait_for "$WORK/menu.txt"
            cp "$WORK/menu.txt" "${target%.png}.txt"
            return
            ;;
        general) flags="--preview-settings --on-battery --tab general" ;;
        general-adapter) flags="--preview-settings --tab general" ;;
        general-single) flags="--preview-settings --single-profile --tab general" ;;
        sessions | rules | safety | diagnostics | app | about) flags="--preview-settings --tab $name" ;;
        rule-editor) flags="--preview-settings --tab rules --edit-rule" ;;
        lid-help) flags="--preview-settings --tab general --show-help" ;;
        agent-help) flags="--preview-settings --tab sessions --show-help agent" ;;
        codex-help) flags="--preview-settings --tab sessions --show-help codex" ;;
        hibernate-confirm) flags="--preview-settings --hibernate-confirm" ;;
        hibernate-paused) flags="--preview-settings --hibernate-confirm paused" ;;
        welcome) flags="--preview-settings --welcome 1" ;;
        welcome-1) flags="--preview-settings --welcome 1 agents" ;;
        welcome-2) flags="--preview-approval --welcome 2" ;;
        welcome-3) flags="--preview-settings --welcome 3" ;;
        approval) flags="--preview-approval" ;;
        until | journal | awake) flags="--preview-settings --$name" ;;
        *) die "unknown screenshot $name" ;;
    esac
    rm -f "$WORK/shot.png"
    # shellcheck disable=SC2086 # the flags are separate words
    run_app "$language" $flags $desktop --appearance "$appearance" --snapshot "$WORK/shot.png"
    wait_for "$WORK/shot.png"
    cp "$WORK/shot.png" "$target"
}

for language in $LANGUAGES; do
    locale_of "$language" >/dev/null
    for appearance in $APPEARANCES; do
        if [ -n "$ALL" ]; then
            mkdir -p "$ALL/$language"
            for name in $SHOTS; do
                shot "$language" "$appearance" "$name" "$ALL/$language/$name-$appearance.png"
            done
        else
            target="$SITE/site/img/settings-$language-$appearance.png"
            # One set of settings for power adapter and battery: with its battery section, the
            # General tab scrolls and the shot is cut at the bottom.
            shot "$language" "$appearance" general-single "$target"
            # The settings window is 640 points wide.
            [ "$(sips -g pixelWidth "$target" | awk '/pixelWidth/ { print $2 }')" = 1280 ] ||
                die "$target is not 1280 pixels wide"
            # The tabs shown by the website's guides (its src/build.py, GUIDES).
            shot "$language" "$appearance" sessions "$SITE/site/img/stay-awake-$language-$appearance.png"
            shot "$language" "$appearance" safety "$SITE/site/img/safety-$language-$appearance.png"
            if [ "$language" = en ]; then
                swift "$ROOT/scripts/window-frame.swift" "$target" \
                    "$ROOT/docs/images/settings-$appearance.png" "$appearance"
                shot en "$appearance" illustration \
                    "$ROOT/docs/images/allow-background-service-$appearance.png"
            fi
        fi
        log "$language, $appearance"
    done
    [ -n "$ALL" ] || swift "$SITE/src/og-image.swift" "$language" >&2
done

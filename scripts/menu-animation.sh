#!/bin/bash
# Makes the animated PNG that shows the open menu, then the settings window:
# site/img/menu-settings-<lang>-<appearance>.png (website, mach73.eu card) and, in English,
# docs/images/menu-settings-<appearance>.png (README).
#
#   scripts/menu-animation.sh [lang ...]    default: every language with site/src/menu/menu-<lang>.png
#
# Input: site/src/menu/menu-<lang>.png, the open menu bar menu with its menu bar icon above, on a
# transparent background (the app cannot capture its own open menu without Screen Recording, so
# this is a capture by hand: open the menu, Command-Shift-4, then cut out the menu and its icon).
# The settings frame is site/img/settings-<lang>-<appearance>.png (scripts/screenshots.sh): run
# that first. Needs ffmpeg (Homebrew).

set -euo pipefail
cd "$(dirname "$0")/.."

WIDTH=880                 # canvas, in pixels (shown at half size, like the screenshots)
HOLD_MS=4000              # menu, then settings
FADE_MS=150               # one half-and-half frame between them
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if [ $# -eq 0 ]; then
    set -- $(ls site/src/menu/menu-*.png | sed 's|.*/menu-||; s|\.png$||')
fi

png() { ffmpeg -v error -y "$@" -compression_level 100 -pred mixed; }

for lang in "$@"; do
    menu=site/src/menu/menu-$lang.png
    [ -f "$menu" ] || { echo "$menu is missing" >&2; exit 1; }
    for appearance in light dark; do
        settings=site/img/settings-$lang-$appearance.png
        [ -f "$settings" ] || { echo "$settings is missing: run scripts/screenshots.sh" >&2; exit 1; }
        png -i "$settings" -vf "scale=$WIDTH:-1:flags=lanczos,format=rgba" "$WORK/settings.png"
        size=$(ffprobe -v error -show_entries stream=width,height -of csv=p=0:s=x "$WORK/settings.png")
        # The menu, centered on a transparent canvas of the settings' size.
        png -f lavfi -i "color=black@0:s=$size,format=rgba" -i "$menu" \
            -filter_complex "[0][1]overlay=x=(W-w)/2:y=(H-h)/2:format=auto,format=rgba" \
            -frames:v 1 "$WORK/menu.png"
        png -i "$WORK/menu.png" -i "$WORK/settings.png" \
            -filter_complex "[0]format=rgba[a];[1]format=rgba[b];[a][b]blend=all_expr='A*0.5+B*0.5',format=rgba" \
            "$WORK/fade.png"
        out=site/img/menu-settings-$lang-$appearance.png
        python3 -I scripts/apng.py "$out" "$WORK/menu.png:$HOLD_MS" "$WORK/fade.png:$FADE_MS" \
            "$WORK/settings.png:$HOLD_MS" "$WORK/fade.png:$FADE_MS"
        if [ "$lang" = en ]; then
            cp "$out" "docs/images/menu-settings-$appearance.png"
        fi
        echo "$out"
    done
done

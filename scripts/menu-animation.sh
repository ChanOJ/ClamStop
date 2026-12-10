#!/bin/bash
# Makes the animated PNG that shows the menu bar and open menu, then the settings window:
# site/img/menu-settings-<lang>-<appearance>.png, used by the website, the README (English) and
# the mach73.eu card (copies of en and fr in that repository).
#
#   scripts/menu-animation.sh [lang ...]    default: every language in site/src/menu/
#
# Input: site/src/menu/menu-<lang>-<appearance>.png, captures by hand of the open menu and the
# menu bar (the app cannot capture its own open menu without Screen Recording): Retina, the app in
# that language, macOS in that appearance; open the menu, Command-Shift-4, and drag from left of
# the Sleep Steward icon, above the top of the screen, to past its right edge and below the menu.
# scripts/menu-cutout.py keeps the menu bar and the menu, and makes the rest transparent.
# The settings frame is site/img/settings-<lang>-<appearance>.png (scripts/screenshots.sh): run
# that first. Needs ffmpeg (Homebrew). Then compress the outputs with TinyPNG (it keeps the
# animation; about 1 MB down to 300 KB each) and check they still have 4 frames.

set -euo pipefail
cd "$(dirname "$0")/.."

WIDTH=880                 # canvas, in pixels (shown at half size, like the screenshots)
HOLD_MS=4000              # menu, then settings
FADE_MS=150               # one half-and-half frame between them
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if [ $# -eq 0 ]; then
    set -- $(ls site/src/menu/menu-*-light.png | sed 's|.*/menu-||; s|-light\.png$||')
fi

png() { ffmpeg -v error -y "$@" -compression_level 100 -pred mixed; }

for lang in "$@"; do
    for appearance in light dark; do
        capture=site/src/menu/menu-$lang-$appearance.png
        [ -f "$capture" ] || { echo "$capture is missing" >&2; exit 1; }
        menu=$WORK/cutout.png
        python3 -I scripts/menu-cutout.py "$capture" "$menu"
        settings=site/img/settings-$lang-$appearance.png
        [ -f "$settings" ] || { echo "$settings is missing: run scripts/screenshots.sh" >&2; exit 1; }
        png -i "$settings" -vf "scale=$WIDTH:-1:flags=lanczos,format=rgba" "$WORK/settings.png"
        size=$(ffprobe -v error -show_entries stream=width,height -of csv=p=0:s=x "$WORK/settings.png")
        # The menu bar and menu, scaled down to the width of the settings if wider, centered on a
        # transparent canvas of the settings' size.
        png -f lavfi -i "color=black@0:s=$size,format=rgba" -i "$menu" \
            -filter_complex "[1]scale='min(iw,$WIDTH)':-1:flags=lanczos[m];[0][m]overlay=x=(W-w)/2:y=(H-h)/2:format=auto,format=rgba" \
            -frames:v 1 "$WORK/menu.png"
        png -i "$WORK/menu.png" -i "$WORK/settings.png" \
            -filter_complex "[0]format=rgba[a];[1]format=rgba[b];[a][b]blend=all_expr='A*0.5+B*0.5',format=rgba" \
            "$WORK/fade.png"
        out=site/img/menu-settings-$lang-$appearance.png
        python3 -I scripts/apng.py "$out" "$WORK/menu.png:$HOLD_MS" "$WORK/fade.png:$FADE_MS" \
            "$WORK/settings.png:$HOLD_MS" "$WORK/fade.png:$FADE_MS"
        echo "$out"
    done
done

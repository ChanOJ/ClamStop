# dmgbuild settings for the Sleep Steward DMG, read by scripts/make-dmg.sh:
#   dmgbuild -s scripts/dmg-settings.py -D app=<path to SleepSteward.app> -D background=<png> ...
# Keep the window size, icon size and positions in step with scripts/make-dmg-background.swift.
# dmgbuild writes the window layout (.DS_Store) itself: no Finder, no AppleScript.

import os.path

app = defines["app"]  # noqa: F821 (provided by dmgbuild)
app_name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"

files = [app]
symlinks = {"Applications": "/Applications"}

# The 1x PNG; dmgbuild finds background@2x.png next to it and combines both (tiffutil).
background = defines["background"]  # noqa: F821

# Window of 560 x 380 points, title bar included (content 560 x 348), no toolbar, sidebar, path or
# status bar (Finder still shows the last two when the person turned them on everywhere).
window_rect = ((200, 160), (560, 380))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

default_view = "icon-view"
show_icon_preview = False
arrange_by = None
icon_size = 88
text_size = 13
label_pos = "bottom"
icon_locations = {
    app_name: (150, 170),
    "Applications": (410, 170),
}

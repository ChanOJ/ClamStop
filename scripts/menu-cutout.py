"""Cut the menu bar and the open menu out of a screen capture, onto a transparent background.

Usage: python3 menu-cutout.py capture.png out.png [--debug]

The capture (Retina, light or dark) is a Command-Shift-4 area dragged across the whole menu bar
and below the open Sleep Steward menu; it may reach past the screen (other displays, or nothing:
transparent pixels). Kept:

- the menu bar, from the top of the screen (where the area outside the screen ends, in the
  rightmost column) to the right edge of the screen (where the bottom row turns transparent),
  starting between the item on the left of the Sleep Steward icon and that icon;
- the menu panel, found from its straight borders.

The desktop between them becomes transparent. Needs ffmpeg.
"""
import json
import subprocess
import sys

PANEL_RADIUS = 24     # corner radius of the menu panel, in pixels
STRIP_RADIUS = 14     # corners of the menu bar strip
EDGE = 14             # brightness step that marks an edge
LONG = 250            # a straight edge at least this long is a border of the panel


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=width,height", "-of", "json", path],
                         check=True, capture_output=True, text=True).stdout
    stream = json.loads(out)["streams"][0]
    return stream["width"], stream["height"]


def inside(x, y, box, radius):
    x0, y0, x1, y1 = box
    if not (x0 <= x <= x1 and y0 <= y <= y1):
        return False
    dx = max(x0 + radius - x, x - (x1 - radius), 0)
    dy = max(y0 + radius - y, y - (y1 - radius), 0)
    return dx * dx + dy * dy <= radius * radius


def main(capture, out, debug=False):
    width, height = probe(capture)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", capture, "-f", "rawvideo", "-pix_fmt", "rgba", "-"],
                         check=True, capture_output=True).stdout
    pixels = bytearray(raw)

    def alpha(x, y):
        return pixels[(y * width + x) * 4 + 3]

    def lum(x, y):
        i = (y * width + x) * 4
        return (pixels[i] + pixels[i + 1] + pixels[i + 2]) // 3

    # The screen: its top in the rightmost column, its right edge in the bottom row.
    top = next((y for y in range(height) if alpha(width - 1, y) == 0), 0)
    right = next((x for x in range(width) if alpha(x, height - 1) == 0), width) - 1
    if top == 0 and alpha(width - 1, 0) != 0:
        top = 0

    # The panel's borders: the longest straight edges below the menu bar.
    def h_edge(x, y):
        return abs(lum(x, y) - lum(x, y - 1)) >= EDGE

    def v_edge(x, y):
        return abs(lum(x, y) - lum(x - 1, y)) >= EDGE

    def longest_run(cells):
        best = run = 0
        for on in cells:
            run = run + 1 if on else 0
            best = max(best, run)
        return best

    below = top + 40          # clear of the menu bar
    rows = [y for y in range(below, height) if longest_run(h_edge(x, y) for x in range(1, right)) >= LONG]
    panel_top, panel_bottom = rows[0], rows[-1]
    mid = range(panel_top + PANEL_RADIUS, panel_bottom - PANEL_RADIUS)
    columns = [x for x in range(1, right) if longest_run(v_edge(x, y) for y in mid) >= len(mid) * 0.9]
    panel_left, panel_right = columns[0], columns[-1]
    # Edges sit on the first pixel past the step: the border pixel is one before for the top and
    # left, and the step itself for the bottom and right.
    panel = (panel_left - 1, panel_top - 1, panel_right, panel_bottom)

    # The menu bar: between the item on the left of the Sleep Steward icon and the icon. The
    # icon (with its highlight) starts right of the panel's left border; the gap before it runs
    # back to the previous item.
    bar = range(top + 4, panel_top - 8)
    background = lum(right - 2, top + 4)

    def marked(x):
        return any(abs(lum(x, y) - background) >= EDGE for y in bar)

    icon = next(x for x in range(panel_left - 4, right) if marked(x))
    gap_end = icon
    while gap_end > 0 and not marked(gap_end - 1):
        gap_end -= 1
    left = (gap_end + icon) // 2
    strip = (left, top, right, panel_top - 6)

    if debug:
        print(f"screen top {top}, right {right}; icon at {icon}, gap from {gap_end}; panel {panel}")
    for y in range(height):
        for x in range(width):
            if not (inside(x, y, panel, PANEL_RADIUS) or inside(x, y, strip, STRIP_RADIUS)):
                pixels[(y * width + x) * 4 + 3] = 0
    crop = f"crop={right - left + 1}:{panel[3] - top + 1}:{left}:{top}"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{width}x{height}",
                    "-i", "-", "-vf", crop, "-frames:v", "1", out], input=bytes(pixels), check=True)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], "--debug" in sys.argv[3:])

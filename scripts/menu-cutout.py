"""Cut the open menu and the menu bar out of a screen capture, onto a transparent background.

Usage: python3 menu-cutout.py capture.png out.png

The capture (Retina, dark desktop) shows the menu bar at the top and the open Sleep Steward menu
below it. Kept: the menu bar strip above the menu (rounded rectangle) and the menu itself (its
rounded panel); the desktop and its icons become transparent. Needs ffmpeg.
"""
import json
import subprocess
import sys

LIGHT = 22       # brightness above which a pixel belongs to the panel, not the black desktop
PANEL_RADIUS = 22
STRIP_RADIUS = 14
GAP = 4          # pixels kept between the menu bar strip and the panel


def size(path):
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


def main(capture, out):
    width, height = size(capture)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", capture, "-f", "rawvideo", "-pix_fmt", "rgba", "-"],
                         check=True, capture_output=True).stdout
    pixels = bytearray(raw)

    def light(x, y):
        i = (y * width + x) * 4
        return (pixels[i] + pixels[i + 1] + pixels[i + 2]) / 3 >= LIGHT

    # The panel's top: the first row below the menu bar with a long run of light pixels.
    def run_from_left(y):
        start = next((x for x in range(width // 2) if light(x, y)), None)
        if start is None:
            return None
        end = start
        while end + 1 < width and light(end + 1, y):
            end += 1
        return start, end

    top = next(y for y in range(60, height) if (r := run_from_left(y)) and r[1] - r[0] > 300)
    # Its sides, from a row well inside (below the header, clear of the rounded corners).
    left, right = run_from_left(top + PANEL_RADIUS + 10)
    # Its bottom: down the middle (the desktop picture can be light near the corners).
    probe = (left + right) // 2
    bottom = top
    while bottom + 1 < height and light(probe, bottom + 1):
        bottom += 1
    panel = (left, top, right, bottom)
    strip = (0, 0, width - 1, top - GAP)

    for y in range(height):
        for x in range(width):
            if not (inside(x, y, panel, PANEL_RADIUS) or inside(x, y, strip, STRIP_RADIUS)):
                pixels[(y * width + x) * 4 + 3] = 0
    # Crop to what is kept.
    crop_height = bottom + 1
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{width}x{height}",
                    "-i", "-", "-vf", f"crop={width}:{crop_height}:0:0", "-frames:v", "1", out],
                   input=bytes(pixels), check=True)
    print(f"{out}: panel {panel}, menu bar strip height {top - GAP}")


if __name__ == "__main__":
    main(*sys.argv[1:])

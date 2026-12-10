"""Assemble an endless APNG from PNG frames of the same size and format.

Usage: python3 apng.py out.png frame1.png:ms frame2.png:ms ...
"""
import struct
import sys
import zlib


def chunks(data):
    pos = 8
    while pos < len(data):
        length, = struct.unpack(">I", data[pos:pos + 4])
        kind = data[pos + 4:pos + 8]
        yield kind, data[pos + 8:pos + 8 + length]
        pos += 12 + length


def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))


out, *specs = sys.argv[1:]
frames = []
for spec in specs:
    path, ms = spec.rsplit(":", 1)
    frames.append((dict(), [], int(ms)))
    data = open(path, "rb").read()
    for kind, body in chunks(data):
        if kind == b"IHDR":
            frames[-1][0]["IHDR"] = body
        elif kind == b"IDAT":
            frames[-1][1].append(body)
ihdr = frames[0][0]["IHDR"]
assert all(f[0]["IHDR"] == ihdr for f in frames), "frames differ in size or format"
width, height = struct.unpack(">II", ihdr[:8])
result = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"acTL", struct.pack(">II", len(frames), 0))
seq = 0
for index, (_, idats, ms) in enumerate(frames):
    # Full frame, delay in ms, dispose none, blend source (each frame replaces the canvas).
    result += chunk(b"fcTL", struct.pack(">IIIIIHHBB", seq, width, height, 0, 0, ms, 1000, 0, 0))
    seq += 1
    for body in idats:
        if index == 0:
            result += chunk(b"IDAT", body)
        else:
            result += chunk(b"fdAT", struct.pack(">I", seq) + body)
            seq += 1
result += chunk(b"IEND", b"")
open(out, "wb").write(result)

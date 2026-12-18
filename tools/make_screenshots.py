#!/usr/bin/env python3
"""Render the documentation screenshots from the real assembly binary.

Each frame is produced by `build/celluloid86 --shot` (the pure x86-64 UI
renderer), converted from its top-down 32-bit BMP to PNG with a small
standard-library encoder.  No third-party modules are needed (the build
itself needs none either).
"""
from __future__ import annotations

import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "build" / "celluloid86"
OUT = ROOT / "docs" / "screenshots"

SHOTS = [
    (
        "awe-amber-aperture.png",
        ["--preset", "0", "--tick", "4"],
        "AWE / 0000 Amber Aperture — default landing view with stereo harmonic preview.",
    ),
    (
        "grief-winter-requiem.png",
        ["--preset", "741", "--playing", "--voicing", "3",
         "--macros", "15,20,30,10,0,25,-10,0", "--note", "60", "--tick", "8"],
        "GRIEF / 0741 Winter Requiem — live dual-trace scope, OPEN voicing, modified DNA knobs.",
    ),
    (
        "fury-broken-pulse.png",
        ["--preset", "2937", "--playing", "--audio-live", "--voicing", "2",
         "--note", "57", "--octave", "3", "--tick", "17"],
        "FURY / 2937 Broken Pulse — live audio indicator, TRI voicing, low octave.",
    ),
    (
        "triumph-muted-aurora.png",
        ["--preset", "3882", "--playing", "--audio-live", "--voicing", "3",
         "--note", "72", "--octave", "5", "--tick", "23"],
        "TRIUMPH / 3882 Muted Aurora — upper octave, OPEN voicing, playing state.",
    ),
]


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def bmp_to_png(bmp: Path, png: Path) -> tuple[int, int]:
    """Convert a 1280x800 top-down 32-bit BI_RGB BMP to an RGB PNG."""
    raw = bmp.read_bytes()
    if raw[:2] != b"BM":
        raise ValueError(f"{bmp}: not a BMP file")
    pixel_off = struct.unpack_from("<I", raw, 10)[0]
    w, h = struct.unpack_from("<ii", raw, 18)
    bpp = struct.unpack_from("<H", raw, 28)[0]
    if bpp != 32:
        raise ValueError(f"{bmp}: expected 32-bit BMP, got {bpp}")
    top_down = h < 0
    height = abs(h)
    stride = w * 4
    if len(raw) < pixel_off + stride * height:
        raise ValueError(f"{bmp}: truncated pixel data")
    # Build PNG scanlines (filter byte 0 + RGB rows, top row first).
    rows = []
    for y in range(height):
        src_y = y if top_down else height - 1 - y
        start = pixel_off + src_y * stride
        row = raw[start:start + stride]
        rgb = bytearray(w * 3)
        # BMP stores B, G, R, X; PNG wants R, G, B.
        rgb[0::3] = row[2::4]
        rgb[1::3] = row[1::4]
        rgb[2::3] = row[0::4]
        rows.append(b"\x00" + bytes(rgb))
    ihdr = struct.pack(">IIBBBBB", w, height, 8, 2, 0, 0, 0)
    data = (b"\x89PNG\r\n\x1a\n" + _png_chunk(b"IHDR", ihdr)
            + _png_chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
            + _png_chunk(b"IEND", b""))
    png.write_bytes(data)
    return w, height


def main() -> int:
    if not BIN.exists():
        sys.exit(f"missing {BIN}; run `make` first")
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="celluloid_shots_") as td:
        for name, args, blurb in SHOTS:
            bmp = Path(td) / name.replace(".png", ".bmp")
            png = OUT / name
            subprocess.run([str(BIN), "--shot", str(bmp), *args], check=True,
                           stdout=subprocess.DEVNULL)
            w, h = bmp_to_png(bmp, png)
            if (w, h) != (1280, 800):
                sys.exit(f"unexpected screenshot size {(w, h)}")
            print(f"  {name:28s} {png.stat().st_size:>7d} B  {blurb}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

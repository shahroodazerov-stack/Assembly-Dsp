#!/usr/bin/env python3
"""Render the documentation screenshots from the real assembly binary.

Each frame is produced by `build/celluloid86 --shot` (the pure x86-64 UI
renderer), converted from its top-down 32-bit BMP to PNG with Pillow.
Requires: Pillow (only for this asset tool; the build itself needs none).
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.exit("Pillow is required for make_screenshots.py (pip install pillow)")

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "build" / "celluloid86"
OUT = ROOT / "docs" / "screenshots"

SHOTS = [
    (
        "hero-awe.png",
        ["--preset", "0", "--tick", "4"],
        "AWE / 0000 Amber Aperture — the default landing view.",
    ),
    (
        "grief-ivory-harbor.png",
        ["--preset", "741", "--playing", "--note", "60", "--tick", "8"],
        "GRIEF / 0741 Ivory Harbor — auditioning a felt brass swell.",
    ),
    (
        "fury-cinder-signal.png",
        ["--preset", "2937", "--playing", "--audio-live", "--note", "57",
         "--octave", "3", "--tick", "17"],
        "FURY / 2937 Cinder Signal — live audio indicator, low octave.",
    ),
    (
        "triumph-soft-symphony.png",
        ["--preset", "3882", "--playing", "--audio-live", "--note", "72",
         "--octave", "5", "--tick", "23"],
        "TRIUMPH / 3882 Soft Symphony — upper octave, playing state.",
    ),
]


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
            with Image.open(bmp) as im:
                if im.size != (1280, 800):
                    sys.exit(f"unexpected screenshot size {im.size}")
                im.convert("RGB").save(png, optimize=True)
            print(f"  {name:28s} {png.stat().st_size:>7d} B  {blurb}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

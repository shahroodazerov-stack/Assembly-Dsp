#!/usr/bin/env python3
"""Asset compiler for CELLULOID 86.

Downloads the open-licensed editorial typefaces (SIL OFL 1.1), rasterizes a
compact 8-bit alpha glyph atlas for the pure x86-64 assembly UI, and emits
src/font.s.  Fonts are build-time inputs only; src/font.s is committed, so a
normal build needs no Python, Pillow, network or font files.

Atlas format (all little-endian, non-PIE ET_EXEC):
  font_desc: 5 x 16 bytes:
      .long line_height, .long ascent, .quad glyph_records_ptr
  glyph record: 16 bytes (102 records per font, glyph id 0..101):
      .byte w, h, bearing_x (s8), bearing_y (s8), advance, 0, 0, 0
      .quad alpha_bitmap_ptr
  glyph ids: ASCII 32..126 -> 0..94
      95 U+2014 em dash, 96 U+00B7 middle dot, 97 U+2022 bullet,
      98 U+2190 left, 99 U+2191 up, 100 U+2192 right, 101 U+2193 down
  Bitmaps are w*h bytes of 8-bit coverage, row-major, tightly cropped.
  Drawing top-left = (pen_x + bearing_x, baseline_y + bearing_y).
"""
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = "/tmp/celluloid_fonts"
ASSETS = os.path.join(ROOT, "assets", "fonts")
OUT = os.path.join(ROOT, "src", "font.s")

BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
SOURCES = {
    "Cormorant.ttf": BASE + "cormorantgaramond/CormorantGaramond%5Bwght%5D.ttf",
    "Cormorant-Italic.ttf": BASE + "cormorantgaramond/CormorantGaramond-Italic%5Bwght%5D.ttf",
    "Manrope.ttf": BASE + "manrope/Manrope%5Bwght%5D.ttf",
    "OFL-CormorantGaramond.txt": BASE + "cormorantgaramond/OFL.txt",
    "OFL-Manrope.txt": BASE + "manrope/OFL.txt",
}

# (font file, weight axis, pixel size, human name)
FONTS = [
    ("Cormorant.ttf",        500, 52, "Cormorant Garamond Medium 52 (Display)"),
    ("Cormorant-Italic.ttf", 500, 21, "Cormorant Garamond Medium Italic 21 (Scene)"),
    ("Manrope.ttf",          500, 13, "Manrope Medium 13 (UI / Texture)"),
    ("Manrope.ttf",          650, 11, "Manrope SemiBold 11 (Labels / Telemetry)"),
    ("Manrope.ttf",          650, 14, "Manrope SemiBold 14 (Cue names / Buttons)"),
    ("Cormorant.ttf",        600, 42, "Cormorant Garamond SemiBold 42 (Brand)"),
    ("Manrope.ttf",          700, 12, "Manrope Bold 12 (Values / Pills)"),
]

SPECIALS = [(0x2014, "em dash"), (0x00B7, "middle dot"), (0x2022, "bullet"),
            (0x2190, "left arrow"), (0x2191, "up arrow"),
            (0x2192, "right arrow"), (0x2193, "down arrow")]
CHARS = [chr(c) for c in range(32, 127)] + [chr(c) for c, _ in SPECIALS]


def fetch():
    os.makedirs(CACHE, exist_ok=True)
    os.makedirs(ASSETS, exist_ok=True)
    for name, url in SOURCES.items():
        path = os.path.join(CACHE, name)
        if not os.path.exists(path) or os.path.getsize(path) < 1000:
            req = urllib.request.Request(url, headers={"User-Agent": "celluloid86-asset-builder"})
            with urllib.request.urlopen(req, timeout=60) as r, open(path, "wb") as f:
                f.write(r.read())
        if name.startswith("OFL-"):
            with open(path, "rb") as s, open(os.path.join(ASSETS, name), "wb") as d:
                d.write(s.read())
    return {name: os.path.join(CACHE, name) for name in SOURCES}


def rasterize(font, ch):
    """Return (w, h, bx, by, advance, bytes) for one glyph."""
    adv = int(round(font.getlength(ch)))
    if ch == " ":
        return (0, 0, 0, 0, max(adv, 4), b"")
    bbox = font.getbbox(ch, anchor="ls")
    left, top, right, bottom = bbox
    w = max(0, right - left)
    h = max(0, bottom - top)
    if w == 0 or h == 0:
        return (0, 0, 0, 0, max(adv, 1), b"")
    import PIL.Image
    import PIL.ImageDraw
    pad = 2
    img = PIL.Image.new("L", (w + pad * 2, h + pad * 2), 0)
    PIL.ImageDraw.Draw(img).text((pad - left, pad - top), ch, font=font, fill=255, anchor="ls")
    img = img.crop((pad, pad, pad + w, pad + h))
    return (w, h, left, top, adv, img.tobytes())


def main():
    paths = fetch()
    from PIL import ImageFont
    out = []
    out.append("/* CELLULOID 86 — generated bitmap font atlas. Do not edit by hand.\n"
               " * Regenerate with: python3 tools/gen_fonts.py\n"
               " * Typefaces: Cormorant Garamond (Christian Thalmann), Manrope (Mikhail Sharanda).\n"
               " * Both under SIL Open Font License 1.1; license texts in assets/fonts/.\n"
               " */\n")
    out.append(".section .rodata\n.balign 16\n.globl font_desc\nfont_desc:\n")
    font_blocks = []
    desc_lines = []
    total_bytes = 0
    for fi, (fname, weight, size, label) in enumerate(FONTS):
        font = ImageFont.truetype(paths[fname], size, layout_engine=ImageFont.Layout.BASIC)
        try:
            font.set_variation_by_axes([weight])
        except Exception:
            pass
        ascent, descent = font.getmetrics()
        desc_lines.append("    /* %d: %s */\n    .long %d, %d\n    .quad .Lfnt_%d_rec\n"
                          % (fi, label, ascent + descent, ascent, fi))
        recs = []
        blocks = []
        for gi, ch in enumerate(CHARS):
            w, h, bx, by, adv, data = rasterize(font, ch)
            total_bytes += len(data)
            if data:
                blk = [".Lfnt_%d_g%d:" % (fi, gi)]
                for i in range(0, len(data), 16):
                    blk.append("    .byte " + ",".join(str(b) for b in data[i:i + 16]))
                blocks.append("\n".join(blk))
                ptr = ".Lfnt_%d_g%d" % (fi, gi)
            else:
                ptr = "0"
            recs.append("    .byte %d,%d,%d,%d,%d,0,0,0\n    .quad %s"
                        % (w, h, bx & 0xFF, by & 0xFF, adv, ptr))
        font_blocks.append(".balign 16\n.Lfnt_%d_rec:\n%s\n" % (fi, "\n".join(recs)))
        font_blocks.append("\n".join(blocks) + "\n")
        print("font %d %-52s glyphs=%d data=%d bytes" % (fi, label, len(CHARS), sum(len(rasterize(font, c)[5]) for c in CHARS)))
    out.append("".join(desc_lines))
    out.append("\n")
    out.append("".join(font_blocks))
    out.append(".section .note.GNU-stack,\"\",@progbits\n")
    with open(OUT, "w") as f:
        f.write("".join(out))
    print("wrote %s (%d bytes, %d bitmap bytes)" % (OUT, os.path.getsize(OUT), total_bytes))


if __name__ == "__main__":
    main()

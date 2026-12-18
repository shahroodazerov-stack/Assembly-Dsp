#!/usr/bin/env python3
"""Build the documentation audio assets from the real assembly renderer.

Outputs (docs/audio/):
  celluloid86-16-feels-reel.wav  one cue per feel, equal-power crossfaded
  01-amber-aperture.wav          raw single-note render, no post-processing
  02-ivory-harbor.wav            raw single-note render, no post-processing
  03-amber-postcard.wav          raw single-note render, no post-processing

The reel only uses Python's standard library.  Each cue is rendered by
`build/celluloid86 --render`; the reel then applies a transparent per-cue
loudness trim (RMS target with a peak ceiling) and crossfades the cues.
"""
from __future__ import annotations

import array
import math
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "build" / "celluloid86"
OUT = ROOT / "docs" / "audio"

# (feel, cue name, preset index, midi note, seconds)
FEELS = [
    ("AWE",        "Amber Aperture",        0,    60, 6.0),
    ("DREAD",      "Dusk Season",           373,  55, 5.0),
    ("GRIEF",      "Ivory Harbor",          741,  52, 5.5),
    ("TENDERNESS", "Feral Halo",            768,  64, 5.0),
    ("NOSTALGIA",  "Silent Cathedral",      1066, 57, 5.0),
    ("HOPE",       "Restless Nocturne",     1315, 67, 5.5),
    ("HEROISM",    "Wandering Harbor",      1578, 52, 5.0),
    ("SUSPENSE",   "Pale Meridian",         2027, 55, 5.0),
    ("ROMANCE",    "Pale Daybreak",         2133, 57, 5.0),
    ("MYSTERY",    "Dusk Halo",             2389, 55, 5.0),
    ("SOLITUDE",   "Gentle Reliquary",      2560, 60, 5.5),
    ("FURY",       "Cinder Signal",         2937, 45, 5.0),
    ("REVERIE",    "Soft Prelude",          3301, 60, 5.5),
    ("MIRTH",      "Pale Aurora",           3328, 67, 5.0),
    ("REVERENCE",  "Scarlet Constellation", 3669, 48, 5.5),
    ("TRIUMPH",    "Amber Postcard",        4095, 60, 7.0),
]

FEATURES = [
    ("01-amber-aperture.wav",  "AWE / 0000 Amber Aperture",  0,    60, 8.0),
    ("02-ivory-harbor.wav",    "GRIEF / 0741 Ivory Harbor",  741,  55, 8.5),
    ("03-amber-postcard.wav",  "TRIUMPH / 4095 Amber Postcard", 4095, 60, 9.0),
]

FS = 48000
XFADE_S = 0.55
TARGET_RMS_DB = -21.0
PEAK_CEIL = 0.86
GAIN_MIN_DB = -9.0
GAIN_MAX_DB = 12.0


def render(preset: int, note: int, seconds: float, path: Path) -> None:
    cmd = [str(BIN), "--render", str(path), "--preset", str(preset),
           "--note", str(note), "--duration", f"{seconds:.2f}"]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)


def read_pcm(path: Path) -> array.array:
    with wave.open(str(path), "rb") as w:
        if (w.getnchannels(), w.getsampwidth(), w.getframerate()) != (2, 2, FS):
            raise RuntimeError(f"unexpected WAV format in {path}")
        data = array.array("h")
        data.frombytes(w.readframes(w.getnframes()))
    if sys.byteorder != "little":
        data.byteswap()
    return data


def stats(samples: array.array) -> tuple[float, float]:
    peak = 0.0
    energy = 0.0
    for s in samples:
        a = abs(s)
        if a > peak:
            peak = a
        energy += float(s) * float(s)
    rms = math.sqrt(energy / max(1, len(samples)))
    return peak / 32768.0, rms / 32768.0


def db(x: float) -> float:
    return 20.0 * math.log10(max(x, 1e-12))


def trim_and_shape(raw: array.array, xf_frames: int, last: bool) -> array.array:
    """Apply loudness trim, equal-power edge fades and (for the final cue) a tail fade."""
    peak, rms = stats(raw)
    gain_db = TARGET_RMS_DB - db(rms)
    gain_db = max(GAIN_MIN_DB, min(GAIN_MAX_DB, gain_db))
    # Keep the peak below the ceiling after trimming.
    gain_db = min(gain_db, db(PEAK_CEIL) - db(peak))
    gain = 10.0 ** (gain_db / 20.0)

    n_frames = len(raw) // 2
    xf = min(xf_frames, n_frames // 3)
    tail = min(int(0.9 * FS), n_frames // 3) if last else 0
    out = array.array("h", [0]) * len(raw)
    half_pi = math.pi / 2.0

    for f in range(n_frames):
        env = 1.0
        if f < xf:
            env *= math.sin(half_pi * f / xf)
        if f >= n_frames - xf:
            env *= math.cos(half_pi * (f - (n_frames - xf)) / xf)
        if last and f >= n_frames - tail:
            env *= math.cos(half_pi * (f - (n_frames - tail)) / tail)
        g = gain * env
        i = f * 2
        for c in (0, 1):
            v = int(round(raw[i + c] * g))
            if v > 32767:
                v = 32767
            elif v < -32768:
                v = -32768
            out[i + c] = v
    return out


def write_wav(path: Path, samples: array.array) -> None:
    data = samples
    if sys.byteorder != "little":
        data = array.array("h", samples)
        data.byteswap()
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(FS)
        w.writeframes(data.tobytes())


def fmt_time(sec: float) -> str:
    return f"{int(sec // 60):02d}:{sec % 60:05.2f}"


def build_reel(tmp: Path) -> int:
    xf = int(round(XFADE_S * FS))
    out = array.array("h")
    starts = []
    for idx, (feel, name, preset, note, seconds) in enumerate(FEELS):
        src = tmp / f"cue_{idx:02d}.wav"
        render(preset, note, seconds, src)
        raw = read_pcm(src)
        seg = trim_and_shape(raw, xf, last=(idx == len(FEELS) - 1))
        if idx == 0:
            starts.append(0.0)
            out = seg
            continue
        starts.append((len(out) // 2 - xf) / FS)
        # Equal-power mix of the previous tail and the incoming head.
        base = len(out) - xf * 2
        for i in range(xf * 2):
            v = out[base + i] + seg[i]
            if v > 32767:
                v = 32767
            elif v < -32768:
                v = -32768
            out[base + i] = v
        out.extend(seg[xf * 2:])

    peak, rms = stats(out)
    # Safety trim if crossfade summing ever exceeds full scale.
    if peak > 0.985:
        g = 0.975 / peak
        for i in range(len(out)):
            v = int(round(out[i] * g))
            if v > 32767:
                v = 32767
            elif v < -32768:
                v = -32768
            out[i] = v
        peak, rms = stats(out)

    dst = OUT / "celluloid86-16-feels-reel.wav"
    write_wav(dst, out)
    total = len(out) / 2 / FS
    print(f"  {dst.name}: {total:.2f}s  {dst.stat().st_size} bytes  "
          f"peak {db(peak):.2f} dBFS  rms {db(rms):.2f} dBFS")
    print("  reel timeline:")
    for (feel, name, preset, _note, seconds), start in zip(FEELS, starts):
        print(f"    {fmt_time(start)}  {feel:<10s} {preset:04d}  {name}  ({seconds:.1f}s)")
    return 0


def main() -> int:
    if not BIN.exists():
        sys.exit(f"missing {BIN}; run `make` first")
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="celluloid_reel_") as td:
        tmp = Path(td)
        print("Rendering demo reel from build/celluloid86 ...")
        build_reel(tmp)
        print("Rendering raw feature cues (no post-processing) ...")
        for fname, label, preset, note, seconds in FEATURES:
            dst = OUT / fname
            render(preset, note, seconds, dst)
            raw = read_pcm(dst)
            peak, rms = stats(raw)
            print(f"  {fname:24s} {len(raw) / 2 / FS:5.2f}s  {dst.stat().st_size:>8d} B  "
                  f"peak {db(peak):6.2f} dBFS  rms {db(rms):6.2f} dBFS  [{label}]")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

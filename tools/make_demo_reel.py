#!/usr/bin/env python3
"""Build the documentation audio assets from the real assembly renderer.

Outputs (docs/audio/):
  celluloid86-16-feels-reel.wav  one cue per feel, equal-power crossfaded
  01-amber-aperture.wav          raw single-note render, no post-processing
  02-ivory-harbor.wav            raw single-note render, no post-processing
  03-amber-postcard.wav          raw single-note render, no post-processing

The reel tours the 16 feels with one showcase cue each.  When the CLI supports
polyphonic rendering (`--notes LIST` and `--strum-ms MS`, detected from
`--help`), every cue is rendered with a musical voicing; otherwise the script
falls back to the cue's original single root note with `--note`.  Use
`--single-note` / `--no-chords` (or `CELLULOID_REEL_SINGLE=1`) to force the
single-note path, e.g. for comparison.

The reel only uses Python's standard library.  Each cue is rendered by
`build/celluloid86 --render`; the reel then applies a transparent per-cue
loudness trim (RMS target with a peak ceiling), equal-power crossfades in
floating point, and a final peak safety scale before 16-bit conversion.
The three feature cues are always raw single-note `--render` output with no
post-processing.
"""
from __future__ import annotations

import array
import math
import os
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = Path(os.environ.get("CELLULOID86_BIN", str(ROOT / "build" / "celluloid86")))
OUT = ROOT / "docs" / "audio"

# Each reel entry:
#   (feel, cue name, preset, root_note, voicing, strum_ms, gate_ms, seconds)
# `root_note` is the original showcase note used by the single-note fallback.
# `voicing` is used when the CLI supports --notes.  Low roots (36..60) keep the
# bottom solid without mud; upper voices add colour in octaves 4-5.  Strum and
# gate are tuned per archetype so attacks open naturally and releases breathe
# into the 0.55 s crossfades.
FEELS = [
    ("AWE",        "Amber Aperture",        0,    60, (48, 55, 60, 64, 67, 72),     40, 4400, 6.5),
    ("DREAD",      "Dusk Season",           373,  55, (43, 50, 55, 58),             30, 3800, 5.5),
    ("GRIEF",      "Ivory Harbor",          741,  52, (40, 47, 52, 55),             35, 4200, 6.0),
    ("TENDERNESS", "Feral Halo",            768,  64, (52, 56, 59, 64, 68),         45, 3600, 5.5),
    ("NOSTALGIA",  "Silent Cathedral",      1066, 57, (45, 52, 57, 61, 64),         30, 3900, 5.5),
    ("HOPE",       "Restless Nocturne",     1315, 67, (60, 64, 67, 72, 76, 79),     75, 4300, 6.5),
    ("HEROISM",    "Wandering Harbor",      1578, 52, (40, 47, 52, 56, 59, 64),     35, 4200, 6.0),
    ("SUSPENSE",   "Pale Meridian",         2027, 55, (43, 55, 61),                 25, 3400, 5.0),
    ("ROMANCE",    "Pale Daybreak",         2133, 57, (45, 52, 57, 61, 64, 69),     40, 3900, 5.5),
    ("MYSTERY",    "Dusk Halo",             2389, 55, (43, 50, 55, 59),             35, 3800, 5.5),
    ("SOLITUDE",   "Gentle Reliquary",      2560, 60, (48, 55, 60, 64),            200, 3700, 6.0),
    ("FURY",       "Cinder Signal",         2937, 45, (40, 45, 52, 57, 61, 64),     15, 4300, 6.0),
    ("REVERIE",    "Soft Prelude",          3301, 60, (48, 55, 60, 64, 67, 74),     55, 4100, 6.0),
    ("MIRTH",      "Pale Aurora",           3328, 67, (55, 60, 64, 67, 71, 76),     70, 3200, 5.0),
    ("REVERENCE",  "Scarlet Constellation", 3669, 48, (36, 43, 48, 52, 55, 60),     45, 4600, 6.5),
    ("TRIUMPH",    "Amber Postcard",        4095, 60, (36, 48, 55, 60, 64, 67, 72), 12, 3600, 8.0),
]

FEATURES = [
    ("01-amber-aperture.wav",  "AWE / 0000 Amber Aperture",  0,    60, 8.0),
    ("02-ivory-harbor.wav",    "GRIEF / 0741 Ivory Harbor",  741,  55, 8.5),
    ("03-amber-postcard.wav",  "TRIUMPH / 4095 Amber Postcard", 4095, 60, 9.0),
]

FS = 48000
XFADE_S = 0.55
TARGET_RMS_DB = -21.0
PEAK_CEIL_DB = -1.5      # per-cue ceiling after RMS trim
SAFETY_CEIL_DB = -1.0    # reel ceiling after crossfade summing
GAIN_MIN_DB = -12.0
GAIN_MAX_DB = 12.0
NOTE_NAMES = ("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")

USAGE = """usage: make_demo_reel.py [--single-note|--no-chords] [-h|--help]

Rebuild docs/audio/ from build/celluloid86 (set CELLULOID86_BIN to override).

  --single-note, --no-chords
      Force the single-note reel path even when the binary supports --notes.
      The environment variable CELLULOID_REEL_SINGLE=1 does the same.
"""


def fmt_time(sec: float) -> str:
    return f"{int(sec // 60):02d}:{sec % 60:05.2f}"


def note_name(midi: int) -> str:
    return f"{NOTE_NAMES[midi % 12]}{midi // 12 - 1}"


def db(x: float) -> float:
    return 20.0 * math.log10(max(x, 1e-12))


def probe_polyphony() -> tuple[bool, bool]:
    """Return (supports --notes, supports --strum-ms) by inspecting --help."""
    try:
        res = subprocess.run([str(BIN), "--help"], capture_output=True, text=True)
        text = (res.stdout or "") + (res.stderr or "")
    except OSError:
        return False, False
    return ("--notes" in text), ("--strum-ms" in text)


def render(preset: int, notes: tuple[int, ...], seconds: float, path: Path, *,
           poly: bool = False, strum_ms: int = 0, gate_ms: int | None = None) -> None:
    cmd = [str(BIN), "--render", str(path), "--preset", str(preset)]
    if poly:
        cmd += ["--notes", ",".join(str(n) for n in notes)]
    else:
        cmd += ["--note", str(notes[0])]
    if poly and strum_ms > 0:
        cmd += ["--strum-ms", str(int(strum_ms))]
    if gate_ms is not None:
        cmd += ["--gate-ms", str(int(gate_ms))]
    cmd += ["--duration", f"{seconds:.2f}"]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        sys.stderr.write("render failed: " + " ".join(cmd) + "\n")
        if res.stdout:
            sys.stderr.write(res.stdout)
        if res.stderr:
            sys.stderr.write(res.stderr)
        raise SystemExit(1)


def read_pcm(path: Path) -> array.array:
    with wave.open(str(path), "rb") as w:
        if (w.getnchannels(), w.getsampwidth(), w.getframerate()) != (2, 2, FS):
            raise RuntimeError(f"unexpected WAV format in {path}")
        data = array.array("h")
        data.frombytes(w.readframes(w.getnframes()))
    if sys.byteorder != "little":
        data.byteswap()
    return data


def stats(samples) -> tuple[float, float]:
    """Peak and RMS of 16-bit stereo samples, normalized to full scale."""
    peak = 0.0
    energy = 0.0
    for s in samples:
        a = abs(s)
        if a > peak:
            peak = a
        energy += float(s) * float(s)
    rms = math.sqrt(energy / max(1, len(samples)))
    return peak / 32768.0, rms / 32768.0


def float_stats(samples: array.array) -> tuple[float, float]:
    peak = 0.0
    energy = 0.0
    for x in samples:
        a = abs(x)
        if a > peak:
            peak = a
        energy += x * x
    rms = math.sqrt(energy / max(1, len(samples)))
    return peak, rms


def trim_and_shape(raw: array.array, xf_frames: int, last: bool) -> array.array:
    """Loudness trim, equal-power edge fades and final-cue tail fade.

    Returns float stereo samples (L, R interleaved).  The per-cue gain keeps
    the peak at or below PEAK_CEIL so crossfade sums stay well behaved.
    """
    peak, rms = stats(raw)
    gain_db = TARGET_RMS_DB - db(rms)
    gain_db = max(GAIN_MIN_DB, min(GAIN_MAX_DB, gain_db))
    # Keep the peak below the per-cue ceiling after trimming.
    gain_db = min(gain_db, PEAK_CEIL_DB - db(peak))
    gain = (10.0 ** (gain_db / 20.0)) / 32768.0

    n_frames = len(raw) // 2
    xf = min(xf_frames, n_frames // 3)
    tail = min(int(0.9 * FS), n_frames // 3) if last else 0
    out = array.array("f", [0.0]) * len(raw)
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
        out[i] = raw[i] * g
        out[i + 1] = raw[i + 1] * g
    return out


def to_i16(samples: array.array) -> array.array:
    out = array.array("h", [0]) * len(samples)
    for i, x in enumerate(samples):
        v = int(round(x * 32768.0))
        if v > 32767:
            v = 32767
        elif v < -32768:
            v = -32768
        out[i] = v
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


def build_reel(tmp: Path, poly: bool, strum_ok: bool) -> int:
    xf = int(round(XFADE_S * FS))
    out = array.array("f")
    starts = []
    timeline = []
    for idx, (feel, name, preset, root, voicing, strum_ms, gate_ms, seconds) in enumerate(FEELS):
        src = tmp / f"cue_{idx:02d}.wav"
        if poly:
            notes = voicing
            strum = strum_ms if strum_ok else 0
            render(preset, notes, seconds, src, poly=True, strum_ms=strum, gate_ms=gate_ms)
            mode = f"chord x{len(notes)}"
            detail = " ".join(note_name(n) for n in notes)
            if strum:
                detail += f"  strum {strum} ms"
            detail += f"  gate {gate_ms} ms"
        else:
            notes = (root,)
            render(preset, notes, seconds, src, poly=False)
            mode = "single"
            detail = note_name(root)
        raw = read_pcm(src)
        seg = trim_and_shape(raw, xf, last=(idx == len(FEELS) - 1))
        cuesec = len(raw) / 2 / FS
        if idx == 0:
            starts.append(0.0)
            out = seg
        else:
            starts.append((len(out) // 2 - xf) / FS)
            # Equal-power crossfade: both segments already carry their own
            # sin/cos edge fades, so the overlap is a straight float sum.
            base = len(out) - xf * 2
            for i in range(xf * 2):
                out[base + i] += seg[i]
            out.extend(seg[xf * 2:])
        timeline.append((feel, name, preset, seconds, mode, detail, starts[-1]))

    peak, rms = float_stats(out)
    safety = 10.0 ** (SAFETY_CEIL_DB / 20.0)
    if peak > safety:
        g = safety / peak
        for i in range(len(out)):
            out[i] *= g
        peak, rms = float_stats(out)

    pcm = to_i16(out)
    dst = OUT / "celluloid86-16-feels-reel.wav"
    write_wav(dst, pcm)
    total = len(pcm) / 2 / FS
    # Guard stats from the actual 16-bit output.
    out_peak, out_rms = stats(pcm)
    clipped = sum(1 for s in pcm if s >= 32767 or s <= -32767)
    print(f"  {dst.name}: {total:.2f}s  {dst.stat().st_size} bytes  "
          f"peak {db(out_peak):.2f} dBFS  rms {db(out_rms):.2f} dBFS  clipped {clipped}")
    print("  reel timeline:")
    for feel, name, preset, seconds, mode, detail, start in timeline:
        print(f"    {fmt_time(start)}  {feel:<10s} {preset:04d}  {name:<20s}  "
              f"({seconds:.1f}s, {mode})  {detail}")
    return 0


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    single = os.environ.get("CELLULOID_REEL_SINGLE", "").strip().lower() in ("1", "true", "yes", "on")
    for arg in args:
        if arg in ("-h", "--help"):
            print(USAGE, end="")
            return 0
        if arg in ("--single-note", "--no-chords"):
            single = True
        else:
            sys.stderr.write(f"unknown option: {arg}\n\n{USAGE}")
            return 2

    if not BIN.exists():
        sys.exit(f"missing {BIN}; run `make` first")

    notes_ok, strum_ok = (False, False) if single else probe_polyphony()
    poly = notes_ok
    if poly:
        mode_line = "polyphonic voicings (--notes" + (" + --strum-ms" if strum_ok else "") + ")"
    else:
        mode_line = "single-note fallback" + (" (forced)" if single else " (binary has no --notes)")
    print(f"Rendering demo reel from {BIN} — {mode_line} ...")

    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="celluloid_reel_") as td:
        tmp = Path(td)
        build_reel(tmp, poly, strum_ok)
        print("Rendering raw feature cues (no post-processing) ...")
        for fname, label, preset, note, seconds in FEATURES:
            dst = OUT / fname
            render(preset, (note,), seconds, dst, poly=False)
            raw = read_pcm(dst)
            peak, rms = stats(raw)
            print(f"  {fname:24s} {len(raw) / 2 / FS:5.2f}s  {dst.stat().st_size:>8d} B  "
                  f"peak {db(peak):6.2f} dBFS  rms {db(rms):6.2f} dBFS  [{label}]")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

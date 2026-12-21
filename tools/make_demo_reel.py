#!/usr/bin/env python3
"""Build the documentation audio assets from the real assembly renderer.

Outputs (docs/audio/):
  celluloid86-16-feels-reel.wav  one cue per feel, tail-overlapped crossfades
  01-amber-aperture.wav          raw single-note render, no post-processing
  02-winter-requiem.wav          raw single-note render, no post-processing
  03-gilded-symphony.wav         raw single-note render, no post-processing

The reel tours the 16 feels with one showcase cue each.  When the CLI supports
polyphonic rendering (`--notes LIST` and `--strum-ms MS`, detected from
`--help`), every cue is rendered with a musical voicing; otherwise the script
falls back to the cue's original single root note with `--note`.  Use
`--single-note` / `--no-chords` (or `CELLULOID_REEL_SINGLE=1`) to force the
single-note path, e.g. for comparison.

The reel only uses Python's standard library.  Each cue is rendered by
`build/celluloid86 --render`; the reel then applies an active-RMS loudness
trim (excluding pre/post silence, capped below the per-cue ceiling), smooth
tail-only cosine fades that preserve every incoming cue's attack transient,
a 4x windowed-sinc true-peak safety scale (-1.0 dBTP), and deterministic
seeded +/-1 LSB TPDF dither before unbiased 16-bit PCM conversion.
The three feature cues are always raw single-note `--render` output with no
post-processing.
"""
from __future__ import annotations

import array
import math
import os
import random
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
# Cue names match the runtime `build/celluloid86 --list` output verbatim.
# Voicings match each feel's emotional colour (minor/tritone/maj7/open-5th).
# Post-gate tails leave 2.4-5.2 s so the 48 kHz FDN concert-hall reverb blooms.
FEELS = [
    ("AWE",        "Amber Aperture",     0,    60, (48, 55, 60, 64, 67, 72),     40, 4200, 7.2),
    ("DREAD",      "Hidden Horizon",     373,  55, (43, 49, 55, 58),             30, 3600, 6.2),
    ("GRIEF",      "Winter Requiem",     741,  52, (40, 47, 52, 55, 59),         35, 4000, 6.8),
    ("TENDERNESS", "Gentle Bloom",       768,  64, (52, 56, 59, 64, 68),         45, 3600, 6.2),
    ("NOSTALGIA",  "Long Prism",         1066, 57, (45, 52, 57, 61, 64),         30, 3700, 6.2),
    ("HOPE",       "Gilded Pulse",       1315, 67, (60, 64, 67, 72, 76, 79),     75, 4200, 7.2),
    ("HEROISM",    "First Passage",      1578, 52, (40, 47, 52, 59, 64),         35, 4000, 6.8),
    ("SUSPENSE",   "Restless Current",   2027, 55, (43, 55, 61),                 25, 3400, 5.8),
    ("ROMANCE",    "Velvet Fragment",    2133, 57, (45, 52, 57, 61, 64, 69),     40, 3800, 6.4),
    ("MYSTERY",    "Iron Lullaby",       2389, 55, (43, 50, 54, 58, 62),         35, 3800, 6.4),
    ("SOLITUDE",   "Gentle Aperture",    2560, 60, (48, 55, 60, 62),            200, 3600, 6.8),
    ("FURY",       "Broken Pulse",       2937, 45, (40, 45, 52, 57, 60, 64),     15, 4200, 6.8),
    ("REVERIE",    "Glass Archive",      3301, 60, (48, 55, 60, 64, 67, 74),     55, 4000, 6.8),
    ("MIRTH",      "Sacred Bloom",       3328, 67, (55, 60, 64, 67, 71, 76),     70, 3100, 5.6),
    ("REVERENCE",  "Velvet Keeper",      3669, 48, (36, 43, 48, 52, 55, 60),     45, 4400, 7.8),
    ("TRIUMPH",    "Burnished Nocturne", 4095, 60, (36, 48, 55, 60, 64, 67, 72), 12, 3800, 9.0),
]

FEATURES = [
    ("01-amber-aperture.wav",  "AWE / 0000 Amber Aperture",          0,    60, 8.5),
    ("02-winter-requiem.wav",  "GRIEF / 0741 Winter Requiem",        741,  55, 9.0),
    ("03-gilded-symphony.wav", "TRIUMPH / 4095 Burnished Nocturne",  4095, 60, 10.0),
]

FS = 48000
OVERLAP_S = 0.65         # overlap incoming intact attack onto outgoing fading tail
FADE_OUT_S = 1.15        # outgoing cue cosine tail taper
FINAL_FADE_S = 1.40      # single smooth final-cue fade-out (never doubled)
FADE_IN_S = 0.004        # 4 ms anti-click onset taper (preserves hammer/pluck attacks)
ACTIVE_GATE_DB = -45.0   # ignore pre/post silence when computing per-cue active RMS
TARGET_RMS_DB = -20.0    # active-RMS target across feels
PEAK_CEIL_DB = -1.8      # per-cue ceiling after RMS trim
SAFETY_CEIL_DB = -1.0    # final 4x true-peak ceiling (dBTP)
GAIN_MIN_DB = -10.0
GAIN_MAX_DB = 10.0
DITHER_SEED = 8603       # deterministic seeded TPDF dither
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


def active_stats(samples) -> tuple[float, float]:
    """Peak and gated active RMS (frames above ACTIVE_GATE_DB) of S16 stereo."""
    thresh = (10.0 ** (ACTIVE_GATE_DB / 20.0)) * 32768.0
    peak = 0.0
    energy = 0.0
    count = 0
    for i in range(0, len(samples), 2):
        l = float(samples[i])
        r = float(samples[i + 1])
        m = max(abs(l), abs(r))
        if m > peak:
            peak = m
        if m >= thresh:
            energy += l * l + r * r
            count += 2
    if count == 0:
        return peak / 32768.0, 0.0
    return peak / 32768.0, math.sqrt(energy / count) / 32768.0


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


def _bessel_i0(x: float) -> float:
    s = 1.0
    term = 1.0
    hx2 = (x * 0.5) ** 2
    for k in range(1, 20):
        term *= hx2 / (k * k)
        s += term
        if term < 1e-12 * s:
            break
    return s


def _make_4x_sinc_phases(half_taps: int = 8, beta: float = 6.5) -> list[list[float]]:
    """Return 3 fractional-phase Kaiser-windowed sinc kernels (0.25, 0.50, 0.75)."""
    i0_beta = _bessel_i0(beta)
    phases = []
    for p in (0.25, 0.50, 0.75):
        coeffs = []
        total = 0.0
        for k in range(-half_taps + 1, half_taps + 1):
            t = k - p
            sinc = 1.0 if abs(t) < 1e-12 else math.sin(math.pi * t) / (math.pi * t)
            u = t / half_taps
            w = 0.0 if abs(u) >= 1.0 else _bessel_i0(beta * math.sqrt(1.0 - u * u)) / i0_beta
            c = sinc * w
            coeffs.append(c)
            total += c
        phases.append([c / total for c in coeffs])
    return phases


def true_peak_4x(samples: array.array) -> float:
    """Fast 4x oversampled true-peak estimator around loud candidate frames.

    Evaluates a 16-tap Kaiser-windowed sinc at 0.25/0.50/0.75 sample offsets
    around every sample exceeding 55% of sample peak, catching intersample
    overshoots in milliseconds using only the Python standard library.
    """
    sample_peak = 0.0
    for x in samples:
        a = abs(x)
        if a > sample_peak:
            sample_peak = a
    if sample_peak <= 1e-9:
        return 0.0

    # Prefer wav_common.true_peak_dbtp check semantics while staying standalone.
    half = 8
    phases = _make_4x_sinc_phases(half_taps=half, beta=6.5)
    cand_thresh = sample_peak * 0.55
    n_frames = len(samples) // 2
    tp = sample_peak
    for ch in (0, 1):
        for f in range(n_frames):
            cur = abs(samples[f * 2 + ch])
            if cur < cand_thresh:
                continue
            for coeffs in phases:
                acc = 0.0
                for j, c in enumerate(coeffs):
                    idx = f + (j - half + 1)
                    if 0 <= idx < n_frames:
                        acc += samples[idx * 2 + ch] * c
                a = abs(acc)
                if a > tp:
                    tp = a
    return tp


def trim_and_shape(raw: array.array, fade_out_frames: int, last: bool) -> array.array:
    """Active-RMS loudness trim, 4 ms onset anti-click, and single tail fade.

    Returns float stereo samples (L, R interleaved).  Unlike a long fade-in
    that swallows hammer/pluck/brass transients, every cue enters at full
    clarity behind a 4 ms half-sine anti-click taper while the previous cue's
    tail decays underneath it.
    """
    peak, act_rms = active_stats(raw)
    if act_rms <= 1e-9:
        _, act_rms = stats(raw)
    gain_db = TARGET_RMS_DB - db(act_rms)
    gain_db = max(GAIN_MIN_DB, min(GAIN_MAX_DB, gain_db))
    gain_db = min(gain_db, PEAK_CEIL_DB - db(peak))
    gain = (10.0 ** (gain_db / 20.0)) / 32768.0

    n_frames = len(raw) // 2
    fi = min(int(round(FADE_IN_S * FS)), n_frames // 10)
    fo = min(fade_out_frames, n_frames // 2)
    out = array.array("f", [0.0]) * len(raw)
    half_pi = math.pi / 2.0

    for f in range(n_frames):
        env = 1.0
        if fi > 0 and f < fi:
            env *= math.sin(half_pi * f / fi)
        if fo > 0 and f >= n_frames - fo:
            # Single cosine fade-out on every cue (no doubled tail taper on last cue).
            env *= math.cos(half_pi * (f - (n_frames - fo)) / fo)
        g = gain * env
        i = f * 2
        out[i] = raw[i] * g
        out[i + 1] = raw[i + 1] * g
    return out


def to_i16_tpdf(samples: array.array, seed: int = DITHER_SEED) -> array.array:
    """Convert normalized float stereo to S16 with deterministic +/-1 LSB TPDF dither."""
    rng = random.Random(seed)
    out = array.array("h", [0]) * len(samples)
    rnd = rng.random
    for i, x in enumerate(samples):
        dither = rnd() - rnd()  # triangular PDF in [-1, +1] LSB
        v = int(round(x * 32767.0 + dither))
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
    overlap = int(round(OVERLAP_S * FS))
    fade_out = int(round(FADE_OUT_S * FS))
    final_fade = int(round(FINAL_FADE_S * FS))
    out = array.array("f")
    starts = []
    timeline = []
    for idx, (feel, name, preset, root, voicing, strum_ms, gate_ms, seconds) in enumerate(FEELS):
        src = tmp / f"cue_{idx:02d}.wav"
        is_last = idx == len(FEELS) - 1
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
        seg = trim_and_shape(raw, final_fade if is_last else fade_out, last=is_last)
        if idx == 0:
            starts.append(0.0)
            out = seg
        else:
            ov = min(overlap, len(out) // 2, len(seg) // 2)
            starts.append((len(out) // 2 - ov) / FS)
            base = len(out) - ov * 2
            for i in range(ov * 2):
                out[base + i] += seg[i]
            out.extend(seg[ov * 2:])
        timeline.append((feel, name, preset, seconds, mode, detail, starts[-1]))

    tp = true_peak_4x(out)
    safety = 10.0 ** (SAFETY_CEIL_DB / 20.0)
    if tp > safety:
        g = safety / tp
        for i in range(len(out)):
            out[i] *= g
        tp = true_peak_4x(out)

    pcm = to_i16_tpdf(out)
    dst = OUT / "celluloid86-16-feels-reel.wav"
    write_wav(dst, pcm)
    total = len(pcm) / 2 / FS
    out_peak, out_rms = stats(pcm)
    clipped = sum(1 for s in pcm if s >= 32767 or s <= -32768)
    print(f"  {dst.name}: {total:.2f}s  {dst.stat().st_size} bytes  "
          f"peak {db(out_peak):.2f} dBFS  tp {db(tp):.2f} dBTP  "
          f"rms {db(out_rms):.2f} dBFS  clipped {clipped}")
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

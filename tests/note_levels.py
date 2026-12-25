#!/usr/bin/env python3
"""No note may drop out or jump out: compare the first 0.6 s of every note with its neighbours.
Usage: note_levels.py [BIN] [--all]   Default: every instrument x feel (256 cues). --all: all 4096 (~8 min)."""
import os, subprocess, sys, tempfile
from array import array
from concurrent.futures import ProcessPoolExecutor
from math import log10
from operator import mul
from statistics import median

args = [a for a in sys.argv[1:] if a != "--all"]
BIN = os.path.abspath(args[0] if args else "build/celluloid86")
NOTES = list(range(21, 109, 3))
LO, HI = 36, 96         # C2..C7: strict limits; outside, a note only has to be there
BASS = (4, 13)          # bass textures naturally fade out at the top of the keyboard


def levels(preset):
    out = []
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "n.wav")
        for note in NOTES:
            subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note),
                            "--duration", "0.6", "--gate-ms", "550"], check=True, stdout=subprocess.DEVNULL)
            with open(path, "rb") as f:
                x = array("h", f.read()[44:])
            out.append(10 * log10(sum(map(mul, x, x)) / len(x) / 32768 ** 2 + 1e-12))
    return out


def faults(preset, z):
    mid = [k for k, n in enumerate(NOTES) if LO <= n <= HI]
    own = median(z[k] for k in mid)
    for k, note in enumerate(NOTES):
        if preset % 16 in BASS and note > 84:
            continue
        near = z[k] - median(z[max(0, k - 3):k] + z[k + 1:k + 4])
        if k not in mid:
            if z[k] < -60:
                yield f"note {note} is silent ({z[k]:.0f} dBFS)"
        elif abs(near) > 9:
            yield f"note {note} is {near:+.0f} dB against its neighbours"
        elif z[k] < own - 15:
            yield f"note {note} is {z[k] - own:.0f} dB against the cue's middle note"


if __name__ == "__main__":
    # Slot 5c mod 16 gives each feel another slot, so waves and filters vary across the sample.
    cues = range(4096) if "--all" in sys.argv else [c * 256 + c * 5 % 16 * 16 + t for c in range(16) for t in range(16)]
    # A check that cannot fail proves nothing: a 20 dB hole and a 20 dB jump must be caught.
    for step in (-20, 20):
        z = [-18.0] * len(NOTES)
        z[15] += step
        assert list(faults(0, z)), "self-test"
    with ProcessPoolExecutor() as pool:
        bad = {p: f for p, z in zip(cues, pool.map(levels, cues, chunksize=4)) if (f := list(faults(p, z)))}
    for p, f in list(bad.items())[:20]:
        print(f"FAIL  cue {p}: {'; '.join(f[:3])}")
    print(f"SUMMARY  note levels: {len(cues)} cues x {len(NOTES)} notes, {len(bad)} cues with faults")
    sys.exit(bool(bad))

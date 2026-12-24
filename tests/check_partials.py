#!/usr/bin/env python3
"""Low piano/harp notes must keep audible upper partials (up to 32 are synthesized)."""
import math, os, subprocess, sys, tempfile, wave
from array import array

BIN = sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86"
NOTE, F0, N = 36, 65.406, 16384


def peak_db(x, freq):
    """Strongest Goertzel bin within +-0.4 partial spacing (partials are stretched)."""
    best = 1e-12
    k = int((freq - 0.4 * F0) * N / 48000)
    while k * 48000 / N < freq + 0.4 * F0:
        c, a, b = 2 * math.cos(2 * math.pi * k / N), 0.0, 0.0
        for v in x:
            a, b = v + c * a - b, a
        best = max(best, a * a + b * b - c * a * b)
        k += 1
    return 10 * math.log10(best)


ok = True
with tempfile.TemporaryDirectory() as d:
    for preset, name in ((0, "piano"), (7, "harp")):
        path = os.path.join(d, "x.wav")
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(NOTE),
                        "--duration", "1"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][2400:2400 + N]
        x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
        ref = max(peak_db(x, F0 * n) for n in (1, 2))
        hi = max(peak_db(x, F0 * n) for n in (10, 11, 12)) - ref
        top = max(peak_db(x, F0 * n) for n in (17, 18, 19)) - ref
        good = hi > -32 and top > -45
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  {name} C2: partials 10-12 {hi:.1f} dB, 17-19 {top:.1f} dB")
sys.exit(not ok)

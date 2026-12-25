#!/usr/bin/env python3
"""Low piano/harp notes must keep audible upper partials (up to 56 are synthesized)
every partial must decay, and the choir's sung 'ah' must have a real vowel's shape."""
import math, os, subprocess, sys, tempfile, wave
from array import array

BIN = sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86"
NOTE, F0, N = 36, 65.406, 16384


def peak_db(x, freq, F0=F0):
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
    # A held high piano note must die away, never grow.
    subprocess.run([BIN, "--render", path, "--preset", "800", "--note", "84", "--duration", "4"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2]
    early, late = (sum(v * v for v in pcm[a:a + 9600]) for a in (4800, 115200))
    good = late * 30 < early
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  piano C6 decays: {10 * math.log10(late / early):.1f} dB in 2.3 s")
    # Recorded C4 'ah': H4 (~1050 Hz) well above H1, then a valley near H8-H9 below the ~3 kHz singer's formant.
    subprocess.run([BIN, "--render", path, "--preset", "3590", "--note", "60", "--duration", "3"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][72000:72000 + N]
    x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
    h = [peak_db(x, 261.63 * n, 261.63) for n in range(1, 10)]
    sung = max(peak_db(x, 261.63 * n, 261.63) for n in (11, 12, 13))
    good = h[0] < h[3] - 5 and max(h[7:9]) < min(sung - 3, h[3] - 20)
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir 'ah' C4: H1 {h[0] - h[3]:.1f}, H2 {h[1] - h[3]:.1f}, H8-H9 {max(h[7:9]) - h[3]:.1f}, H11-H13 {sung - h[3]:.1f} dB from H4")
    # No high choir note may drop out: 'oo' and 'oh' formants used to cancel around D6.
    def rms_db(preset, note):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note),
                        "--velocity", "100", "--duration", "1.8"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))
        return 10 * math.log10(sum(v * v for v in pcm) / len(pcm) / 32768 ** 2 + 1e-12)
    for preset in (262, 998):
        level = {n: rms_db(preset, n) for n in (78, 84, 86, 88, 92)}
        dip = min(level[78], level[92]) - min(level.values())
        good = dip < 6
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  choir cue {preset}: quietest note 78-92 is {dip:.1f} dB below its neighbours")
    # A small metal bell keeps ringing: the strike note outlives the click by seconds.
    subprocess.run([BIN, "--render", path, "--preset", "19", "--note", "84", "--duration", "3"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2]
    early, late = (sum(v * v for v in pcm[a:a + 4800]) for a in (12000, 96000))
    drop = 10 * math.log10(late / early)
    good = drop > -21
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  bell C6 rings on: {drop:.1f} dB from 0.25 to 2 s")
    # ... and is close to a pure tone: no strong octave partial.
    x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[4800:4800 + N])]
    h2 = peak_db(x, 1046.5 * 2) - peak_db(x, 1046.5)
    good = h2 < -12
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  bell C6: octave partial {h2:.1f} dB")
    # Horns and trumpets at C4 still carry partial 9.
    subprocess.run([BIN, "--render", path, "--preset", "5", "--note", "60", "--velocity", "120", "--duration", "2"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][48000:48000 + N]
    x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
    h9 = peak_db(x, 261.63 * 9) - max(peak_db(x, 261.63 * n) for n in (1, 2, 3))
    good = h9 > -22
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  brass C4: partial 9 {h9:.1f} dB")
sys.exit(not ok)

#!/usr/bin/env python3
"""Low piano/harp notes must keep audible upper partials (up to 56 are synthesized)
every partial must decay, and the choir's sung 'ah' must have a real vowel's shape."""
import cmath, math, os, struct, subprocess, sys, tempfile, wave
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
    # Mean partial levels over a held note: singers and pipes drift apart, and the
    # room colours each ear differently, so neither one window nor one channel says enough.
    def held(preset, note):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note),
                        "--duration", "5", "--gate-ms", "5000"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))
        f0, windows = 440 * 2 ** ((note - 69) / 12), []
        for start in range(48000, 192000, 24000):
            for ear in (0, 1):
                x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[2 * start + ear:2 * (start + N):2])]
                windows.append([peak_db(x, f0 * n, f0) for n in range(1, 14)])
        return [10 * math.log10(sum(10 ** (v / 10) for v in col) / len(col)) for col in zip(*windows)]
    # Recorded C4 'ah': H4 (~1050 Hz) well above H1, then a valley near H8-H9 below the ~3 kHz singer's formant.
    h = held(3590, 60)
    sung = max(h[10:13])
    good = h[0] < h[3] - 5 and max(h[7:9]) < min(sung - 3, h[3] - 20)
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir 'ah' C4: H1 {h[0] - h[3]:.1f}, H2 {h[1] - h[3]:.1f}, H8-H9 {max(h[7:9]) - h[3]:.1f}, H11-H13 {sung - h[3]:.1f} dB from H4")
    # A hum has closed lips: recorded at C#4 its H2 is 33 dB and its H3 43 dB below H1.
    h = held(582, 61)
    good = h[1] < h[0] - 19 and h[2] < h[0] - 31
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir hum C#4: H2 {h[1] - h[0]:.1f}, H3 {h[2] - h[0]:.1f} dB from H1")
    # Men hum low notes in chest voice, with energy up to 3 kHz (recorded C3 partials 9 to 12 lie 34 to 38 dB below
    # the loudest on average, one man 19 to 34 dB); a G3 hum is purer.
    lo, g3 = held(550, 48), held(550, 55)
    lo, g3 = max(lo[8:12]) - max(lo), max(g3[8:12]) - max(g3)
    good = -35 < lo < -8 and g3 < lo - 6
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir hum: loudest of H9-H12 at C3 {lo:.1f}, G3 {g3:.1f} dB from the loudest partial")
    # Recorded C4 'oo': H2 is 16 dB and H3 26 dB below H1. Hushed cues hold it instead of gliding to 'oh'.
    h = held(406, 60)
    good = h[1] < h[0] - 8 and h[2] < h[0] - 20
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir 'oo' C4: H2 {h[1] - h[0]:.1f}, H3 {h[2] - h[0]:.1f} dB from H1")
    # Harp strings are plucked nearer the middle than a guitar's: recorded H4 at C4 is 22 dB below H1.
    # The long bass strings are plucked nearer the end: at C3 H4 is 12 dB below the loudest partial.
    # The short ones are plucked near the middle, which mutes the octave: recorded H2 at C6 is 21 dB below H1.
    h4 = {}
    for note in (48, 60, 84):
        subprocess.run([BIN, "--render", path, "--preset", "7", "--note", str(note), "--duration", "1"],
                       check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][2400:2400 + N]
        x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
        f = 440 * 2 ** ((note - 69) / 12)
        h = [peak_db(x, f * n, f) for n in range(1, 5)]
        h4[note] = h[1 if note == 84 else 3] - max(h)
    good = h4[48] > -16 and h4[60] < -15 and h4[84] < -6
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  harp: H4 at C3 {h4[48]:.1f}, at C4 {h4[60]:.1f}, H2 at C6 {h4[84]:.1f} dB from the loudest partial")
    # Singers slide into a note from below (recorded 'oo': about 30 cents flat at 0.1 s, settled by 0.6 s).
    def cents(preset, at, note=67):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note), "--duration", "2",
                        "--gate-ms", "2000"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2]
        x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[at:at + N])]
        f = 440 * 2 ** ((note - 69) / 12)
        def power(c):
            k, a, b = 2 * math.cos(2 * math.pi * f * 2 ** (c / 1200) / 48000), 0.0, 0.0
            for v in x:
                a, b = v + k * a - b, a
            return a * a + b * b - k * a * b
        return max(range(-80, 61, 4), key=power)
    flat = sum(cents(c, 2400) - cents(c, 48000) for c in (6, 278, 2054, 3846)) / 4
    good = -50 < flat < -5
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir G4 starts {flat:.0f} cents from where it settles")
    # Organ: a soft flute's even partials lie far below its fundamental; in a full chorus the octaves
    # (H2, H4) stand level with it and the odd partials stay well under.
    # Only a big registration draws the mixture, which gives a low C2 its pipes at H12 and H16.
    soft, big = held(521, 60), held(2825, 60)
    good = soft[1] < soft[0] - 30 and soft[3] < soft[0] - 20 and min(big[1], big[3]) > big[0] - 12 and big[2] < big[0] - 8 and big[4] < big[0] - 16
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  organ C4: soft H2 {soft[1] - soft[0]:.1f}, H4 {soft[3] - soft[0]:.1f}, big H2-H5 {' '.join(f'{v - big[0]:.1f}' for v in big[1:5])} dB from H1")
    soft, big = held(521, 36), held(2825, 36)
    good = big[11] > big[0] - 18 and soft[11] < soft[0] - 35
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  organ mixture C2: H12 big {big[11] - big[0]:.1f}, soft {soft[11] - soft[0]:.1f} dB from H1")
    # Pipes breathe: wind is heard between the partials (recorded organs: 35 to 50 dB below the tone in every octave).
    subprocess.run([BIN, "--render", path, "--preset", "2601", "--note", "72", "--duration", "2", "--gate-ms", "2000"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][48000:48000 + N]
    x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
    wind = sum(peak_db(x, 523.25 * k) for k in (1.4, 1.6, 2.4, 2.6)) / 4 - peak_db(x, 523.25)
    good = -70 < wind < -40
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  organ C5: wind between the partials {wind:.1f} dB")
    # No high choir note may drop out: 'oo' and 'oh' formants used to cancel around D6.
    def rms_db(preset, note):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note),
                        "--velocity", "100", "--duration", "1.8"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))
        return 10 * math.log10(sum(v * v for v in pcm) / len(pcm) / 32768 ** 2 + 1e-12)
    # A hushed 'oo' must not be louder than an open 'ah' once both have swelled in.
    def sustain_db(preset, note=60):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note), "--velocity", "100",
                        "--duration", "3", "--gate-ms", "3000"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[96000:]
        return 10 * math.log10(sum(v * v for v in pcm) / len(pcm) / 32768 ** 2)
    oo, ah = (sum(map(sustain_db, cues)) / 3 for cues in ((278, 1846, 1910), (6, 2054, 3846)))
    # ... nor swell on the notes whose partials meet its narrow first formant (C4, E4).
    line = [sustain_db(278, note) for note in (51, 55, 60, 64, 68)]
    good = oo < ah + 1 and max(line) - min(line) < 4
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  choir C4: held 'oo' cues {oo:.1f} dB, 'ah' cues {ah:.1f} dB; 'oo' notes D#3 to G#4 within {max(line) - min(line):.1f} dB")
    # Singers open the jaw as notes climb: hum and 'oo' to 'ee' cues must not fade where the pitch passes F1 (F4 to A#4).
    for preset in (550, 2470):
        near, mid = [sustain_db(preset, n) for n in (62, 72)], [sustain_db(preset, n) for n in (67, 69)]
        good = min(mid) > sum(near) / 2 - 3.5
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  choir cue {preset}: quieter of G4 and A4 is {min(mid) - sum(near) / 2:+.1f} dB from D4 and C5")
    for preset in (262, 998):
        level = {n: rms_db(preset, n) for n in (78, 81, 84, 86, 88, 92)}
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
    # The highest bells keep a metallic click near 5.5x the strike note.
    subprocess.run([BIN, "--render", path, "--preset", "19", "--note", "96", "--duration", "1"],
                   check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][2400:2400 + N]
    x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm)]
    clk = peak_db(x, 2093 * 5.48) - peak_db(x, 2093)
    good = clk > -30
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  bell C7: click {clk:.1f} dB")
    # Recorded at C4, a horn's first partials lead and partial 9 is 17 to 26 dB down.
    # A trumpet's fundamental is weak (21 dB below its loudest partial) and partials 4 to 6 lead.
    def brass(preset):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", "60", "--velocity", "120", "--duration", "4", "--gate-ms", "4000"],
                       check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2]
        # A held note is alive: one partial moves by 10 dB within it, so average over the note.
        avg = [0.0] * 9
        for start in range(36000, 160000, 24000):
            x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[start:start + N])]
            avg = [a + 10 ** (peak_db(x, 261.63 * n) / 10) for n, a in enumerate(avg, 1)]
        return [10 * math.log10(a) for a in avg]
    h, t = brass(5), brass(1541)
    good = max(h) == max(h[:3]) and h[8] - max(h) > -30
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  horn C4: partial 9 {h[8] - max(h):.1f} dB, loudest partial {h.index(max(h)) + 1}")
    good = max(t) == max(t[3:6]) and t[0] - max(t) < -10 and t[8] - max(t) > -22
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  trumpet C4: fundamental {t[0] - max(t):.1f}, partial 9 {t[8] - max(t):.1f} dB, loudest partial {t.index(max(t)) + 1}")
    # Recorded pizzicato C4: 27 dB down after half a second, partial 4 31 dB below the fundamental.
    # Plucked bass G2: strong octave (-8 dB), nothing an octave below the string.
    def pluck(preset, note, velocity=120):
        subprocess.run([BIN, "--render", path, "--preset", str(preset), "--note", str(note), "--velocity", str(velocity),
                        "--gate-ms", "3000", "--duration", "3"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2]
        x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[2400:2400 + N])]
        f = 440 * 2 ** ((note - 69) / 12)
        start, later = (sum(v * v for v in pcm[a:a + 2880]) + 1 for a in (960, 24960))
        return 10 * math.log10(later / start), {k: peak_db(x, f * k) - peak_db(x, f) for k in (0.5, 2, 2.5, 4)}
    # Three recorded glockenspiels near G6 ring almost pure: no hum an octave below, partials up to 4 far down.
    drop, h = pluck(3, 91)
    good = h[0.5] < -35
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  bell G6: hum {h[0.5]:.1f} dB")
    # Recorded violin, viola and cello: bow noise fills the gaps between the partials.
    drop, h = pluck(289, 72)
    good = h[2.5] > -62
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  strings C5: bow noise {h[2.5]:.1f} dB")
    # Recorded trumpets and horns are dark until they are blown hard; bowed strings hardly change.
    soft, loud = ([pluck(p, 60, v)[1][4] for p in (1541, 5, 289)] for v in (30, 120))
    gain = [b - a for a, b in zip(soft, loud)]
    good = gain[0] > 10 and gain[1] > 10 and gain[2] < 8
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  soft to loud, partial 4: trumpet {gain[0]:+.1f}, horn {gain[1]:+.1f}, strings {gain[2]:+.1f} dB")
    # A cello's C2 string hardly radiates its fundamental.
    drop, h = pluck(289, 36)
    good = h[2] > 8
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  strings C2: partial 2 {h[2]:+.1f} dB")
    # Strings lose their first energy fast and their last slowly, so partial 6 of a low note still sounds after two seconds.
    # A bass body is too small for its lowest notes: partial 2 leads on G1.
    ring = []
    for preset, note in ((0, 36), (7, 48)):
        pluck(preset, note)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2]
        f = 440 * 2 ** ((note - 69) / 12) * 6
        early, late = (peak_db([v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[t:t + N])], f) for t in (2400, 100800))
        ring.append(late - early)
    drop, h = pluck(3357, 31)
    good = ring[0] > -13 and ring[1] > -33 and h[2] > 0
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  low strings ring: partial 6 {ring[0]:.1f} dB on piano C2, {ring[1]:.1f} dB on harp C3; bass G1 partial 2 {h[2]:+.1f} dB")
    # Breath noise gets weaker with frequency (three recorded flutes): little of it is left above 10 kHz.
    pluck(8, 84, 30)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][24000:72000]
    air = 10 * math.log10(sum((x - 2 * y + z) ** 2 for x, y, z in zip(pcm, pcm[1:], pcm[2:])) / sum(v * v for v in pcm))
    good = air < -27
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  soft flute C6: breath hiss {air:.1f} dB")
    # Air and bow noise, heard halfway between partials, as in recorded trumpets, horns and bowed strings.
    for name, preset, key, velocity, top, floor in (("trumpet G4", 7 * 256 + 5, 67, 120, 4000, -72), ("horn C5", 8 * 256 + 5, 72, 120, 2000, -87),
                                                 ("soft strings C5", 257, 72, 30, 4000, -72)):
        pluck(preset, key, velocity)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][24000:48000]
        window = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / len(pcm))) for i, v in enumerate(pcm)]
        f0 = 440 * 2 ** ((key - 69) / 12)
        gaps = [(k + part) * f0 for k in range(1, 20) for part in (0.4, 0.45, 0.5, 0.55, 0.6) if 1000 < (k + 0.5) * f0 < top]
        power = sum(abs(sum(v * cmath.exp(-2j * math.pi * f / 48000 * i) for i, v in enumerate(window))) ** 2 for f in gaps) / len(gaps)
        noise = 10 * math.log10(power / sum(v * v for v in window) / len(window))
        good = noise > floor
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  {name}: noise between partials {noise:.1f} dB")
    # Imported songs: oboe (GM 68) has a strong octave, clarinet (71) a weak one and a strong partial 3; both speak at once.
    for prog, key, name in ((68, 67, "oboe"), (71, 60, "clarinet")):
        t = bytes([0, 0xC0, prog, 0, 0x90, key, 90, 0x8f, 0, 0x80, key, 0, 0, 0xff, 0x2f, 0])
        mid = os.path.join(d, "r.mid")
        with open(mid, "wb") as f:
            f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
        subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2]
        x = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / N)) for i, v in enumerate(pcm[24000:24000 + N])]
        f0 = 440 * 2 ** ((key - 69) / 12)
        h = [peak_db(x, f0 * n, f0) - peak_db(x, f0, f0) for n in (2, 3)]
        lv = [sum(v * v for v in pcm[i:i + 480]) for i in range(0, 24000, 480)]
        quick = lv[5] > 0.25 * max(lv)
        good = quick and (h[0] > -8 if prog == 68 else h[0] < -18 and h[1] > -20)
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  {name}: partial 2 {h[0]:.1f}, partial 3 {h[1]:.1f} dB, quick start {quick}")
    # Recorded marimbas (GM 12) lose 20 dB in about 40 ms (slowest 200 ms); our bell voice alone rang for about a second.
    t = bytes([0, 0xC0, 12, 0, 0x90, 72, 90, 0x8f, 0, 0x80, 72, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2]
    lv = [10 * math.log10(sum(v * v for v in pcm[i:i + 240]) + 1) for i in range(0, 48000, 48)]
    peak = max(range(len(lv) // 2), key=lv.__getitem__)
    ms = next((i for i in range(peak, len(lv)) if lv[i] < lv[peak] - 20), len(lv)) - peak
    good = ms < 200
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  marimba: 20 dB down after {ms} ms")
    # Recorded electric pianos (GM 4) are mostly fundamental; as a piano patch the upper partials stood far louder.
    t = bytes([0, 0xC0, 4, 0, 0x90, 60, 90, 0x8f, 0, 0x80, 60, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][2400:36000]
    def tone(f):
        return 20 * math.log10(abs(sum(v * cmath.exp(-2j * math.pi * f * i / 48000) for i, v in enumerate(pcm))) + 1)
    h = [max(tone(261.63 * k * (1 + d / 1000)) for d in range(-4, 5)) for k in (1, 6)]
    good = h[1] < h[0] - 37
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  electric piano: partial 6 {h[1] - h[0]:.1f} dB")
    # Recorded tubas (GM 58) fall away from the fundamental; as a brass patch partials 5 to 8 stood above it.
    t = bytes([0, 0xC0, 58, 0, 0x90, 41, 90, 0x8f, 0, 0x80, 41, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:48000]
    def band(f):
        return 20 * math.log10(max(abs(sum(v * cmath.exp(-2j * math.pi * f * (1 + d / 1000) * i / 48000) for i, v in enumerate(pcm))) for d in range(-6, 7, 2)) + 1)
    h1, h5 = band(87.31), band(87.31 * 5)
    good = h5 < h1 - 15
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  tuba: partial 5 {h5 - h1:.1f} dB")
    # Recorded accordions (GM 21) are rich in upper partials; as an organ patch this was almost a sine.
    t = bytes([0, 0xC0, 21, 0, 0x90, 60, 90, 0x8f, 0, 0x80, 60, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:48000]
    def peak(f):
        return 20 * math.log10(max(abs(sum(v * cmath.exp(-2j * math.pi * f * (1 + d / 1000) * i / 48000) for i, v in enumerate(pcm))) for d in range(-6, 7, 2)) + 1)
    h1, h2 = peak(261.63), peak(523.25)
    good = h2 > h1 - 12
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  accordion: partial 2 {h2 - h1:.1f} dB")
    # Recorded muted trumpets (GM 59) speak in about 40 ms; as the plain brass cue ours took over a quarter second.
    t = bytes([0, 0xC0, 59, 0, 0x90, 60, 90, 0x8f, 0, 0x80, 60, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][:96000]
    lv = [sum(v * v for v in pcm[i:i + 480]) for i in range(0, len(pcm) - 480, 240)]
    top = max(lv)
    ms = (next(i for i, v in enumerate(lv) if v > .8 * top) - next(i for i, v in enumerate(lv) if v > .01 * top)) * 5
    good = ms < 250
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  muted trumpet: up to level in {ms} ms")
    def near(f):
        return 20 * math.log10(max(abs(sum(v * cmath.exp(-2j * math.pi * f * (1 + d / 1000) * i / 48000) for i, v in enumerate(pcm[24000:72000:2] ))) for d in range(-6, 7, 2)) + 1)
    h1, h5 = near(261.63 * 2), near(261.63 * 10)  # every other sample: frequencies doubled
    good = h5 - h1 > -14
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  muted trumpet: partial 5 {h5 - h1:.1f} dB")
    # Recorded xylophones (GM 13) have nothing at partial 4; the plain bell voice put one there.
    t = bytes([0, 0xC0, 13, 0, 0x90, 72, 90, 0x8f, 0, 0x80, 72, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][480:24000]
    def top(f):
        return 20 * math.log10(max(abs(sum(v * cmath.exp(-2j * math.pi * f * (1 + d / 1000) * i / 48000) for i, v in enumerate(pcm))) for d in range(-8, 9)) + 1)
    h1, h4 = top(523.25), max(top(523.25 * m / 100) for m in range(384, 432, 2))
    good = h4 < h1 - 35
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  xylophone: partial 4 {h4 - h1:.1f} dB")
    # A synth lead (GM 80) plays melodies: a 0.3 beat note must sound, not sit 25 dB down in a slow swell.
    t = bytes([0, 0xC0, 80, 0, 0x90, 72, 90, 0x81, 0x10, 0x80, 72, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][:14400]
    db = 10 * math.log10(sum(v * v for v in pcm) / len(pcm) / 32768 ** 2 + 1e-12)
    good = db > -42
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  synth lead: short note at {db:.0f} dBFS")
    # A saxophone (GM 65) blown hard is much brighter than one played softly (recordings: centroid doubles).
    h2 = []
    for vel in (40, 120):
        t = bytes([0, 0xC0, 65, 0, 0x90, 58, vel, 0x8f, 0, 0x80, 58, 0, 0, 0xff, 0x2f, 0])
        with open(mid, "wb") as f:
            f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
        subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:48000]
        def at(f):
            return 20 * math.log10(max(abs(sum(v * cmath.exp(-2j * math.pi * f * (1 + d / 1000) * i / 48000) for i, v in enumerate(pcm))) for d in range(-6, 7, 2)) + 1)
        h2.append(at(233.08 * 3) - at(233.08))
    good = h2[1] > h2[0] + 8
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  saxophone: partial 3 rises {h2[1] - h2[0]:.1f} dB from soft to loud")
    # A flute played hard is only about 5 dB louder than played softly; ours was 15 dB.
    lv = []
    for vel in (40, 120):
        t = bytes([0, 0xC0, 73, 0, 0x90, 72, vel, 0x8f, 0, 0x80, 72, 0, 0, 0xff, 0x2f, 0])
        with open(mid, "wb") as f:
            f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
        subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:62400]
        lv.append(10 * math.log10(sum(v * v for v in pcm) + 1))
    good = lv[1] - lv[0] < 9
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  flute: {lv[1] - lv[0]:.1f} dB from soft to loud")
    # A trombone (GM 57) blown hard turns brassy: the upper partials climb far faster than the fundamental.
    r = []
    for vel in (90, 120):
        t = bytes([0, 0xC0, 57, 0, 0x90, 53, vel, 0x8f, 0, 0x80, 53, 0, 0, 0xff, 0x2f, 0])
        with open(mid, "wb") as f:
            f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
        subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
        with wave.open(path) as w:
            pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:38400]
        e = sum(v * v for v in pcm)
        d = sum((pcm[i] - pcm[i - 1]) ** 2 for i in range(1, len(pcm)))
        r.append(10 * math.log10(d / e))  # rises with brightness
    good = r[1] - r[0] > 1.5
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  trombone: {r[1] - r[0]:.1f} dB brighter at full force")
    # A contrabass (GM 43) is dark: recordings have a centroid under twice the note. Ours sat well above.
    t = bytes([0, 0xC0, 43, 0, 0x90, 55, 90, 0x8f, 0, 0x80, 55, 0, 0, 0xff, 0x2f, 0])
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
    subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
    with wave.open(path) as w:
        pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:38400]
    r = 10 * math.log10(sum((pcm[i] - pcm[i - 1]) ** 2 for i in range(1, len(pcm))) / sum(v * v for v in pcm))
    good = r < -21
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  contrabass: brightness {r:.1f} dB")
    # A violin (GM 40), an oboe (GM 68) and a harmonica (GM 22): bowed or blown hard the first two brighten.
    for name, prog, note in (("violin", 40, 62), ("oboe", 68, 62)):
        r = []
        for vel in (90, 127):
            t = bytes([0, 0xC0, prog, 0, 0x90, note, vel, 0x8f, 0, 0x80, note, 0, 0, 0xff, 0x2f, 0])
            with open(mid, "wb") as f:
                f.write(b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(t)) + t)
            subprocess.run([BIN, "--render", path, "--midi", mid, "--parts", "auto", "--preset", "517"], check=True, stdout=subprocess.DEVNULL)
            with wave.open(path) as w:
                pcm = array("h", w.readframes(w.getnframes()))[0::2][14400:38400]
            r.append(10 * math.log10(sum((pcm[i] - pcm[i - 1]) ** 2 for i in range(1, len(pcm))) / sum(v * v for v in pcm)))
        good = r[1] - r[0] > (2.6 if prog == 68 else 1.2)
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  {name}: {r[1] - r[0]:.1f} dB brighter at full force")
    # Recorded piano C4 (three pianos): partial 4 lies 16 dB under the octave, which is as strong as the fundamental.
    drop, h = pluck(0, 60)
    good = abs(h[2]) < 9 and h[4] - h[2] < -11
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  piano C4: partial 2 {h[2]:.1f}, partial 4 {h[4]:.1f} dB")
    drop, h = pluck(3345, 60)
    good = drop < -14 and h[4] < -22
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  pizzicato C4: {drop:.1f} dB after 0.5 s, partial 4 {h[4]:.1f} dB")
    # The finger's snap: treble (seen in how sharply the samples bend) in the first 30 ms, softer and louder.
    for name, preset, key, velocities, floor in (("pizzicato C4", 3345, 60, (30, 120), -37), ("pizzicato C3", 3345, 48, (30, 120), -31),
                                             ("plucked bass C2", 3357, 36, (75, 100), -53)):
        snap = []
        for velocity in velocities:
            pluck(preset, key, velocity)
            with wave.open(path) as w:
                pcm = array("h", w.readframes(1440))[0::2]
            snap.append(10 * math.log10(sum((a - 2 * b + c) ** 2 for a, b, c in zip(pcm, pcm[1:], pcm[2:])) / sum(v * v for v in pcm)))
        good = min(snap) > floor
        ok &= good
        print(f"{'PASS' if good else 'FAIL'}  {name} snap: {snap[0]:.1f} dB soft, {snap[1]:.1f} dB louder")
    # Recorded C3 pizzicati (two cellos, a viola) are brighter and ring longer than C4.
    drop, h = pluck(3345, 48)
    good = -20 < drop < -8 and h[4] > -27
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  pizzicato C3: {drop:.1f} dB after 0.5 s, partial 4 {h[4]:.1f} dB")
    drop, h = pluck(3357, 43)
    good = h[2] > -18 and h[0.5] < -30
    ok &= good
    print(f"{'PASS' if good else 'FAIL'}  plucked bass G2: octave {h[2]:.1f} dB, sub octave {h[0.5]:.1f} dB")
sys.exit(not ok)

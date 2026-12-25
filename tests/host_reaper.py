#!/usr/bin/env python3
"""Render a project with the CLAP plugin inside REAPER (not part of run_checks.sh: REAPER is not in this repository).

usage: xvfb-run -a tests/host_reaper.py /path/to/REAPER [build/celluloid86.clap]

Works on a throwaway copy of REAPER with its own home, so your own settings are not touched. Needs no sound card.
Checks the saved settings, notes, pitch bend, pedal, drum channel and automation at three sample rates.
"""
import base64, math, os, shutil, struct, subprocess, sys, tempfile, wave

host = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
clap = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "build", "celluloid86.clap")
tmp = tempfile.mkdtemp()
fails = 0


def check(ok, text):
    global fails
    fails += not ok
    print("PASS" if ok else "FAIL", text, flush=True)


def render(name, rate, params, events, warmth=None):
    """events: (seconds, status, a, b). params: {number: value}. Returns the left channel."""
    vals = [0.0] * (16 if 13 in params else 13)      # 13: a project saved before the second sound existed
    for k, v in params.items():
        vals[k] = v
    state = base64.b64encode(b"CELL86\x01\0" + struct.pack(f"<{len(vals)}d", *vals)).decode()
    env = "" if warmth is None else '<PARMENV 4 -100 100 0\nACT 1 -1\nVIS 1 1 1\nARM 1\nDEFSHAPE 0 -1 -1\n' + \
        "".join(f"PT {t} {v} 0\n" for t, v in warmth) + ">\n"
    at, lines = 0, ""
    for t, *msg in sorted(events):
        lines += f"E {round(t*1920) - at} {msg[0]:02x} {msg[1]:02x} {msg[2]:02x}\n"
        at = round(t * 1920)
    out = os.path.join(tmp, name + ".wav")
    with open(os.path.join(tmp, name + ".rpp"), "w") as f:
        f.write(f"""<REAPER_PROJECT 0.1 "7.0" 0
RENDER_FILE "{out}"
RENDER_FMT 0 2 {rate}
RENDER_RANGE 0 0 6 0 1000
SAMPLERATE {rate} 1 0
<RENDER_CFG
ZXZhdxAAAA==
>
TEMPO 120 4 4
<TRACK
NCHAN 2
FX 1
<FXCHAIN
BYPASS 0 0 0
<CLAP "CLAPi: Celluloid 86 (Celluloid)" org.celluloid86.celluloid86 ""
CFG 4 0 0 ""
<STATE
{state}
>
>
{env}>
<ITEM
POSITION 0
LENGTH 6
<SOURCE MIDI
HASDATA 1 960 QN
{lines}E {6*1920 - at} b0 7b 00
>
>
>
>
""")
    r = subprocess.run([os.path.join(tmp, "REAPER", "reaper"), "-newinst", "-nosplash", "-renderproject",
                        os.path.join(tmp, name + ".rpp")], env=dict(os.environ, HOME=tmp), timeout=60, capture_output=True)
    if r.returncode or not os.path.exists(out):
        print(r.stderr.decode()[-300:])
        return [0.0] * rate * 6
    w = wave.open(out)
    assert (w.getframerate(), w.getsampwidth(), w.getnchannels()) == (rate, 2, 2)
    s = struct.unpack(f"<{w.getnframes()*2}h", w.readframes(w.getnframes()))[::2]
    return [v / 32768 for v in s]


def tone(x, rate, hz, start, secs=0.4):
    a, n = int(start * rate), int(secs * rate)
    s = [0.0, 0.0]
    for i, v in enumerate(x[a:a + n]):
        v *= 0.5 - 0.5 * math.cos(2 * math.pi * i / n)
        s[0] += v * math.cos(2 * math.pi * hz * i / rate)
        s[1] += v * math.sin(2 * math.pi * hz * i / rate)
    return 4 * math.hypot(*s) / n


def rms(x, rate, a, b):
    p = x[int(a * rate):int(b * rate)]
    return math.sqrt(sum(v * v for v in p) / len(p))


try:
    shutil.copytree(host, os.path.join(tmp, "REAPER"))
    os.mkdir(os.path.join(tmp, ".clap"))
    shutil.copy(clap, os.path.join(tmp, ".clap"))
    with open(os.path.join(tmp, "REAPER", "reaper.ini"), "w") as f:
        f.write("[REAPER]\nlinux_audio_mode=2\nerrnowarn=1\nverchk=0\n")
    brass = {0: 2, 1: 14, 2: 5}
    note = [(0.5, 0x90, 60, 100), (1.5, 0x80, 60, 0)]
    for rate in (44100, 48000, 96000):
        x = render(f"r{rate}", rate, brass, note + [(4, 0x99, 38, 110), (4.1, 0x89, 38, 0)])
        c4 = tone(x, rate, 261.63, 1)
        check(max(map(abs, x[:int(.49 * rate)])) == 0 and c4 > 0.01 and c4 > 4 * tone(x, rate, 277.18, 1),
              f"{rate} Hz: silent, then middle C in tune ({c4:.3f})")
        check(rms(x, rate, 4, 4.1) > 20 * rms(x, rate, 3.7, 3.9), f"{rate} Hz: channel 10 plays the drum kit")
    r = 48000
    x = render("plain", r, brass, note)
    b = render("bend", r, brass, note + [(0.4, 0xE0, 127, 127)])
    check(tone(b, r, 293.6, 1) > 4 * tone(b, r, 261.63, 1), "pitch bend moves two semitones")
    p = render("pedal", r, brass, note + [(0.4, 0xB0, 64, 127)])
    check(rms(p, r, 3, 4) > 10 * rms(x, r, 3, 4), "the pedal holds the note")
    s = render("triad", r, {**brass, 3: 2}, note)
    check(rms([u - v for u, v in zip(s, x)], r, 1, 1.4) > 0.02, "a saved setting changes the sound")
    t = render("second", r, {**brass, 13: 2, 14: 0, 15: 70}, note)
    check(rms([u - v for u, v in zip(t, x)], r, 1, 1.4) > 0.02, "a saved second sound plays along")
    long = [(0.5, 0x90, 60, 100), (5, 0x80, 60, 0)]
    lo, hi = (render(n, r, brass, long, [(0, -100), (2, -100), (2.5, v), (6, v)]) for n, v in (("lo", -100), ("hi", 100)))
    d = lambda a, z: rms([u - v for u, v in zip(lo, hi)], r, a, z)
    check(d(1, 1.9) == 0 and d(3, 4) > 0.005, "automation is heard only from where it starts")
finally:
    shutil.rmtree(tmp)
print(f"FAIL={fails}")
sys.exit(fails != 0)

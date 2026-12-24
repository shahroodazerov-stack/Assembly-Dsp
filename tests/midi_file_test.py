#!/usr/bin/env python3
"""--render OUT.wav --midi SONG.mid: timing, tempo changes, tracks, pedal, drums, bad files."""
import array, math, os, random, struct, subprocess, sys, tempfile

BIN = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86")
fails = 0


def check(name, ok, info=""):
    global fails
    fails += not ok
    print(f"{'PASS' if ok else 'FAIL'}  {name} {info}")


def var(n):
    out = [n & 127]
    while n := n >> 7:
        out.insert(0, n & 127 | 128)
    return bytes(out)


def track(*events):
    """events: (delta, bytes)"""
    body = b"".join(var(d) + bytes(e) for d, e in events) + b"\0\xff\x2f\0"
    return b"MTrk" + struct.pack(">I", len(body)) + body


def smf(*tracks, div=480, fmt=1):
    return b"MThd" + struct.pack(">IHHH", 6, fmt, len(tracks), div) + b"".join(tracks)


def render(data, *opts):
    open("s.mid", "wb").write(data)
    if os.path.exists("o.wav"):
        os.remove("o.wav")
    r = subprocess.run([BIN, "--render", "o.wav", "--midi", "s.mid", *opts], capture_output=True, timeout=50)
    if r.returncode:
        return r.returncode, None
    d = open("o.wav", "rb").read()
    assert struct.unpack("<I", d[40:44])[0] == len(d) - 44 and struct.unpack("<I", d[4:8])[0] == len(d) - 8
    return 0, array.array("h", d[44:])[::2]


def onset(x, start=0.0):
    i = int(start * 48000)
    while i < len(x) and abs(x[i]) < 300:
        i += 1
    return i / 48000


def level(x, note, t, sec=0.3):
    x = x[int(t * 48000):int((t + sec) * 48000)]
    w = 2 * math.pi * 440 * 2 ** ((note - 69) / 12) / 48000
    c = sum(v * math.cos(w * i) * (1 - math.cos(2 * math.pi * i / len(x))) for i, v in enumerate(x))
    s = sum(v * math.sin(w * i) * (1 - math.cos(2 * math.pi * i / len(x))) for i, v in enumerate(x))
    return 2 * math.hypot(c, s) / len(x)


os.chdir(tempfile.mkdtemp(prefix="celluloid_midi."))
on = lambda n, v=100, ch=0: (0x90 | ch, n, v)
off = lambda n, ch=0: (0x80 | ch, n, 0)
tempo = lambda us: b"\xff\x51\x03" + us.to_bytes(3, "big")

# 960 ticks at 120 BPM (1 s), then 480 ticks at 60 BPM (1 s): the note starts at 2 s.
ref = onset(render(smf(track((0, on(60)), (480, off(60)))))[1])
rc, x = render(smf(track((0, tempo(500000)), (960, tempo(1000000))), track((1440, on(60)), (480, off(60)))))
check("tempo map places the note", abs(onset(x) - ref - 2) < 0.002, f"{onset(x) - ref:.4f} s")
rc, x = render(smf(track((50, on(60)), (25, off(60))), div=0xE728))    # 25 fps x 40 ticks
check("SMPTE time base", abs(onset(x) - ref - 0.05) < 0.002, f"{onset(x) - ref:.4f} s")

# Two tracks and channels, running status, velocity-0 note-off; both sing at once on strings.
rc, x = render(smf(track((0, on(60)), (1920, (60, 0))), track((0, on(67, 100, 1)), (1920, (67, 0)))), "--preset", "1")
check("tracks sound together", min(level(x, 60, 1), level(x, 67, 1)) > 10 * level(x, 62, 1))
# The same pitch on two channels: ending one leaves the other sounding.
two = smf(track((0, on(60)), (240, off(60))), track((0, on(60, 100, 1)), (2400, off(60, 1))))
one = smf(track((0, on(60)), (240, off(60))))
a, b = level(render(two, "--preset", "1")[1], 60, 1.8), level(render(one, "--preset", "1")[1], 60, 1.8)
check("channels hold the same pitch independently", a > 5 * b, f"{a:.0f} vs {b:.0f}")
ped = smf(track((0, (0xB0, 64, 127)), (0, on(60)), (240, off(60)), (2160, (0xB0, 64, 0))))
a = level(render(ped, "--preset", "1")[1], 60, 1.8)
check("sustain pedal holds a released note", a > 5 * b, f"{a:.0f} vs {b:.0f}")
bend = (0, (0xE0, 127, 127))
x = render(smf(track((0, on(60)), bend, (1920, off(60)))), "--preset", "1")[1]
check("pitch bend plays C two semitones higher", level(x, 62, 1) > 4 * level(x, 60, 1))
x = render(smf(track((0, on(60)), (1920, off(60))), track((0, on(72, 60, 1)), (9, (0xE1, 127, 127)), (1911, off(72, 1)))), "--preset", "1")[1]
check("one track's bend does not detune another", level(x, 60, 1) > 4 * level(x, 62, 1))
rc, x = render(smf(track((0, on(38, 120, 9)), (480, off(38, 9)))))
check("channel 10 drums are skipped", rc == 0 and max(map(abs, x)) < 5)
rc, x = render(ped + b"JUNK\0\0\0\2hi", "--voicing", "2")
check("song ends in silence", rc == 0 and max(map(abs, x[-4800:])) < 5, f"{len(x) / 48000:.1f} s")

open("keep.wav", "w").write("keep")
for name, data in [("empty", b""), ("not MIDI", b"RIFF" + bytes(60)), ("no tracks", smf()), ("zero division", smf(track(), div=0))]:
    open("s.mid", "wb").write(data)
    r = subprocess.run([BIN, "--render", "keep.wav", "--midi", "s.mid"], capture_output=True, timeout=20)
    check(f"{name}: refused, output untouched", r.returncode == 2 and open("keep.wav").read() == "keep")
check("--midi needs --render", subprocess.run([BIN, "--midi", "s.mid"], capture_output=True, timeout=20).returncode == 2)

gap = smf(track((0, on(60)), (0xFFFFFFF, off(60))))
check("absurd gap is refused quickly", render(gap)[0] == 2)

# Damaged songs must not crash. The fine time base keeps them short.
rng, bad = random.Random(1), 0
good = smf(track(*[(0, on(60 + i, 90, i % 16)) for i in range(20)], (0, b"\xf0\x03abc"), (0, tempo(400000))), track((0, on(40)), (9, off(40))), div=0x7FFF)
for _ in range(12):
    d = bytearray(good[:rng.randrange(30, len(good))] if rng.random() < 0.5 else good)
    for _ in range(3):
        d[rng.randrange(22, len(d))] = rng.choice([0, 1, 0x40, 0x7F, 0xF7, 0xFF])
    bad += render(bytes(d))[0] not in (0, 2)
check("damaged songs never crash", bad == 0, f"{bad} of 12")
print(f"SUMMARY  midi file: FAIL={fails}")
sys.exit(bool(fails))

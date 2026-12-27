#!/usr/bin/env python3
"""--render OUT.wav --midi SONG.mid: timing, tempo changes, tracks, pedal, drums, ensembles, bad files."""
import array, math, os, random, struct, subprocess, sys, tempfile

BIN = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86")
PACKED = BIN                                    # unpacks for seconds at every start, so most checks use the raw build
BIN = BIN + ".raw" if os.path.exists(BIN + ".raw") else BIN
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
plain, pressed = [render(smf(track((0, on(60, 70)), (0, (0xD0, v)), (1920, off(60)))), "--preset", "1")[1] for v in (0, 127)]
check("key pressure swells a held string note", level(pressed, 60, 1) > 1.4 * level(plain, 60, 1))
bend = (0, (0xE0, 127, 127))
x = render(smf(track((0, on(60)), bend, (1920, off(60)))), "--preset", "1")[1]
check("pitch bend plays C two semitones higher", level(x, 62, 1) > 4 * level(x, 60, 1))
x = render(smf(track((0, on(60)), (1920, off(60))), track((0, on(72, 60, 1)), (9, (0xE1, 127, 127)), (1911, off(72, 1)))), "--preset", "1")[1]
check("one track's bend does not detune another", level(x, 60, 1) > 4 * level(x, 62, 1))
rc, x = render(smf(track((0, on(38, 120, 9)), (480, off(38, 9)))))
check("one-cue renders skip channel 10 drums", rc == 0 and max(map(abs, x)) < 5)
rc, x = render(ped + b"JUNK\0\0\0\2hi", "--voicing", "2")
check("song ends in silence", rc == 0 and max(map(abs, x[-4800:])) < 5, f"{len(x) / 48000:.1f} s")

# Real notes add up: a chord must not push a held note down, and eight notes are louder than one.
low = [(0, on(36, 70)), (3840, off(36))]
chord = [e for n in (60, 64, 67, 71, 76) for e in ((1440, on(n, 80)), (1920, off(n)))]
delta = lambda ev: track(*[(t - p, e) for (t, e), p in zip(ev, [0] + [t for t, _ in ev])])
alone, joined = (render(smf(delta(sorted(ev))), "--preset", "9")[1] for ev in (low, low + chord))
ratio = level(joined, 36, 1.7, 0.25) / level(alone, 36, 1.7, 0.25)
check("a chord leaves a held organ note alone", 0.75 < ratio < 1.33, f"{20 * math.log10(ratio):.1f} dB")
many, one = (render(smf(delta([(0, on(n)) for n in ns] + [(960, off(n)) for n in ns])), "--preset", "9")[1][:48000]
             for ns in ((48, 55, 60, 64, 67, 72, 76, 79), (48,)))
ratio = math.sqrt(sum(v * v for v in many) / sum(v * v for v in one))
check("eight organ notes are louder than one", ratio > 2, f"{20 * math.log10(ratio):.1f} dB")

# Ensemble: piano + panned strings + drums, one pass per channel.
prog = lambda p, ch: (0, (0xC0 | ch, p))
cc = lambda c, v, ch: (0, (0xB0 | ch, c, v))


def stereo(data, *opts):
    open("s.mid", "wb").write(data)
    r = subprocess.run([BIN, "--render", "e.wav", "--midi", "s.mid", *opts], capture_output=True, text=True, timeout=50)
    d = array.array("h", open("e.wav", "rb").read()[44:]) if r.returncode == 0 else array.array("h")
    return r, d[::2], d[1::2]


duo = lambda pan=0, vol=100: smf(track(prog(0, 0), (0, on(60)), (1920, off(60))),
                                 track(prog(48, 1), cc(10, pan, 1), cc(7, vol, 1), (0, on(67, 100, 1)), (1920, off(67, 1))),
                                 track((0, on(38, 120, 9)), (9, off(38, 9))))


def heard(x):  # seconds until a third of the loudest 5 ms (-10 dB)
    e = [math.sqrt(sum(v * v for v in x[i:i + 240]) / 240) for i in range(0, min(len(x), 96000), 240)]
    return next(i for i, v in enumerate(e) if v >= max(e) * .316) / 200


def band(piano, strings):
    return stereo(smf(track(prog(0, 0), cc(7, piano, 0), (960, on(72)), (960, off(72))),
                      track(prog(48, 1), cc(7, strings, 1), (960, on(60, 100, 1)), (960, off(60, 1)))),
                  "--parts", "auto")[1]


sw = smf(track(prog(0, 0), (0, on(60)), (480, off(60)), prog(73, 0), (0, on(72)), (480, off(72))))
r, _, _ = stereo(sw, "--parts", "auto")
check("a program change switches the sound", len({v.split()[2] for v in r.stdout.splitlines() if v.startswith("Channel")}) == 2, r.stdout)

p, q = band(100, 0), band(0, 100)
check("slow strings are heard with the piano", abs(heard(p) - heard(q)) < .06 and heard(p) > 1.2, (heard(p), heard(q)))
check("the first note keeps its start", onset(q) > .99, onset(q))
blip = smf(track(prog(48, 0), (0, on(60)), (5, off(60)), (2, on(64)), (480, off(64))), track((960, on(36, 1, 9))))
_, x = render(blip, "--parts", "auto")
check("a very short note does not stick", max(map(abs, x[-4800:])) < 100, max(map(abs, x[-4800:])))
_, again = render(blip, "--parts", "auto")
check("song timing repeats exactly", x == again)

r, l, rt = stereo(duo(), "--parts", "auto", "--preset", "741")
check("instruments pick the sounds", [v.split()[1:3] for v in r.stdout.splitlines()[:2]] == [["1:", "0736"], ["2:", "0737"]], r.stdout.split("\n")[:2])
check("hard left pan", level(l, 67, 0.2, 0.2) > 10 * level(rt, 67, 0.2, 0.2) and level(rt, 60, 0.6) > 100)   # strings alone: they lead the piano
far = level(l, 67, 3.5) / level(rt, 67, 3.5)
check("the room answers a hard-left player from both sides", 1 / 3 < far < 3, f"tail L/R {far:.1f}")


pick = lambda p: stereo(smf(track(prog(p, 0), (0, on(52, 90)), (960, off(52)))), "--parts", "auto", "--preset", "512")[1]
rough = lambda x: math.sqrt(sum((b - a) ** 2 for a, b in zip(x, x[1:])) / sum(v * v for v in x))
g, h = rough(pick(25)[2400:26400]), rough(pick(46)[2400:26400])
check("a guitar is mellower than a harp", g < 0.7 * h, f"brightness {g:.3f} against {h:.3f}")


def ring(p):                       # how much of a held E2 is left after 2 s
    x = stereo(smf(track(prog(p, 0), (0, on(40, 90)), (3840, off(40)))), "--parts", "auto", "--preset", "512")[1]
    return math.sqrt(sum(v * v for v in x[96000:100800]) / sum(v * v for v in x[4800:9600]))


check("an electric bass is plucked, it does not hold like the upright", ring(33) < 0.6 * ring(32), f"{ring(33):.3f} against {ring(32):.3f}")


def bright(program):
    x = stereo(smf(track(prog(program, 0), (0, on(52, 100)), (3840, off(52)))), "--parts", "auto", "--preset", "512")[1][4800:52800]
    return math.sqrt(sum((b - a) * (b - a) for a, b in zip(x, x[1:])) / sum(v * v for v in x))


check("a distortion guitar is brighter than a clean one", bright(30) > 2 * bright(27), f"{bright(30):.3f} against {bright(27):.3f}")


check("a muted guitar is darker than a clean one", bright(28) < 0.75 * bright(27), f"{bright(28):.3f} against {bright(27):.3f}")


def decay(program):
    _, a, b = stereo(smf(track(prog(program, 0), *[(0, on(n, 110)) for n in (60, 64, 67)], (480, off(60)), (0, off(64)), (0, off(67)))),
                     "--parts", "auto", "--preset", "741")
    e = [sum(v * v for s in (a, b) for v in s[int(t * 48000):int((t + 0.4) * 48000)]) for t in (1.1, 2.1)]
    return 60 / (10 * math.log10(e[0] / e[1]))


pno, strs = decay(0), decay(48)
check("piano and strings share one hall", 0.8 < pno / strs < 1.25, f"T60 {pno:.1f} and {strs:.1f} s")
_, l, rt = stereo(smf(track(prog(40, 0), (0, on(76)), (960, off(76))), track(prog(42, 1), (0, on(48, 100, 1)), (960, off(48, 1)))),
                  "--parts", "auto", "--preset", "741")
check("without CC10 violins sit left and cellos right", level(l, 76, 0.1) > 1.2 * level(rt, 76, 0.1) and level(rt, 48, 0.1) > 1.2 * level(l, 48, 0.1))
_, l, rt = stereo(duo(), "--parts", "auto", "--preset", "741")
_, quiet, _ = stereo(duo(vol=50), "--parts", "auto", "--preset", "741")
ratio = level(quiet, 67, 1) / level(quiet, 60, 0.3) / (level(l, 67, 1) / level(l, 60, 0.3))
check("channel volume 50 is a quarter of 100", 0.2 < ratio < 0.3, f"{ratio:.2f}")
r, l, rt = stereo(duo(64), "--parts", ",10", "--preset", "741")
check("listed cue replaces one part", "Channel 1: 0736" in r.stdout and "Channel 2: 0010" in r.stdout)

# Drum kit: channel 10 of an ensemble.
hit = lambda *ev: stereo(smf(track(*[(d, on(n, v, 9)) for d, n, v in ev])), "--parts", "auto")
rms = lambda x, t, sec=0.05: math.sqrt(sum(v * v for v in x[int(t * 48000):int((t + sec) * 48000)]) / (sec * 48000))
kit = [hit((0, n, 100)) for n in range(35, 82)]
check("every GM drum sounds, none clips", all(r.returncode == 0 and 1500 < max(map(abs, l + rt)) <= 29000 for r, l, rt in kit))
check("a held triangle stops short of an open one", rms(kit[45][1], 0) > 0.03 and rms(kit[45][1], 0.5) < 0.1 * rms(kit[46][1], 0.5))
check("drums die away", all(l and max(map(abs, l[-2400:])) < 5 for _, l, _ in kit))
ring = rms(kit[29][1], 0.1) / rms(kit[29][1], 0)
check("an open low conga rings on", ring > 0.3, f"{ring:.2f} left after 0.1 s")
timp = stereo(smf(track(prog(47, 0), (0, on(45, 100)), (3840, off(45)))), "--parts", "auto", "--preset", "512")[1]
left = rms(timp, 1.0, 0.1) / rms(timp, 0.05, 0.1)
check("a timpani stroke is soon over", left < 0.1, f"{left:.3f} left after 1 s")
clap = hit((0, 39, 100))[1]
left = rms(clap, 0.1) / rms(clap, 0)
check("a hand clap is short", left < 0.25, f"{left:.3f} left after 0.1 s")
snare = kit[3][1][:14400]
edge = lambda x: math.sqrt(sum((b - a) ** 2 for a, b in zip(x, x[1:])) / sum(v * v for v in x))
bright, soft = edge(snare), edge(hit((0, 38, 30))[1][:14400])
check("the snare has its wires and crack", bright > 0.12, f"brightness {bright:.2f}")
check("a soft snare hit is darker", soft < 0.7 * bright, f"brightness {soft:.2f} against {bright:.2f}")
conga = [edge(hit((0, 64, v))[1][:14400]) for v in (30, 100)]
check("a soft conga hit, played by hand, is not", conga[0] > 0.8 * conga[1], f"brightness {conga[0]:.3f} against {conga[1]:.3f}")
stick = hit((0, 37, 100))[1]
hall = 60 / (20 * math.log10(rms(stick, 0.6, 0.2) / rms(stick, 1.6, 0.2)))
check("the kit rings in the band's hall", 1.2 < hall < 3.5, f"T60 {hall:.1f} s")
kick, hat = kit[1][1], kit[7][1]
check("kick is low, hat is high", level(kick, 33, 0, 0.2) > 20 * level(kick, 96, 0, 0.2) and
      sum(a * b < 0 for a, b in zip(hat[:2400], hat[1:2401])) > 300)
_, l, _ = hit((0, 38, 100), (480, 38, 100), (480, 38, 30))
check("repeated hits differ, soft hits are softer", list(l[:4800]) != list(l[24000:28800]) and rms(l, 0.5) > 4 * rms(l, 1))
_, ring, _ = kit[11]
_, choked, _ = hit((0, 46, 100), (240, 42, 20))
check("closed hat chokes the open one, leaving only the hall", rms(ring, 0.4) > 2.5 * rms(choked, 0.4))
r, l, _ = stereo(smf(track(prog(0, 0), (0, on(60)), (960, off(60))), track((0, on(36, 100, 9))), track(prog(48, 1), (0, on(67, 100, 1)), (960, off(67, 1)))), "--parts", "7,8")
check("drums take no place in the cue list", [v.split(":")[0] for v in r.stdout.splitlines()[:3]] == ["Channel 1", "Channel 2", "Channel 10"] and "0008" in r.stdout, r.stdout.split("\n")[:3])

big = smf(*[track((0, on(48 + n, 127, c)), (960, off(48 + n, c))) for c in range(8) for n in (0, 7, 12)])
r, l, rt = stereo(big, "--parts", "7,7,7,7,7,7,7,7")
check("a loud tutti does not clip", 20000 < max(map(abs, l + rt)) <= 29001, max(map(abs, l + rt)))
check("bad part lists are refused", all(stereo(duo(), "--parts", p)[0].returncode == 2 for p in ("4096", "piano", "1;2")))

open("keep.wav", "w").write("keep")
for name, data in [("empty", b""), ("not MIDI", b"RIFF" + bytes(60)), ("no tracks", smf()), ("zero division", smf(track(), div=0))]:
    open("s.mid", "wb").write(data)
    r = subprocess.run([BIN, "--render", "keep.wav", "--midi", "s.mid"], capture_output=True, timeout=20)
    check(f"{name}: refused, output untouched", r.returncode == 2 and open("keep.wav").read() == "keep")
check("--parts needs --midi", subprocess.run([BIN, "--render", "o.wav", "--parts", "auto"], capture_output=True, timeout=50).returncode == 2)
check("--midi needs --render", subprocess.run([BIN, "--midi", "s.mid"], capture_output=True, timeout=20).returncode == 2)

gap = smf(track((0, on(60)), (0xFFFFFFF, off(60))))
check("absurd gap is refused quickly", render(gap)[0] == 2)

# Damaged songs must not crash. The fine time base keeps them short.
rng, bad = random.Random(1), 0
good = smf(track(*[(0, on(60 + i, 90, i % 16)) for i in range(20)], (0, b"\xf0\x03abc"), (0, tempo(400000))), track((0, on(40)), (9, off(40))), div=0x7FFF)
for i in range(48):
    d = bytearray(good[:rng.randrange(30, len(good))] if rng.random() < 0.5 else good)
    for _ in range(3):
        d[rng.randrange(22, len(d))] = rng.choice([0, 1, 0x40, 0x7F, 0xF7, 0xFF])
    bad += render(bytes(d), *((), ("--parts", "auto"))[i % 2])[0] not in (0, 2)
check("damaged songs never crash", bad == 0, f"{bad} of 48")

# The packed binary must give the same bytes.
open("s.mid", "wb").write(duo())
same = 0
for opts in ((), ("--parts", "auto")):
    for b, out in ((BIN, "raw.wav"), (PACKED, "packed.wav")):
        subprocess.run([b, "--render", out, "--midi", "s.mid", *opts], check=True, stdout=subprocess.DEVNULL, timeout=50)
    same += open("raw.wav", "rb").read() == open("packed.wav", "rb").read()
check("packed and raw builds render the same", same == 2)
print(f"SUMMARY  midi file: FAIL={fails}")
sys.exit(bool(fails))

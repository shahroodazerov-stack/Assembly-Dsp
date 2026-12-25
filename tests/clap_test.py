#!/usr/bin/env python3
"""Minimal CLAP host for build/celluloid86.clap: discovery, parameters, state, notes, sample rates, many instances."""
import array, ctypes as C, math, os, random, subprocess, sys, threading

SO = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86.clap")
P, U32, U16, I16, I32, F64, S = C.c_void_p, C.c_uint32, C.c_uint16, C.c_int16, C.c_int32, C.c_double, C.c_char_p
fails = 0


def check(name, ok, info=""):
    global fails
    fails += not ok
    print(f"{'PASS' if ok else 'FAIL'}  {name} {info}", flush=True)


def struct(name, *fields):
    return type(name, (C.Structure,), {"_fields_": list(fields)})


B = C.c_bool
fn = C.CFUNCTYPE
Version = U32 * 3
Entry = struct("Entry", ("ver", Version), ("init", fn(B, S)), ("deinit", fn(None)), ("factory", fn(P, S)))
Desc = struct("Desc", ("ver", Version), *[(n, S) for n in "id name vendor url manual support version description".split()], ("features", C.POINTER(S)))
Plugin = struct("Plugin", ("desc", P), ("data", P), ("init", fn(B, P)), ("destroy", fn(None, P)), ("activate", fn(B, P, F64, U32, U32)),
                ("deactivate", fn(None, P)), ("start", fn(B, P)), ("stop", fn(None, P)), ("reset", fn(None, P)), ("process", fn(I32, P, P)),
                ("ext", fn(P, P, S)), ("on_main", fn(None, P)))
Factory = struct("Factory", ("count", fn(U32, P)), ("desc", fn(C.POINTER(Desc), P, U32)), ("create", fn(C.POINTER(Plugin), P, P, S)))
Info = struct("Info", ("id", U32), ("flags", U32), ("cookie", P), ("name", C.c_char * 256), ("module", C.c_char * 1024), ("min", F64), ("max", F64), ("default", F64))
InEv = struct("InEv", ("ctx", P), ("size", fn(U32, P)), ("get", fn(P, P, U32)))
Params = struct("Params", ("count", fn(U32, P)), ("info", fn(B, P, U32, C.POINTER(Info))), ("get", fn(B, P, U32, C.POINTER(F64))),
                ("text", fn(B, P, U32, F64, P, U32)), ("parse", fn(B, P, U32, S, C.POINTER(F64))), ("flush", fn(None, P, P, P)))
IO = fn(C.c_int64, P, P, C.c_uint64)
Stream = struct("Stream", ("ctx", P), ("io", IO))
State = struct("State", ("save", fn(B, P, P)), ("load", fn(B, P, P)))
APort = struct("APort", ("id", U32), ("name", C.c_char * 256), ("flags", U32), ("channels", U32), ("type", S), ("pair", U32))
NPort = struct("NPort", ("id", U32), ("dialects", U32), ("preferred", U32), ("name", C.c_char * 256))
APorts = struct("APorts", ("count", fn(U32, P, B)), ("get", fn(B, P, U32, B, C.POINTER(APort))))
NPorts = struct("NPorts", ("count", fn(U32, P, B)), ("get", fn(B, P, U32, B, C.POINTER(NPort))))
Buf = struct("Buf", ("d32", C.POINTER(P)), ("d64", P), ("channels", U32), ("latency", U32), ("const", C.c_uint64))
Proc = struct("Proc", ("steady", C.c_int64), ("frames", U32), ("transport", P), ("ins", P), ("outs", C.POINTER(Buf)), ("nin", U32), ("nout", U32), ("evin", P), ("evout", P))
H = [("size", U32), ("time", U32), ("space", U16), ("type", U16), ("flags", U32)]
Note = struct("Note", *H, ("note_id", I32), ("port", I16), ("channel", I16), ("key", I16), ("velocity", F64))
Value = struct("Value", *H, ("param", U32), ("cookie", P), ("note_id", I32), ("port", I16), ("channel", I16), ("key", I16), ("value", F64))
Midi = struct("Midi", *H, ("port", U16), ("data", C.c_uint8 * 3))

on = lambda t, k, v=100, ch=0: Note(C.sizeof(Note), t, 0, 0, 0, -1, 0, ch, k, v / 127)
off = lambda t, k, ch=0: Note(C.sizeof(Note), t, 0, 1, 0, -1, 0, ch, k, 0)
val = lambda t, p, v: Value(C.sizeof(Value), t, 0, 5, 0, p, None, -1, -1, -1, -1, v)
midi = lambda t, *d: Midi(C.sizeof(Midi), t, 0, 10, 0, 0, (C.c_uint8 * 3)(*d))


def in_events(evs):
    e = InEv(None, fn(U32, P)(lambda _: len(evs)), fn(P, P, U32)(lambda _, i: C.addressof(evs[i])))
    e.keep = evs
    return e


so = C.CDLL(SO)
entry = Entry.in_dll(so, "clap_entry")
check("entry", entry.ver[0] == 1 and entry.init(SO.encode()))
check("unknown factory refused", not entry.factory(b"nope"))
fac_p = entry.factory(b"clap.plugin-factory")
fac = C.cast(fac_p, C.POINTER(Factory)).contents
d = fac.desc(fac_p, 0).contents
check("descriptor", fac.count(fac_p) == 1 and d.name == b"Celluloid 86" and d.features[0] == b"instrument" and d.features[3] is None, d.id.decode())
check("unknown plugin refused", not fac.create(fac_p, None, b"nope"))


class Inst:
    def __init__(s, sr=48000.0, active=True):
        s.p = fac.create(fac_p, None, d.id)
        s.c = s.p.contents
        s.on = s.c.init(s.p)
        s.par = s.ext(b"clap.params", Params)
        if active:
            s.on = s.on and s.c.activate(s.p, sr, 1, 4096) and s.c.start(s.p)

    def ext(s, name, T):
        q = s.c.ext(s.p, name)
        return C.cast(q, C.POINTER(T)).contents if q else None

    def run(s, frames, evs=(), blocks=(512,)):
        """evs at absolute times -> (left, right) f32"""
        L, R, t, i = array.array("f", bytes(4 * frames)), array.array("f", bytes(4 * frames)), 0, 0
        evs = sorted(evs, key=lambda e: e.time)
        base = [x.buffer_info()[0] for x in (L, R)]
        while t < frames:
            n = min(blocks[i % len(blocks)], frames - t)
            i += 1
            now = []
            for e in evs:
                if t <= e.time < t + n:
                    c = type(e).from_buffer_copy(e)
                    c.time -= t
                    now.append(c)
            ie = in_events(now)
            chans = (P * 2)(base[0] + 4 * t, base[1] + 4 * t)
            buf = Buf(chans, None, 2, 0, 0)
            pr = Proc(t, n, None, None, C.pointer(buf), 0, 1, C.addressof(ie), None)
            s.status = s.c.process(s.p, C.addressof(pr))
            t += n
        return L, R

    def close(s):
        s.c.stop(s.p), s.c.deactivate(s.p), s.c.destroy(s.p)

    def get(s, i):
        v = F64()
        assert s.par.get(s.p, i, v)
        return v.value

    def text(s, i, v, cap=128):
        b = C.create_string_buffer(cap)
        assert s.par.text(s.p, i, v, C.addressof(b), cap)
        return b.value.decode(errors="replace")


def level(x, hz, t, sr=48000, sec=0.3):
    x = x[int(t * sr):int((t + sec) * sr)]
    w, n = 2 * math.pi * hz / sr, len(x)
    c = sum(v * math.cos(w * i) * (1 - math.cos(2 * math.pi * i / n)) for i, v in enumerate(x))
    q = sum(v * math.sin(w * i) * (1 - math.cos(2 * math.pi * i / n)) for i, v in enumerate(x))
    return 2 * math.hypot(c, q) / n


hz = lambda n: 440 * 2 ** ((n - 69) / 12)
peak = lambda x: max(map(abs, x))

a = Inst(active=False)
check("instance starts", a.on)
check("only known extensions", a.c.ext(a.p, b"clap.gui") and not a.c.ext(a.p, b"clap.param") and not a.c.ext(a.p, b"clap.params2"))
infos = []
for i in range(a.par.count(a.p)):
    info = Info()
    assert a.par.info(a.p, i, info)
    infos.append(info)
names = [i.name.decode() for i in infos]
check("16 parameters", names == "Feel,Scene,Sound,Each key plays,Warmth,Air,Grit,Width,Motion,Tension,Space,Bloom,Drum kit,Second sound,Split below,Second level".split(","), names)
bad = []
for i in infos:
    vals = range(int(i.min), int(i.max) + 1)
    seen = {a.text(i.id, v) for v in vals}
    v = F64()
    for x in vals:
        if not (a.par.parse(a.p, i.id, a.text(i.id, x).encode(), v) and v.value == x):
            bad.append((i.name, x))
    if len(seen) != len(vals):
        bad.append(i.name)
check("every choice has its own name and reads back", not bad, bad[:3])
check("text is cut to the host's buffer", a.text(2, 0, 5) == "Felt" and a.text(4, -30) == "-30" and a.text(4, 7) == "+7")
check("second sound reads well", [a.text(13, 0), a.text(13, 2), a.text(14, 0), a.text(14, 60), a.text(14, 61), a.text(15, 70)] == ["Off", "Strings", "All keys", "C4", "C#4", "70"] and a.get(15) == infos[15].default == 70)
ap, np_ = a.ext(b"clap.audio-ports", APorts), a.ext(b"clap.note-ports", NPorts)
x, y = APort(), NPort()
check("ports", (ap.count(a.p, True), ap.count(a.p, False), np_.count(a.p, True), np_.count(a.p, False)) == (0, 1, 1, 0)
      and ap.get(a.p, 0, False, x) and (x.channels, x.type, x.pair) == (2, b"stereo", 0xFFFFFFFF) and np_.get(a.p, 0, True, y) and y.dialects == 3)

# Parameters and state, no audio running
ie = in_events([val(0, 0, 2), val(0, 1, 14), val(0, 2, 5), val(0, 4, 33.5), val(0, 3, 99), val(0, 77, 1)])
a.par.flush(a.p, C.addressof(ie), None)
check("flush sets parameters, clamped", [a.get(i) for i in range(5)] == [2, 14, 5, 3, 33.5])
blob = bytearray()


def write(_, p, n):
    n = min(n, 7)                         # hosts may take a little at a time
    blob.extend(C.string_at(p, n))
    return n


st = a.ext(b"clap.state", State)
sink = Stream(None, IO(write))
check("state saves", st.save(a.p, C.addressof(sink)) and len(blob) == 136)


def load(inst, data):
    pos = [0]

    def read(_, p, n):
        c = bytes(data[pos[0]:pos[0] + min(n, 11)])
        C.memmove(p, c, len(c))
        pos[0] += len(c)
        return len(c)
    src = Stream(None, IO(read))
    return inst.ext(b"clap.state", State).load(inst.p, C.addressof(src))


b = Inst()
check("damaged state refused", not load(b, blob[:50]) and not load(b, b"x" * 136) and not load(b, blob[:120]) and b.get(0) == 0)
check("state loads", load(b, blob) and [b.get(i) for i in range(5)] == [2, 14, 5, 3, 33.5])
check("a project from before the second sound loads", load(b, blob[:112]) and [b.get(i) for i in (0, 13, 14, 15)] == [2, 0, 0, 70])
wild = bytearray(blob)
wild[8:16] = array.array("d", [float("nan")]).tobytes()
wild[16:24] = array.array("d", [1e300]).tobytes()
c = Inst()
check("wild numbers in a state are clamped", load(c, wild) and (c.get(0), c.get(1)) == (0, 15))
c.run(4800, [on(0, 60)])
c.close()
b.close()

# Sound
song = [on(480, 60), on(9600, 67, 80), off(24000, 60), midi(24000, 0x80, 67, 0), on(30000, 36, 110, 9)]
ref = Inst()
L, R = ref.run(96000, song)
check("silent before the note, then plays", peak(L[:480]) == 0 and 0.02 < peak(L) <= 1 and level(L, hz(60), .3) > 10 * level(L, hz(61), .3), f"{peak(L):.2f}")
again = Inst()
rng = random.Random(1)
L2, R2 = again.run(96000, song, [rng.randrange(1, 700) for _ in range(500)])
# The engine's random movement depends on how it is sliced, so this compares timing and level, not samples.
rms = lambda x: math.sqrt(sum(v * v for v in x) / len(x))
check("any block size works", peak(L2[:480]) == 0 and all(.8 < rms(L2[t:t + 9600]) / rms(L[t:t + 9600]) < 1.25 for t in range(0, 57600, 9600)))
ref.run(48000 * 20)
check("sleeps after the ring-out", ref.status == 4)
check("kit on channel 10", level(ref.run(24000, [on(0, 36, 110, 9)])[0], 57, 0) > 0.05)
ref.close()

wav = "clap_ref.wav"
os.chdir(os.environ.get("TMPDIR", "/tmp"))
raw = SO.replace(".clap", ".raw")
subprocess.run([raw, "--render", wav, "--preset", "741", "--note", "60", "--velocity", "100", "--gate-ms", "1000", "--duration", "2"], check=True, stdout=subprocess.DEVNULL)
w = array.array("h", open(wav, "rb").read()[44:])[::2]
os.remove(wav)
cue = [val(0, 0, 741 >> 8), val(0, 1, 741 >> 4 & 15), val(0, 2, 741 & 15)]
again.c.reset(again.p)
L, _ = again.run(48000, cue + [on(0, 60)], (96,))
check("same sound as the program", peak([x * 32768 - y for x, y in zip(L, w)]) <= 1, f"{peak([x * 32768 - y for x, y in zip(L, w)]):.1f}")
again.c.reset(again.p)
# Second sound: a string cue below a high split must be exactly the string cue, at its trimmed level.
strings = [val(0, 0, 2), val(0, 1, 14), val(0, 2, 1)]
under = [val(0, 0, 2), val(0, 1, 14), val(0, 2, 5), val(0, 13, 2), val(0, 14, 72), val(0, 15, 100)]
tune = [on(0, 60), midi(4800, 0xE0, 0, 100), on(9600, 67), off(24000, 60), val(28800, 4, 60)]
i, j = Inst(), Inst()
X, Y = i.run(48000, strings + tune, (96,)), j.run(48000, under + tune, (96,))
check("a key below the split plays the second sound alone, with bend and faders", peak(X[0]) > .02 and
      all(peak([u * 23100 / 32768 - v for u, v in zip(x, y)]) < 2 / 32768 for x, y in zip(X, Y)))
j.c.reset(j.p)
check("reset silences both", peak(j.run(4800)[0]) == 0)
i.c.reset(i.p)
Z = i.run(48000, under[:3] + [on(0, 60)], (96,))[0]
X = j.run(48000, [val(0, 14, 0), val(0, 4, 0), on(0, 60)], (96,))[0]
check("without a split both sound", level(X, hz(60), .5) > 0 and rms([u - v for u, v in zip(X, Z)]) > .3 * rms(X))
j.run(4800, [off(0, 60)]); j.run(48000 * 20)
check("both sleep after the ring-out", j.status == 4)
i.c.reset(i.p), j.c.reset(j.p)
X = i.run(24000, [val(0, 0, 2), val(0, 1, 14), val(0, 2, 13), val(0, 4, 0), on(0, 40)], (96,))[0]
Y = j.run(24000, [val(0, 13, 14), val(0, 14, 72), val(0, 15, 100), on(0, 40)], (96,))[0]
check("a boosted bass stops at full level", peak(X) > .02 and peak([u * 32767 / 32768 - v for u, v in zip(X, Y)]) < 2 / 32768)
i.close()
maps = lambda: open("/proc/self/maps").read().count("\n")
j.close(); m = maps()
for _ in range(5):
    j = Inst(); j.run(960, under + [on(0, 60)]); j.close()
check("closing frees the second engine", maps() <= m, f"{m} -> {maps()}")
check("reset silences", peak(again.run(4800)[0]) == 0)

# An organ pipe holds its pitch; a horn's wanders by chance, which differs between rates.
pipe = [val(0, 0, 0), val(0, 1, 0), val(0, 2, 9)]
i = Inst()
L, _ = i.run(48000, pipe + [on(0, 60)], (96,))
i.close()
for sr in (44100, 96000, 22050):
    i = Inst(float(sr))
    X, _ = i.run(sr, pipe + [on(0, 60)], (333, 64, 1024))
    lv = [level(X, hz(60) * k, .5, sr) / level(L, hz(60) * k, .5) for k in (1, 2, 3)]
    check(f"{sr} Hz host: same pitch and level", all(abs(v - 1) < .25 for v in lv), " ".join(f"{v:.3f}" for v in lv))
    i.close()
check("absurd sample rates refused", not any(Inst(r).on for r in (0.0, 1e9, float("nan"))))

# Eight instances on eight threads, each compared with its own solo run
cues = [(f, f * 5 % 16, t) for f, t in zip(range(8), (0, 1, 5, 6, 8, 9, 10, 13))]
job = lambda k: [val(0, n, v) for n, v in enumerate(cues[k])] + [on(0, 48 + 3 * k), off(20000, 48 + 3 * k)]
solo = []
for k in range(8):
    i = Inst()
    solo.append(i.run(38400, job(k)))
    i.close()
inst, got = [Inst() for _ in range(8)], [None] * 8
ths = [threading.Thread(target=lambda k=k: got.__setitem__(k, inst[k].run(38400, job(k)))) for k in range(8)]
[t.start() for t in ths], [t.join() for t in ths]
check("eight instances play together untouched by each other", got == solo and len({s[0].tobytes() for s in solo}) == 8)
[i.close() for i in inst]
rss = lambda: int(open("/proc/self/statm").read().split()[0])
m = rss()
for _ in range(50):
    i = Inst()
    i.run(64)
    i.close()
check("closed instances give their memory back", rss() - m < 1000, f"{rss() - m} pages")

# Nothing random from a host may crash it
z = Inst(44100.0)
for _ in range(300):
    evs = []
    for _ in range(rng.randrange(6)):
        t = rng.randrange(400)
        evs.append(rng.choice([lambda: on(t, rng.randrange(-1, 128), rng.uniform(-9, 200), rng.randrange(-1, 16)), lambda: off(t, rng.randrange(-1, 128), rng.randrange(-1, 16)),
                               lambda: val(t, rng.randrange(20), rng.choice([rng.uniform(-200, 200), float("nan"), 1e308])), lambda: midi(t, *[rng.randrange(256) for _ in range(3)])])())
    X, Y = z.run(400, evs, (400,))
    if not all(map(math.isfinite, X)) or peak(X) > 1:
        fails += 1
        print("FAIL  random events gave bad audio")
        break
check("random events are survived", z.status in (1, 4))
z.close()
print(f"SUMMARY  clap: FAIL={fails}")
sys.exit(bool(fails))

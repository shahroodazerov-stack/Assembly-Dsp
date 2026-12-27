#!/usr/bin/env python3
"""Drive the live performance layer under Xvfb: held polyphonic keys, auto-repeat,
MIDI input, pedal, WAV takes and sound slots. Needs Xvfb + xdotool (else SKIP)."""
import array, math, os, shutil, struct, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build/celluloid86"))
if not (shutil.which("Xvfb") and shutil.which("xdotool")):
    print("SKIP  perform smoke: Xvfb or xdotool not found")
    sys.exit(0)

tmp = tempfile.mkdtemp(prefix="celluloid_perf.")
num = next(n for n in range(120, 160) if not os.path.exists(f"/tmp/.X11-unix/X{n}"))
midi, pcm, player = (os.path.join(tmp, n) for n in ("midi", "pcm", "player"))
os.mkfifo(midi)
# Real-time-paced stand-in for aplay.
open(player, "w").write(f"""#!{sys.executable}
import os, time
out = open({pcm!r}, 'ab', 0); t = time.time(); n = 0
while True:
    b = os.read(0, 1536)
    if not b: break
    out.write(b); n += len(b)
    time.sleep(max(0, t + n / 192000 - time.time()))
""")
os.chmod(player, 0o755)
env = dict(os.environ, DISPLAY=f":{num}", HOME=tmp, CELLULOID_APLAY=player, CELLULOID_MIDI=midi)
fails = 0
procs = []


def pixels(x, y, w, h):
    """The window's pixels there, read from the X server"""
    import ctypes as C
    X = C.CDLL("libX11.so.6")
    for f in (X.XOpenDisplay, X.XGetImage):
        f.restype = C.c_void_p
    X.XDefaultRootWindow.argtypes = X.XCloseDisplay.argtypes = [C.c_void_p]
    X.XGetImage.argtypes = [C.c_void_p, C.c_ulong, C.c_int, C.c_int, C.c_uint, C.c_uint, C.c_ulong, C.c_int]
    X.XGetPixel.argtypes = [C.c_void_p, C.c_int, C.c_int]; X.XGetPixel.restype = C.c_ulong
    d = X.XOpenDisplay(f":{num}".encode())
    im = X.XGetImage(d, X.XDefaultRootWindow(d), x, y, w, h, ~0 & 0xFFFFFFFF, 2)
    out = [X.XGetPixel(im, i, j) for j in range(h) for i in range(w)]
    X.XCloseDisplay(d)
    return out


def check(name, ok, info=""):
    global fails
    fails += not ok
    print(f"{'PASS' if ok else 'FAIL'}  {name} {info}")


def xdo(*a):
    return subprocess.run(["xdotool", *map(str, a)], env=env, capture_output=True, text=True).stdout.strip()


def title():
    """[preset, playing bits, note, octave, live]"""
    return [int(x) for x in xdo("getwindowname", wid).split("|")[1].split()]


def tail(sec):
    size = os.path.getsize(pcm) & ~3
    n = min(size, int(sec * 48000) * 4)
    with open(pcm, "rb") as f:
        f.seek(size - n)
        return array.array("h", f.read(n))[::2]


def level(x, note):
    """Windowed single-bin DFT amplitude at a MIDI note."""
    w = 2 * math.pi * 440 * 2 ** ((note - 69) / 12) / 48000
    n = len(x)
    re = im = 0.0
    for i in range(0, n, 4):
        v = x[i] * (0.5 - 0.5 * math.cos(2 * math.pi * i / n))
        re += v * math.cos(w * i); im += v * math.sin(w * i)
    return 16 * math.hypot(re, im) / n


def events(name):
    """MIDI file -> [(seconds, status, data...)], track name"""
    b = open(os.path.join(tmp, name), "rb").read()
    assert b[:14] == b"MThd\0\0\0\6\0\0\0\1\3\xc0" and int.from_bytes(b[18:22], "big") == len(b) - 22, b[:22]
    i, t, out, label = 22, 0, [], ""
    while i < len(b):
        d = 0
        while True:
            d = d << 7 | b[i] & 127; i += 1
            if b[i - 1] < 128:
                break
        t += d / 1920
        if b[i] == 0xFF:
            if b[i + 1] == 3:
                label = b[i + 3:i + 3 + b[i + 2]].decode()
            out.append((t, 0xFF, b[i + 1])); i += 3 + b[i + 2]
        else:
            n = 2 if b[i] >> 4 in (12, 13) else 3
            out.append((t, *b[i:i + n])); i += n
    return out, label


def launch():
    global wid
    app = subprocess.Popen([BIN, "--ui"], env=env, cwd=tmp)
    procs.append(app)
    for _ in range(100):
        wid = xdo("search", "--onlyvisible", "--class", "Celluloid86").split("\n")[0]
        if wid:
            xdo("windowfocus", wid)
            if xdo("getwindowfocus", "-f") == wid:
                break
        time.sleep(0.1)
    else:
        sys.exit(f"FAIL  window did not take focus (app exit code {app.poll()})")
    time.sleep(0.3)
    return app


try:
    procs.append(subprocess.Popen(["Xvfb", f":{num}", "-screen", "0", "1280x800x24", "-noreset"], stderr=subprocess.DEVNULL))
    time.sleep(1)
    app = launch()
    # Sustained cue: strings (texture 1), so held notes keep sounding.
    xdo("key", "Right"); time.sleep(0.2)
    xdo("keydown", "a"); xdo("keydown", "g"); time.sleep(1.2)      # C4 + G4
    x = tail(0.5); c, g, off = level(x, 60), level(x, 67), level(x, 62)
    check("two held keys sound together", min(c, g) > 5 * off and min(c, g) > 50, f"C {c:.0f} G {g:.0f} D {off:.0f}")
    check("notes do not latch audition", title()[1] == 2, title())
    xdo("keyup", "g"); xdo("keyup", "a"); time.sleep(3)
    x = tail(0.5); c2, g2 = level(x, 60), level(x, 67)
    check("notes stop on key release", c2 < c / 4 and g2 < g / 4, f"C {c2:.0f} G {g2:.0f}")

    # Felt piano decays while held; a note re-struck by auto-repeat would not.
    xdo("key", "Left"); time.sleep(0.2)
    xdo("keydown", "a"); time.sleep(0.6); early = level(tail(0.3), 60)
    time.sleep(2.4); late = level(tail(0.3), 60); xdo("keyup", "a")
    check("auto-repeat does not re-strike a held note", 0 < late < early / 2, f"{early:.0f} -> {late:.0f}")
    xdo("keydown", "Right"); time.sleep(1.2); xdo("keyup", "Right"); time.sleep(0.2)
    check("server auto-repeat is active", title()[0] > 1, title())
    while title()[0] > 1:
        xdo("key", "Left"); time.sleep(0.05)

    # Drums switch: the A key plays the kick (a low, short hit) instead of the cue's C4.
    def strike():
        xdo("keydown", "a"); time.sleep(0.35); x = tail(0.3); xdo("keyup", "a"); time.sleep(2)
        return level(x, 60), max(level(x, n) for n in range(24, 45))
    c4, low = strike(); xdo("key", "Tab"); kc4, klow = strike(); xdo("key", "Tab"); b4, blow = strike()
    check("Tab turns the keys into drums and back", klow > 5 * low and klow > 5 * kc4 and b4 > 5 * blow,
          f"C4 {c4:.0f} {kc4:.0f} {b4:.0f} low {low:.0f} {klow:.0f} {blow:.0f}")

    fd = os.open(midi, os.O_WRONLY)
    send = lambda *b: os.write(fd, bytes(b))
    # Running status, interleaved real-time byte, SysEx, pedal down before release.
    send(0xF0, 0x7E, 0x40, 0xF7, 0x90, 64, 0xFE, 100, 71, 100, 0xB0, 64, 127, 0x90, 64, 0, 71, 0)
    time.sleep(1.2)
    e = level(tail(0.5), 64)
    check("MIDI note sustained by pedal", e > 50 and title()[2] == 71, f"E {e:.0f} {title()}")
    send(0xB0, 64, 0); time.sleep(3)
    e2 = level(tail(0.5), 64)
    check("pedal up releases", e2 < e / 4, f"E {e:.0f} -> {e2:.0f}")
    send(0x90, 60, 100, 0xE0, 127, 127); time.sleep(1)
    x = tail(0.4); c, d = level(x, 60), level(x, 62)
    check("pitch wheel up plays C two semitones higher", d > 4 * c, f"C {c:.0f} D {d:.0f}")
    send(0xE0, 0, 64); time.sleep(2)     # let the reverb and echo of the bent note fade
    x = tail(0.4); c, d = level(x, 60), level(x, 62)
    check("pitch wheel centred plays C again", c > 4 * d, f"C {c:.0f} D {d:.0f}")
    send(0x80, 60, 0); time.sleep(2.5)
    def peak(vel):
        send(0x90, 60, vel); time.sleep(0.9); p = level(tail(0.4), 60)
        send(0x80, 60, 0); time.sleep(2.5); return p
    # Channel 10 plays the drum kit over the cue, without a note end, and leaves the cue's own note alone.
    send(0x99, 36, 110); time.sleep(0.35)
    x = tail(0.7); k, c = level(x, 33), level(x, 60)
    check("MIDI channel 10 plays the drum kit", k > 300 and k > 10 * c, f"kick {k:.0f} C {c:.0f}")
    time.sleep(3); check("drum rings out", level(tail(0.3), 33) < 5)
    soft, loud = peak(25), peak(125)
    check("MIDI velocity reaches the engine", loud > 1.3 * soft, f"{soft:.0f} -> {loud:.0f}")
    send(0x90, 60, 100); time.sleep(0.8); a = level(tail(0.3), 60)
    os.close(fd); time.sleep(3)
    b = level(tail(0.3), 60)
    check("unplugging MIDI leaves no stuck note", b < a / 4, f"{a:.0f} -> {b:.0f}")

    xdo("key", "c"); time.sleep(0.3); xdo("keydown", "a"); time.sleep(0.5); xdo("keyup", "a"); time.sleep(0.5); xdo("key", "c"); time.sleep(0.5)
    take = os.path.join(tmp, "celluloid86-take-001.wav")
    d = open(take, "rb").read() if os.path.exists(take) else b"\0" * 48
    n = int.from_bytes(d[40:44], "little")
    check("take is a valid WAV", d[:4] == b"RIFF" and n == len(d) - 44 and n > 192000 * 0.8
          and int.from_bytes(d[4:8], "little") == n + 36 and any(d[44:]), f"{n} bytes")

    ev, label = events("celluloid86-take-001.mid")
    play = [e for e in ev if e[1] in (0x90, 0x80)]
    w = array.array("h", d[44:])[::2]
    power = lambda t: sum(v * v for v in w[max(0, int(t * 48000)):int((t + .03) * 48000)])
    at = play[0][0] if play else 0
    # Sound starts at the MIDI time: little just before it, plenty just after. Before may be pure silence.
    check("a take has a MIDI file in step with it", [e[1:3] for e in play] == [(0x90, 60), (0x80, 60)] and power(at + .1) > 9 * power(at - .03)
          and abs(ev[-1][0] - n / 192000) < 0.001 and ev[-1][1:] == (0xFF, 0x2F) and label == "Celluloid 86 cue 0001", f"{play} {power(at - .03)} {power(at)} {power(at + .1)} {label}")

    xdo("key", "v"); xdo("key", "shift+F3"); time.sleep(0.3)
    saved = title()[0]
    xdo("key", "Down"); time.sleep(0.3)
    moved = title()[0]
    xdo("key", "Escape"); app.wait(5)
    check("clean exit", app.returncode == 0)
    app = launch()
    xdo("key", "F3")
    for _ in range(50):     # a loaded machine may need longer than usual
        if title()[0] == saved:
            break
        time.sleep(0.1)
    check("slot survives a restart", saved != moved and title()[0] == saved, f"{saved} {moved} {title()[0]}")
    xdo("key", "F6"); time.sleep(0.3)
    check("empty slot is ignored", title()[0] == saved)
    xdo("key", "--delay", "10", "space", "space", "space"); time.sleep(0.4)
    check("quick taps all count", title()[1] & 1 == 1, title())
    xdo("key", "space"); time.sleep(0.3)
    xdo("key", "slash"); xdo("type", "--delay", "40", "choir ac"); time.sleep(0.4)
    check("typing in search neither plays nor records", title()[1] & 1 == 0 and title()[2] == 60 and not os.path.exists(take[:-5] + "2.wav"), title())
    xdo("key", "Escape")
    xdo("key", "Escape"); app.wait(5)

    # Second sound, set up by the slots: felt piano (cue 0) with the strings of the same scene.
    slot = lambda second, split, level: struct.pack("<I4B8b", 1, 0, second, split, level, *[0] * 8)
    with open(os.path.join(tmp, ".celluloid86"), "wb") as f:
        f.write(slot(2, 60, 100) + slot(2, 0, 100) + slot(2, 0, 0) + slot(0, 0, 0) + struct.pack("<I4B8b", 1, 0, 1, 60, 100, *[0] * 8) + struct.pack("<I4B8b", 2, 0, 0, 0, 0, *[0] * 8) + bytes(32))
    app = launch()
    fd = os.open(midi, os.O_WRONLY)
    rms = lambda x: math.sqrt(sum(v * v for v in x) / len(x))

    def held(key, note):
        """Level early and late in a held note, with the pedal keeping it, then after it is let go."""
        xdo("key", key); time.sleep(0.3)
        send(0xB0, 64, 127, 0x90, note, 100); time.sleep(0.8); a = rms(tail(0.3))
        send(0x80, note, 0); time.sleep(3); b = rms(tail(0.3))
        send(0xB0, 64, 0); time.sleep(3.2); return a, b, rms(tail(0.2))
    # The second sound is first made while the soft pedal is down: that must not stay with it.
    xdo("key", "F6"); time.sleep(0.3); send(0xB0, 67, 127, 0x90, 50, 100); time.sleep(0.3); send(0x80, 50, 0, 0xB0, 67, 0); time.sleep(3)
    high, low, both, mute, single = held("F2", 72), held("F2", 50), held("F3", 72), held("F4", 72), held("F5", 72)
    say = " ".join("/".join(f"{v:.0f}" for v in t) for t in (high, low, both, mute, single))
    check("split: strings below, piano from the split up", low[1] > 0.6 * low[0] > 50 and high[1] < 0.6 * high[0], say)
    check("layer: strings go on under the dying piano", both[1] > 3 * single[1] and both[0] > single[0])
    check("second level 0 leaves the main sound alone", 0.6 < mute[0] / single[0] < 1.6 and mute[1] < 2 * single[1])
    check("pedal up ends the second sound too", low[2] < low[1] / 4 and both[2] < both[1] / 4)
    xdo("key", "F2"); time.sleep(0.2); send(0xE0, 127, 127, 0x90, 50, 100); time.sleep(1.2)
    x = tail(0.4); check("the wheel bends the second sound", level(x, 52) > 4 * level(x, 50), f"{level(x, 50):.0f} {level(x, 52):.0f}")
    send(0xE0, 0, 64, 0x80, 50, 0); time.sleep(3)
    xdo("key", "F3"); xdo("key", "space"); time.sleep(3); a = rms(tail(0.3)); xdo("key", "space"); time.sleep(3.2); b = rms(tail(0.2))
    check("Play plays both and stops both", a > 2 * single[1] and b < a / 4, f"{a:.0f} {b:.0f}")
    xdo("key", "F3"); time.sleep(0.3); send(0xB0, 11, 0, 0x90, 50, 100); time.sleep(1); a = rms(tail(0.3))
    send(0x80, 50, 0); time.sleep(1); send(0xB0, 11, 127); time.sleep(2)
    check("expression turns the second sound down too", a < single[0] / 20, f"{a:.0f} {single[0]:.0f}")
    def let_go(pedal):
        """Level of a second-sound piano note (split, so it sounds alone) a while after the key is up."""
        xdo("key", "F6"); time.sleep(0.3); send(0xB0, 64, pedal, 0x90, 50, 100); time.sleep(0.8)
        send(0x80, 50, 0); time.sleep(1); v = rms(tail(0.3)); send(0xB0, 64, 0); time.sleep(2.5); return v, rms(tail(0.2))
    off, half = let_go(0), let_go(64)
    check("half pedal reaches the second sound", half[0] > 3 * off[0] and half[1] < half[0] / 3, f"{off} {half}")
    def level_of(key):
        xdo("key", key); time.sleep(0.3); send(0x90, 50, 100); time.sleep(0.8); v = rms(tail(0.5)); send(0x80, 50, 0); time.sleep(3); return v
    main_piano, second_piano = level_of("F5"), level_of("F6")
    check("a soft pedal held when the second sound began does not stay", second_piano > 0.8 * main_piano, f"{second_piano:.0f} {main_piano:.0f}")
    # Nothing was recording: the last phrase is still there, second sound, kit, pedal and bend included.
    time.sleep(11); xdo("key", "F2"); time.sleep(0.3); size = os.path.getsize(pcm)
    send(0xB0, 64, 127, 0x90, 50, 100, 72, 90); time.sleep(0.5); send(0x99, 38, 100, 0xE0, 0, 96); time.sleep(0.5)
    send(0x80, 50, 0, 72, 0, 0xB0, 64, 0, 0xE0, 0, 64); time.sleep(1); xdo("key", "i"); time.sleep(0.4)
    def at(x, y, *then):
        xdo("mousemove", "--window", wid, x, y, *then); time.sleep(0.15)
    two = os.path.join(tmp, "celluloid86-idea-002.mid"); once = not os.path.exists(two)
    at(843, 24, "click", 1); time.sleep(0.3)
    check("one press saves one file, and the button saves one too", once and os.path.exists(two) and not os.path.exists(two.replace("002", "003")))
    ev, _ = events("celluloid86-idea-001.mid")
    seen = [e[1:] for e in ev if e[1] != 0xFF]
    want = [(0xC0, 0), (0xC1, 48), (0x90, 72, 90), (0x91, 50, 100), (0x99, 38, 100), (0x89, 38, 0), (0xE0, 0, 96), (0x80, 72, 0), (0x81, 50, 0), (0xB0, 64, 0), (0xB1, 64, 0)]
    hit = {e[1:3]: e[0] for e in ev}
    check("the last phrase is saved without recording", all(e in seen for e in want) and sum(e[0] >> 4 == 9 for e in seen) == 3
          and seen.index((0xB0, 64, 127)) < seen.index((0x90, 72, 90)), seen)
    check("its timing is what was played", hit[(0x90, 72)] < 0.02 and 0.4 < hit[(0x99, 38)] < 0.65 and 0.9 < hit[(0x80, 72)] < 1.25 and 0.05 < hit[(0x89, 38)] - hit[(0x99, 38)] < 0.07, hit)
    p = os.path.join(tmp, "again.wav")
    r = subprocess.run([BIN, "--render", p, "--midi", os.path.join(tmp, "celluloid86-idea-001.mid"), "--preset", "0", "--parts", "auto"], capture_output=True, text=True)
    check("and plays back with the same sounds", r.returncode == 0 and "Channel 1: 0000" in r.stdout and "Channel 2: 0001" in r.stdout and "drum" in r.stdout, r.stdout)
    xdo("key", "F3"); time.sleep(0.2)
    # Export with the pedal down and expression off (neither belongs in the file): exactly the two cues, the strings at their trimmed level (peaks above 27,000 are bent).
    # A held note keeps the second sound running while expression goes down: that must not carry into the file.
    send(0x90, 50, 100, 0xB0, 64, 127, 0x80, 50, 0); time.sleep(0.5); send(0xB0, 11, 0); time.sleep(0.5); xdo("key", "p"); out = os.path.join(tmp, "celluloid86-0000.wav")
    pcm16 = lambda p: array.array("h", open(p, "rb").read()[44:])
    for _ in range(80):
        if os.path.exists(out) and os.path.getsize(out) == 1152044:
            break
        time.sleep(0.1)
    parts = []
    for cue in (0, 1):
        p = os.path.join(tmp, f"part{cue}.wav")
        subprocess.run([BIN, "--render", p, "--preset", str(cue), "--note", str(title()[2]), "--velocity", "108", "--gate-ms", "4200", "--duration", "6"], check=True, stdout=subprocess.DEVNULL)
        parts.append(pcm16(p))
    got = pcm16(out); send(0xB0, 64, 0, 0xB0, 11, 127)
    worst = max((abs(g - x - y * 23100 / 32768) for g, x, y in zip(got, *parts) if abs(g) < 26900), default=99) if len(got) == len(parts[0]) else -1
    check("export holds both sounds", 0 <= worst < 3, f"off by {worst:.1f} of 32768")
    xdo("key", "shift+F9"); time.sleep(0.3)
    check("a slot keeps the second sound", open(os.path.join(tmp, ".celluloid86"), "rb").read()[112:120] == slot(2, 0, 100)[:8])

    # The same from the window: L steps the sound, then the split (click, wheel) and the level (drag).
    xdo("key", "F5"); time.sleep(0.2); at(677, 476, "click", 1, "click", 5)      # hidden without a second sound: nothing to hit
    xdo("key", "l"); xdo("key", "l"); at(677, 476, "click", 1); at(677, 476, "click", 5)
    at(752, 476, "mousedown", 1); at(777, 476); xdo("mouseup", 1); at(594, 221, "click", 4); xdo("key", "shift+F9"); time.sleep(0.3)
    got = open(os.path.join(tmp, ".celluloid86"), "rb").read()[112:120]
    check("second sound controls in the window", got == slot(2, 59, 50)[:8], list(got))
    full = pixels(178, 728, 8, 6)                              # F9, just saved: it is what sounds
    xdo("key", "1"); xdo("key", "equal"); time.sleep(0.4); changed = pixels(178, 728, 8, 6)
    xdo("key", "shift+F9"); time.sleep(0.4)
    check("the saved sound that is playing is filled in", full != changed and pixels(178, 728, 8, 6) == full)
    send(0xC0, 5); time.sleep(0.4); six = title()[0]; send(0xC0, 0); time.sleep(0.4); two = title()[0]
    send(0xC9, 5, 0xC0, 7); time.sleep(0.4)
    check("program change 1..8 recalls My sounds; the kit's and empty slots change nothing", (six, two, title()[0]) == (1, 0, 0), (six, two, title()[0]))
    # A player that ends (a speaker was unplugged) stops Play, and the next Play starts a new one.
    xdo("key", "space"); time.sleep(0.6); live = title()[4]
    subprocess.run(["pkill", "-P", str(app.pid)]); time.sleep(0.6); stopped = title()
    xdo("key", "space"); time.sleep(0.6); again = title(); xdo("key", "space"); time.sleep(0.2)
    check("sound comes back after the player ends", live == 1 and (stopped[1], stopped[4]) == (0, 0) and (again[1] & 1, again[4]) == (1, 1), (live, stopped, again))
    # Sliding the mouse over the piano plays each key; lower on the key is louder.
    idle = pixels(420, 676, 80, 20)
    xdo("keydown", "shift"); time.sleep(0.4); down = pixels(420, 676, 80, 20)
    xdo("keyup", "shift"); time.sleep(0.4)
    check("a held pedal is shown above the piano", down != idle and pixels(420, 676, 80, 20) == idle)
    xdo("key", "p"); time.sleep(3)                             # export: the status line's dot and text turn green
    px = [(v >> 16 & 255, v >> 8 & 255) for v in pixels(980, 14, 110, 20)]
    check("a finished export says Saved, not failed", any(g > r + 60 for r, g in px) and not any(r > g + 90 for r, g in px))
    time.sleep(11); was = {f for f in os.listdir(tmp) if "idea" in f}
    at(530, 768, "mousedown", 1); at(583, 700); xdo("mouseup", 1); time.sleep(0.5); xdo("key", "i"); time.sleep(0.5)
    new = sorted({f for f in os.listdir(tmp) if "idea" in f} - was)
    on = [e[2:] for e in events(new[-1])[0] if e[1] == 0x90][-2:] if new else []   # the phrase may still hold earlier notes
    check("a slide over the piano plays both keys, louder lower down", [n % 12 for n, _ in on] == [0, 2] and on[0][1] > 100 > 80 > on[1][1], on)
    os.close(fd); xdo("key", "Escape"); app.wait(5); check("clean exit with a second sound", app.returncode == 0)

    # The program opens with the sound it was closed with. A damaged file changes nothing.
    def reopen():
        p = launch(); time.sleep(0.2); cue = title()[0]
        xdo("key", "shift+F9"); time.sleep(0.3); got = open(os.path.join(tmp, ".celluloid86"), "rb").read()[112:128]
        return p, cue, got
    last = os.path.join(tmp, ".celluloid86.last"); was = open(last, "rb").read(); p, cue, got = reopen()
    check("the last sound is back after a restart", len(was) == 16 and was[5] and got == was and cue + 1 == was[0] + 256 * was[1], (list(was), list(got)))
    p.terminate(); p.wait(); open(last, "wb").write(b"\xff" * 16); p, cue, got = reopen(); check("a damaged file opens the first cue", cue == 0 and got[8:] == bytes(8), list(got))
    xdo("key", "Escape"); p.wait(5)
finally:
    for p in reversed(procs):
        if p.poll() is None:
            p.terminate(); p.wait()                # lets Xvfb remove its lock
    shutil.rmtree(tmp, ignore_errors=True)
print(f"SUMMARY  perform smoke: FAIL={fails}")
sys.exit(bool(fails))

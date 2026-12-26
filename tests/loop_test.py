#!/usr/bin/env python3
"""Looper under Xvfb: seam, repeats, layers from another cue, their timing, undo, stop. Needs Xvfb + xdotool (else SKIP)."""
import os, sys
try:
    import numpy as np
except ImportError:
    print("SKIP  loop: numpy not found"); sys.exit(0)
# The harness of perform_smoke.py, without its checks.
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "perform_smoke.py")).read()
exec(src[:src.index("\ntry:\n")])


def heard(sec):
    size = os.path.getsize(pcm) & ~3
    n = min(size, int(sec * 48000) * 4)
    with open(pcm, "rb") as f:
        f.seek(size - n); return np.frombuffer(f.read(n), "<i2").astype(int)[::2]


def play_for(sec):
    """Wait until `sec` more seconds of sound have been played. A busy machine plays late, so the clock cannot tell."""
    goal = os.path.getsize(pcm) + int(sec * 192000); end = time.time() + 3 * sec + 5
    while os.path.getsize(pcm) < goal and time.time() < end:
        time.sleep(0.05)


def period(x):
    """Length after which the sound repeats, in frames, and the largest difference."""
    return min((int(np.abs(x[n:] - x[:-n]).max()), n) for n in range(384 * 60, len(x) - 24000, 384))[::-1]


try:
    procs.append(subprocess.Popen(["Xvfb", f":{num}", "-screen", "0", "1280x800x24", "-noreset"], stderr=subprocess.DEVNULL))
    time.sleep(1); app = launch(); fd = os.open(midi, os.O_WRONLY)
    send = lambda *b: os.write(fd, bytes(b))
    xdo("key", "comma"); time.sleep(0.5)
    send(0x90, 60, 100); time.sleep(0.5); send(0x80, 60, 0, 0x90, 67, 100); time.sleep(0.5); send(0x80, 67, 0); time.sleep(0.5); send(0x90, 64, 90)
    time.sleep(0.3); xdo("key", "comma"); time.sleep(0.2); send(0x80, 64, 0); time.sleep(12)
    x = heard(5); n, d = period(x); first = x
    check("the phrase repeats exactly, starting with its first note", d <= 2 and 1.7 < n / 48000 < 2.2 and x.max() > 1000, f"{n / 48000:.3f} s, off by {d}")
    jump = np.abs(np.diff(x, 2)); seam = jump.max() / np.sort(jump)[-200]
    check("no click at the seam", seam < 3, f"{seam:.2f}")

    # Another cue on top: only the new layer may differ.
    xdo("key", "Right"); xdo("key", "comma"); time.sleep(0.3); check("changing the cue leaves the loop alone", period(heard(5))[1] <= 2)
    before = os.path.getsize(pcm); send(0x99, 38, 110); time.sleep(0.3); xdo("key", "comma"); play_for(n / 48000 * 3 + 1)

    whole = np.fromfile(pcm, "<i2").astype(int)[::2]; at = before // 4
    ref = whole[at - n:at]; rest = whole[at:at + 3 * n] - np.resize(ref, 3 * n)
    on = [int(np.argmax(np.abs(rest[a:a + n]) > 300)) + a for a in (0, n - 6000)]
    check("a layer repeats in time with what was heard", abs(on[1] - on[0] - (n - 3072)) < 100, f"{on} {n}")
    # The limiter releases over 0.4 s, so it needs a round or two after the layer ends before rounds match.
    play_for(n / 48000 * 2 + 1); two = heard(5); check("both layers repeat", period(two)[1] <= 8 and period(two)[0] == n, period(two))

    xdo("key", "slash"); xdo("key", "a"); xdo("key", "BackSpace"); xdo("key", "Escape"); time.sleep(0.3)
    whole = heard(1.2 * n / 48000 + 0.1)[-n:]
    same = lambda a, b: min(np.abs(np.roll(a, k) - b).max() for k in range(0, n, 384))
    check("Backspace in the search leaves the loop alone", same(whole, two[-n:]) <= 2)
    xdo("key", "shift+2"); play_for(n / 48000 * 2 + 0.5)
    check("Shift+2 mutes the second layer", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("key", "shift+2"); play_for(n / 48000 * 2 + 0.5)
    check("and brings it back", same(heard(n / 48000)[-n:], two[-n:]) <= 8)
    xdo("mousemove", "319", "253", "click", "1"); play_for(n / 48000 * 2 + 0.5)    # the "2" button on the scope
    check("the layer button mutes it too", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("mousemove", "319", "253", "click", "1"); play_for(n / 48000 * 2 + 0.5)
    # The limiter of the two layers lets go over a few time constants: wait them out.
    xdo("key", "BackSpace"); play_for(n / 48000 + 2.5)
    check("undo brings the first phrase back", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("key", "shift+BackSpace"); play_for(n / 48000 * 2 + 0.5)
    check("Shift+Backspace brings the layer back", same(heard(n / 48000)[-n:], two[-n:]) <= 8)
    xdo("key", "BackSpace"); play_for(n / 48000 + 2.5)
    check("and it can be removed again", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("key", "BackSpace"); time.sleep(8); xdo("key", "shift+BackSpace"); play_for(n / 48000 * 2 + 0.5)
    check("even the only layer comes back", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("key", "period"); time.sleep(1.5); size = os.path.getsize(pcm); time.sleep(0.5)
    check("stop is silent and frees the player", os.path.getsize(pcm) == size and abs(heard(0.01)[-1]) < 200, heard(0.01)[-1])
    xdo("key", "period"); play_for(n / 48000 + 1); check("and starts again", same(heard(n / 48000)[-n:], first[-n:]) <= 2)

    # A take started while the loop plays holds the loop.
    xdo("key", "c"); play_for(n / 48000 + 0.5); xdo("key", "c"); time.sleep(0.3)
    w = np.fromfile(os.path.join(tmp, "celluloid86-take-001.wav"), "<i2")[22:].astype(int)[::2]
    check("a take includes the loop", same(w[:n], first[-n:]) <= 2)
    # The same with the mouse. In the stopped loop the Stop button is gone, and the first button plays.
    click = lambda x: (xdo("mousemove", "--window", wid, x, 221, "click", 1), time.sleep(0.2))
    grows = lambda: (time.sleep(1.5), os.path.getsize(pcm), time.sleep(0.5), os.path.getsize(pcm))[1::2]
    click(687); a, b = grows(); click(687); c, d = grows(); click(594); play_for(n / 48000 + 1); again = same(heard(n / 48000)[-n:], first[-n:])
    check("the window's buttons stop and start the loop", a == b == c == d and again <= 2, (a, b, c, d, again))
    # Saving writes one WAV per layer; after a restart an empty loop opens them again.
    xdo("key", "comma"); time.sleep(0.1); send(0x99, 38, 110); time.sleep(0.3); xdo("key", "comma"); play_for(n / 48000 * 3 + 1); two = heard(n / 48000)[-n:]
    click(823); time.sleep(0.5)
    names = [os.path.join(tmp, f"celluloid86-loop-001-{k}.wav") for k in (1, 2, 3)]
    stems = [np.fromfile(f, "<i2")[22:].astype(int)[::2] for f in names[:2]]
    check("every layer is saved, sound for sound", [len(s) for s in stems] == [n, n] and not os.path.exists(names[2]) and same(stems[0], first[-n:]) <= 2 and np.abs(stems[1]).max() > 1000)
    xdo("key", "Escape"); app.wait(5); app = launch(); os.close(fd); fd = os.open(midi, os.O_WRONLY)
    xdo("key", "semicolon"); time.sleep(0.5); check("an empty loop saves nothing", len([f for f in os.listdir(tmp) if "loop" in f]) == 2)
    # Bad files must not open: cut short, too long, another format. The newest number is tried.
    good = open(names[0], "rb").read(); bad = os.path.join(tmp, "celluloid86-loop-002-1.wav")
    for b in (good[:-1536], good[:40] + b"\xff\xff\xff\xff" + good[44:], good[:22] + b"\1" + good[23:], good[:20]):
        open(bad, "wb").write(b); size = os.path.getsize(pcm); xdo("key", "period"); time.sleep(0.4)
        check("a damaged loop stays closed", os.path.getsize(pcm) == size and app.poll() is None)
    os.remove(bad); click(687); play_for(n / 48000 * 3 + 0.5)
    check("the last saved loop opens again", same(heard(n / 48000)[-n:], two) <= 8, same(heard(n / 48000)[-n:], two))
    xdo("key", "BackSpace"); play_for(n / 48000 + 2); check("with its layers", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    # Nine loud layers stay below full scale.
    for k in range(9):
        xdo("key", "comma"); time.sleep(0.1); send(0x90, 40 + 5 * k, 127, 45 + 5 * k, 127); time.sleep(0.4); send(0x80, 40 + 5 * k, 0, 45 + 5 * k, 0); xdo("key", "comma"); time.sleep(0.1)
    play_for(n / 24000); x = heard(4)
    check("nine layers on top stay clean of clipping", 15000 < np.abs(x).max() < 32000 and app.poll() is None, np.abs(x).max())
    for k in range(9):
        xdo("key", "BackSpace"); time.sleep(0.05)
    size = 0                                         # long reverbs of the live notes die away first
    for _ in range(60):
        if os.path.getsize(pcm) == size:
            break
        size = os.path.getsize(pcm); time.sleep(0.5)
    check("undoing everything empties the loop", os.path.getsize(pcm) == size and app.poll() is None)

    # Metronome: tempo by tapping, first beat stressed.
    def beats(at, end=None, floor=3500):
        """Frame and strength of every click from frame `at` on; the notes below reach 2,000, a click 5,000"""
        x = np.abs(np.fromfile(pcm, "<i2").astype(int)[2 * at:end and 2 * end:2]); out = []; i = 0
        while (hit := np.flatnonzero(x[i:i + 200000] > floor)).size:
            i += int(hit[0]); out.append((at + i, int(x[i:i + 200].max()))); i += 4000
        return out
    now = lambda: os.path.getsize(pcm) // 4
    t = time.time()
    for k in range(6):
        time.sleep(max(0, t + 0.4 * k - time.time())); xdo("key", "backslash")
    time.sleep(1); at = now(); time.sleep(4); b = beats(at); gap = np.diff([p for p, _ in b])
    beat = gap.mean(); bpm = round(2880000 / beat); loud = [k for k, (_, v) in enumerate(b) if v > 7000]
    check("tapping sets the metronome", 140 < bpm < 160 and gap.max() - gap.min() < 40 and set(np.diff(loud)) == {4}, f"{bpm} {gap.min()}..{gap.max()} {loud}")

    # Loops are whole 8 ms blocks, so one beat may stretch by up to half of one.
    # A phrase played to it closes on the bar line, and loop and metronome never drift apart.
    xdo("key", "comma"); time.sleep(0.2); start = now()
    def play(beat_no, *msg):                          # press when the player hears that beat: 64 ms after it was made
        while now() < b[-1][0] + beat_no * beat + 3072:
            time.sleep(0.001)
        send(*msg)
    b = beats(now() - 30000); first_beat = 2
    play(first_beat, 0x90, 36, 30); play(first_beat + 3, 0x80, 36, 0, 0x90, 43, 30); play(first_beat + 6, 0x80, 43, 0); xdo("key", "comma")
    time.sleep(beat / 48000 * 26); all_ = beats(start); gap = np.diff([p for p, _ in all_])
    check("the metronome stays even while the loop closes and repeats", gap.max() - gap.min() < 200, f"{gap.min()}..{gap.max()}")
    xdo("key", "apostrophe"); time.sleep(beat / 48000 * 17 + 1); x = heard(beat / 48000 * 17); n, d = period(x)
    check("the loop is two bars long and free of clicks", d <= 2 and abs(n - 8 * beat) < 200 and np.abs(x).max() < 3000, f"{n / beat:.3f} beats, off by {d}, peak {np.abs(x).max()}")
    xdo("key", "c"); time.sleep(0.3); xdo("key", "apostrophe"); time.sleep(2); xdo("key", "c"); time.sleep(0.3)
    w = np.fromfile(os.path.join(tmp, "celluloid86-take-002.wav"), "<i2")[22:].astype(int)
    check("a take does not hold the metronome", np.abs(w).max() < 3000, np.abs(w).max())
    xdo("key", "BackSpace"); time.sleep(8)

    # A saved idea has the tempo and starts on the bar.
    b = beats(now() - 60000); play(2, 0x90, 60, 90); play(3, 0x80, 60, 0); xdo("key", "i"); time.sleep(0.4)
    ev, _ = events("celluloid86-idea-001.mid"); raw = open(os.path.join(tmp, "celluloid86-idea-001.mid"), "rb").read()
    on, off = ([e[0] * 2 for e in ev if e[1] == s][0] for s in (0x90, 0x80)); us = int.from_bytes(raw[26:29], "big")
    check("a saved idea keeps tempo and beats", abs(us - 60e6 / bpm) < 2 and abs(on - round(on)) < 0.12 and abs(off - on - 1) < 0.12, f"{us} {on:.3f} {off:.3f}")
    # The same controls with the mouse: wheel +5, arrow -1, one more beat per bar, then off.
    press = lambda x, b=1: (xdo("mousemove", "--window", wid, x, 402, "click", b), time.sleep(0.2))
    press(690, 4); press(634); press(857); time.sleep(9); at = now(); time.sleep(5); b = beats(at); gap = np.diff([p for p, _ in b]).mean()
    loud = [k for k, (_, v) in enumerate(b) if v > 7000]
    check("tempo and beats follow the window's controls", round(2880000 / gap) == bpm + 4 and set(np.diff(loud)) == {5}, f"{2880000 / gap:.1f} {loud}")
    press(564); size = 0
    for _ in range(60):
        if now() == size:
            break
        size = now(); time.sleep(0.5)
    check("the metronome stops", now() == size and app.poll() is None)
finally:
    for p in reversed(procs):
        if p.poll() is None:
            p.terminate(); p.wait()
    shutil.rmtree(tmp, ignore_errors=True)
print(f"SUMMARY  loop: FAIL={fails}")
sys.exit(fails > 0)

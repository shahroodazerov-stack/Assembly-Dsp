#!/usr/bin/env python3
"""Arpeggiator under Xvfb: order, speed, metronome grid, release, MIDI log. Needs Xvfb + xdotool (else SKIP)."""
import os, sys
# The harness of perform_smoke.py, without its checks.
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "perform_smoke.py")).read()
exec(src[:src.index("\ntry:\n")])


def saved(n):
    """Note-ons of idea file n: [(seconds, note)]; also checks every note ends"""
    ev, _ = events(f"celluloid86-idea-{n:03}.mid")
    on = [(e[0], e[2]) for e in ev if e[1] == 0x90]
    off = [e[2] for e in ev if e[1] == 0x80]
    return on, sorted(off) == sorted(p for _, p in on)


def play(n, mode_presses, *keys):
    for _ in range(mode_presses):
        xdo("key", "grave")
    send(*[b for k in keys for b in (0x90, k, 100)]); time.sleep(2.0)
    send(*[b for k in keys for b in (0x80, k, 0)]); time.sleep(0.3)
    xdo("key", "i"); time.sleep(0.4)
    on, ends = saved(n)
    size = -1                                        # wait for silence, so the next phrase starts over
    for _ in range(80):
        if os.path.getsize(pcm) == size:
            break
        size = os.path.getsize(pcm); time.sleep(0.5)
    return [p for _, p in on], [t for t, _ in on], ends


try:
    procs.append(subprocess.Popen(["Xvfb", f":{num}", "-screen", "0", "1280x800x24", "-noreset"], stderr=subprocess.DEVNULL))
    time.sleep(1); app = launch(); fd = os.open(midi, os.O_WRONLY)
    send = lambda *b: os.write(fd, bytes(b))
    time.sleep(0.5)
    p, t, ends = play(1, 1, 67, 60, 64)
    step = [b - a for a, b in zip(t, t[1:])]
    check("up: lowest to highest, eighths at 100 bpm", p[:6] == [60, 64, 67] * 2 and all(abs(s - 0.3) < 0.02 for s in step) and ends, f"{p} {step[:4]}")
    check("and it is heard", max(map(abs, tail(os.path.getsize(pcm) / 192000))) > 1000)
    p, t, ends = play(2, 1, 67, 60, 64)
    check("down", p[:6] == [67, 64, 60] * 2 and ends, p)
    p, t, ends = play(3, 1, 67, 60, 64)
    check("up and down, ends not repeated", p[:5] == [60, 64, 67, 64, 60] and ends, p)
    xdo("key", "grave")                               # off
    xdo("key", "shift+grave"); xdo("key", "shift+grave")   # 4 per beat
    xdo("key", "apostrophe"); time.sleep(0.5)         # metronome
    p, t, ends = play(4, 1, 60, 64)
    t = [x * 120 / 100 for x in t]                    # the file is at the metronome's 100 bpm, events() assumes 120
    check("four per beat on the metronome", p[:4] == [60, 64, 60, 64] and all(abs((b - a) - 0.15) < 0.02 for a, b in zip(t, t[1:])) and abs(t[0] / 0.15 - round(t[0] / 0.15)) < 0.1, f"{t[:5]}")
    check("released keys stop it", p and t[-1] < 2.8, t[-3:])
    xdo("key", "apostrophe")
    xdo("key", "grave"); xdo("key", "grave"); xdo("key", "grave")   # back to off
    p, t, ends = play(5, 0, 60, 64)
    check("off: notes sound together as before", p == [60, 64] and ends and app.poll() is None, p)
    def velocity(n):
        xdo("key", "i"); time.sleep(0.4)
        ev, _ = events(f"celluloid86-idea-{n:03}.mid")
        return [e[3] for e in ev if e[1] == 0x90]

    def quiet():
        size = -1
        for _ in range(80):
            if os.path.getsize(pcm) == size:
                break
            size = os.path.getsize(pcm); time.sleep(0.5)
    quiet(); send(0xB0, 67, 127, 0x90, 60, 100); time.sleep(0.3); send(0xB0, 67, 0, 0x90, 62, 100); time.sleep(0.3)
    send(0x80, 60, 0, 0x80, 62, 0); v = velocity(6)
    check("the MIDI soft pedal softens only while it is down", v == [63, 100], v)
    quiet(); xdo("keydown", "ctrl"); xdo("keydown", "a"); time.sleep(0.3); xdo("keyup", "a"); xdo("keyup", "ctrl"); time.sleep(0.3)
    xdo("keydown", "a"); time.sleep(0.3); xdo("keyup", "a"); v = velocity(7)
    check("Left Ctrl is a soft pedal for the computer keys", len(v) == 2 and v[0] == 68 and v[1] == 108, v)
    quiet()
    for at in ((338, 402), (455, 402)):               # the buttons: arp up, then 4 -> 1 per beat
        xdo("mousemove", *map(str, at), "click", "1"); time.sleep(0.3)
    p, t, ends = play(8, 0, 67, 60)
    step = [b - a for a, b in zip(t, t[1:])]
    check("mouse: up, one per beat", p[:3] == [60, 67, 60] and all(abs(s - 0.6) < 0.03 for s in step) and ends, f"{p} {step[:3]}")

    quiet()                                           # arp is still up, one per beat
    xdo("keydown", "ctrl"); xdo("key", "grave"); xdo("keyup", "ctrl"); time.sleep(0.3)   # two octaves
    send(0x90, 60, 100, 0x90, 64, 100); time.sleep(2.7); send(0x80, 60, 0, 0x80, 64, 0); time.sleep(0.3)
    xdo("key", "i"); time.sleep(0.4); on, ends = saved(9)
    check("Ctrl+grave adds an octave", [p for _, p in on][:5] == [60, 64, 72, 76, 60] and ends, [p for _, p in on])
    quiet()
    xdo("mousemove", "485", "402", "click", "1"); time.sleep(0.3)   # the range button: 2 -> 3 octaves
    xdo("mousemove", "429", "402", "click", "1"); time.sleep(0.3)   # and 2 per beat, so all six notes fit
    p, t, ends = play(10, 0, 67, 60)
    check("mouse: three octaves", p[:6] == [60, 67, 72, 79, 84, 91] and ends, p)
finally:
    for pr in reversed(procs):
        if pr.poll() is None:
            pr.terminate(); pr.wait()
    shutil.rmtree(tmp, ignore_errors=True)
print(f"SUMMARY  arp: FAIL={fails}")
sys.exit(fails > 0)

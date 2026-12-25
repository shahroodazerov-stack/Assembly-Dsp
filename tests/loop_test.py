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
    before = os.path.getsize(pcm); send(0x99, 38, 110); time.sleep(0.3); xdo("key", "comma"); time.sleep(n / 48000 * 3 + 1)

    whole = np.fromfile(pcm, "<i2").astype(int)[::2]; at = before // 4
    ref = whole[at - n:at]; rest = whole[at:at + 3 * n] - np.resize(ref, 3 * n)
    on = [int(np.argmax(np.abs(rest[a:a + n]) > 300)) + a for a in (0, n - 6000)]
    check("a layer repeats in time with what was heard", abs(on[1] - on[0] - (n - 3072)) < 100, f"{on} {n}")
    time.sleep(1); two = heard(5); check("both layers repeat", period(two)[1] <= 8 and period(two)[0] == n, period(two))

    xdo("key", "slash"); xdo("key", "a"); xdo("key", "BackSpace"); xdo("key", "Escape"); time.sleep(0.3)
    whole = heard(1.2 * n / 48000 + 0.1)[-n:]
    same = lambda a, b: min(np.abs(np.roll(a, k) - b).max() for k in range(0, n, 384))
    check("Backspace in the search leaves the loop alone", same(whole, two[-n:]) <= 2)
    xdo("key", "BackSpace"); time.sleep(n / 48000 + 0.8)
    check("undo brings the first phrase back", same(heard(n / 48000)[-n:], first[-n:]) <= 2)
    xdo("key", "period"); time.sleep(1.5); size = os.path.getsize(pcm); time.sleep(0.5)
    check("stop is silent and frees the player", os.path.getsize(pcm) == size and abs(heard(0.01)[-1]) < 200, heard(0.01)[-1])
    xdo("key", "period"); time.sleep(n / 48000 + 1); check("and starts again", same(heard(n / 48000)[-n:], first[-n:]) <= 2)

    # A take started while the loop plays holds the loop.
    xdo("key", "c"); time.sleep(n / 48000 + 0.5); xdo("key", "c"); time.sleep(0.3)
    w = np.fromfile(os.path.join(tmp, "celluloid86-take-001.wav"), "<i2")[22:].astype(int)[::2]
    check("a take includes the loop", same(w[:n], first[-n:]) <= 2)
    # The same with the mouse. In the stopped loop the Stop button is gone, and the first button plays.
    click = lambda x: (xdo("mousemove", "--window", wid, x, 221, "click", 1), time.sleep(0.2))
    grows = lambda: (time.sleep(1.5), os.path.getsize(pcm), time.sleep(0.5), os.path.getsize(pcm))[1::2]
    click(755); a, b = grows(); click(755); c, d = grows(); click(660); time.sleep(n / 48000 + 1); again = same(heard(n / 48000)[-n:], first[-n:])
    check("the window's buttons stop and start the loop", a == b == c == d and again <= 2, (a, b, c, d, again))
    # Nine loud layers stay below full scale.
    for k in range(9):
        xdo("key", "comma"); time.sleep(0.1); send(0x90, 40 + 5 * k, 127, 45 + 5 * k, 127); time.sleep(0.4); send(0x80, 40 + 5 * k, 0, 45 + 5 * k, 0); xdo("key", "comma"); time.sleep(0.1)
    time.sleep(n / 24000); x = heard(4)
    check("nine layers on top stay clean of clipping", 15000 < np.abs(x).max() < 32000 and app.poll() is None, np.abs(x).max())
    for k in range(9):
        xdo("key", "BackSpace"); time.sleep(0.05)
    size = 0                                         # long reverbs of the live notes die away first
    for _ in range(60):
        if os.path.getsize(pcm) == size:
            break
        size = os.path.getsize(pcm); time.sleep(0.5)
    check("undoing everything empties the loop", os.path.getsize(pcm) == size and app.poll() is None)
finally:
    for p in reversed(procs):
        if p.poll() is None:
            p.terminate(); p.wait()
    shutil.rmtree(tmp, ignore_errors=True)
print(f"SUMMARY  loop: FAIL={fails}")
sys.exit(fails > 0)

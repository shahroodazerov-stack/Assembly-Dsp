#!/usr/bin/env python3
"""The plugin's own window: embedded in a host window, both directions, many opens. Needs Xvfb, xdotool and libX11."""
import ctypes as C, os, shutil, struct, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DISP = os.environ.get("XVFB_DISPLAY", ":87")
W, H = 1300, 960
if "DISPLAY" not in os.environ or os.environ["DISPLAY"] != DISP:      # the window reads /proc/self/environ, so DISPLAY must be there from the start
    if not shutil.which("Xvfb") or not shutil.which("xdotool"):
        sys.exit("SKIP  needs Xvfb and xdotool")
    home = os.path.join(os.environ.get("TMPDIR", "/tmp"), f"clapgui{os.getpid()}")
    os.makedirs(home)
    auth = os.path.join(home, ".Xauthority")                             # a server that asks for a password, as many desktops do
    with open(auth, "wb") as f:
        f.write(struct.pack(">H", 256) + b"".join(struct.pack(">H", len(x)) + x for x in (
            os.uname().nodename.encode(), DISP[1:].encode(), b"MIT-MAGIC-COOKIE-1", os.urandom(16))))
    xv = subprocess.Popen(["Xvfb", DISP, "-auth", auth, "-screen", "0", f"{W}x{H}x24", "-nolisten", "tcp"], stderr=subprocess.DEVNULL)
    time.sleep(1)
    try:
        rc = subprocess.run([sys.executable, *sys.argv], env={**os.environ, "DISPLAY": DISP, "HOME": home, "XAUTHORITY": auth}).returncode
        shutil.rmtree(home)
    finally:
        xv.terminate()
    sys.exit(rc)

src = open(os.path.join(ROOT, "tests/clap_test.py")).read().split("\na = Inst(active=False)")[0]      # the host half of clap_test.py
os.chdir(ROOT)
exec(compile(src, "clap_test.py", "exec"))

Gui = struct("Gui", ("is_api", fn(B, P, S, B)), ("pref", fn(B, P, C.POINTER(S), C.POINTER(B))), ("create", fn(B, P, S, B)), ("destroy", fn(None, P)),
             ("scale", fn(B, P, F64)), ("get", fn(B, P, C.POINTER(U32), C.POINTER(U32))), ("can", fn(B, P)), ("hints", fn(B, P, P)),
             ("adjust", fn(B, P, C.POINTER(U32), C.POINTER(U32))), ("set", fn(B, P, U32, U32)), ("parent", fn(B, P, P)), ("trans", fn(B, P, P)),
             ("title", fn(None, P, S)), ("show", fn(B, P)), ("hide", fn(B, P)))
Win = struct("Win", ("api", S), ("xid", C.c_ulong))
Host = struct("Host", ("ver", Version), ("data", P), ("name", S), ("vendor", S), ("url", S), ("version", S), ("ext", P), ("restart", P), ("process", fn(None, P)), ("callback", P))
OutEv = struct("OutEv", ("ctx", P), ("push", fn(B, P, P)))
x11 = C.CDLL("libX11.so.6")
x11.XOpenDisplay.restype = P
x11.XCreateSimpleWindow.restype = x11.XDefaultRootWindow.restype = C.c_ulong
for f in "XDefaultRootWindow XFlush XSync".split():
    getattr(x11, f).argtypes = [P, C.c_int][: 2 if f == "XSync" else 1]
x11.XCreateSimpleWindow.argtypes = [P, C.c_ulong] + [C.c_int] * 5 + [C.c_ulong] * 2
x11.XMapWindow.argtypes = x11.XDestroyWindow.argtypes = [P, C.c_ulong]
dpy = x11.XOpenDisplay(DISP.encode())
woken, sent = [], []
host = Host((1, 2, 2), None, b"test", b"", b"", b"1", None, None, fn(None, P)(lambda _: woken.append(1)), None)


def push(_, e):
    v = C.cast(e, C.POINTER(Value)).contents
    sent.append((v.type, v.param, v.value if v.type == 5 else None))
    return True


out = OutEv(None, fn(B, P, P)(push))


class Open(Inst):
    def __init__(s, w=None, h=None, active=True):
        s.p = fac.create(fac_p, C.addressof(host), d.id)
        s.c = s.p.contents
        s.c.init(s.p)
        s.par, s.gui, s.active = s.ext(b"clap.params", Params), s.ext(b"clap.gui", Gui), active
        if active:
            s.c.activate(s.p, 48000.0, 1, 4096)
        s.open(w, h)

    def open(s, w=None, h=None):
        s.made = s.gui.create(s.p, b"x11", False)
        a, b = U32(), U32()
        s.gui.get(s.p, a, b)
        s.size = a.value, b.value
        if w:
            s.gui.set(s.p, w, h)
        s.win = x11.XCreateSimpleWindow(dpy, x11.XDefaultRootWindow(dpy), 10, 0, 1280, 960, 0, 0, 0)
        x11.XMapWindow(dpy, s.win)
        x11.XSync(dpy, 0)
        s.shown = s.gui.parent(s.p, C.addressof(Win(b"x11", s.win))) and s.gui.show(s.p)

    def play(s, sec, evs=()):
        """real-time blocks, so the window sees sound go by"""
        end, pk = time.time() + sec, 0
        while time.time() < end:
            ie = in_events(list(evs))
            evs = ()
            buf_l, buf_r = (C.c_float * 480)(), (C.c_float * 480)()
            chans = (P * 2)(C.addressof(buf_l), C.addressof(buf_r))
            b = Buf(chans, None, 2, 0, 0)
            pr = Proc(0, 480, None, None, C.pointer(b), 0, 1, C.addressof(ie), C.addressof(out))
            s.status = s.c.process(s.p, C.addressof(pr))
            pk = max(pk, max(map(abs, buf_l)))
            time.sleep(0.008)
        return pk

    def shut(s):
        s.gui.destroy(s.p)
        x11.XDestroyWindow(dpy, s.win)
        x11.XSync(dpy, 0)

    def end(s):
        if s.active:
            s.c.deactivate(s.p)
        s.c.destroy(s.p)


def xdo(*a):
    return subprocess.run(["xdotool", *map(str, a)], check=True, capture_output=True, text=True).stdout.strip()


def click(x, y, n=1):
    xdo("mousemove", 10 + x, y, "click", n)


def shot(name):
    if os.environ.get("SHOTS"):
        time.sleep(0.2)
        subprocess.run(["import", "-window", "root", os.path.join(os.environ["SHOTS"], name + ".png")])


threads = lambda: len(os.listdir("/proc/self/task"))
fds = lambda: len(os.listdir("/proc/self/fd"))
base_t, base_f = threads(), fds()

a = Open()
g = a.gui
api, fl = S(), B(True)
check("offers an embedded X11 window", g.is_api(a.p, b"x11", False) and not g.is_api(a.p, b"x11", True) and not g.is_api(a.p, b"wayland", False)
      and g.pref(a.p, api, fl) and (api.value, fl.value) == (b"x11", False))
check("opens inside the host's window and wakes the plugin", a.made and a.shown and threads() == base_t + 1 and woken, a.size)
check("a second window is refused", not g.create(a.p, b"x11", False))
w, h = U32(1000), U32(900)
g.adjust(a.p, w, h)
check("keeps its shape when resized", (w.value, h.value) == (1000, 625))
a.play(0.5)
shot("open")

xdo("mousemove", 675, 740, "mousedown", 1)     # a white key
pk = a.play(0.6)
check("a click on the piano sounds", pk > 0.01, f"{pk:.3f}")
shot("piano")
xdo("mouseup", 1)
check("stays awake while open", a.status == 1)

click(1090, 230)                        # second cue in the list
a.play(0.4)
check("choosing a cue tells the host, as one gesture", a.get(2) == 1 and sent == [(7, 2, None), (5, 2, 1.0), (8, 2, None)], sent)
sent.clear()
xdo("mousemove", 10 + 301, 560, "mousedown", 1)
for y in range(560, 520, -8):
    xdo("mousemove", 10 + 301, y)
    a.play(0.06)
xdo("mouseup", 1)
a.play(0.3)
kinds = [e[0] for e in sent]
check("a slider drag is one gesture with many values", kinds[0] == 7 and kinds[-1] == 8 and kinds.count(7) == kinds.count(8) == 1 and kinds.count(5) >= 3
      and a.get(4) == sent[-2][2] > 20 and {e[1] for e in sent} == {4}, sent[-2:])
sent.clear()

a.play(0.4, [val(0, 0, 11), val(0, 1, 7), val(0, 5, -40), val(0, 12, 1)])
check("a change by the host is shown, not echoed", sent == [] and [a.get(i) for i in (0, 1, 2, 5, 12)] == [11, 7, 1, -40, 1], sent)
shot("host")
click(430, 705)                         # Drums
a.play(0.3)
check("Drums button", a.get(12) == 0 and (5, 12, 0.0) in sent)
class Img(C.Structure):
    _fields_ = [("w", C.c_int), ("h", C.c_int), ("off", C.c_int), ("fmt", C.c_int), ("data", P), ("order", C.c_int), ("unit", C.c_int), ("bit", C.c_int), ("pad", C.c_int), ("depth", C.c_int), ("bpl", C.c_int)]


def area(x, y, w, h):
    x11.XGetImage.restype = C.POINTER(Img); x11.XGetImage.argtypes = [P, C.c_ulong, C.c_int, C.c_int, U32, U32, C.c_ulong, C.c_int]
    i = x11.XGetImage(dpy, x11.XDefaultRootWindow(dpy), 10 + x, y, w, h, 0xFFFFFFFF, 2).contents
    return C.string_at(i.data, i.bpl * h)


label = (820, 497, 40, 20)                                            # below Reset all, empty until its label shows
bare = area(*label); xdo("mousemove", 10 + 861, 477); a.play(0.2); early = area(*label); a.play(0.7); shown = area(*label)
shot("label"); xdo("click", 1); a.play(0.2); gone = area(*label); a.play(0.7)
check("a resting pointer shows what a button does, a click hides it", bare == early == gone == area(*label) != shown)
click(838, 78)                          # Play
pk = a.play(0.8)
click(838, 78)
a.play(0.4)
check("Play button sounds", pk > 0.01, f"{pk:.3f}")

sent.clear()
click(589, 477)                         # second sound, one step up
a.play(0.4)
click(677, 477)                         # split
a.play(0.4)
xdo("mousemove", 10 + 800, 477, "mousedown", 1)
a.play(0.2)
xdo("mousemove", 10 + 777, 477)
a.play(0.2)
xdo("mouseup", 1)
a.play(0.3)
check("second sound controls reach the host", [a.get(i) for i in (13, 14, 15)] == [1, 60, 50] and [e[:2] for e in sent if e[0] != 5] == [(t, p) for p in (13, 14, 15) for t in (7, 8)], sent)
shot("second")

focus = lambda: int(xdo("getwindowfocus", "-f") or 0)
xdo("windowfocus", a.win)
xdo("key", "space")
a.play(0.2)
click(1030, 86)                         # search box
a.play(0.2)
typing = focus()
xdo("type", "winter")
a.play(0.3)
shot("search")
xdo("key", "Return")
a.play(0.3)
check("search takes the keyboard and hands it back", typing not in (0, a.win) and focus() == a.win, (typing, a.win, focus()))

g.set(a.p, 960, 600)
a.play(0.4)
shot("small")
a.shut()
check("closing ends the thread and its connection", threads() == base_t and fds() == base_f, (threads(), fds(), base_f))

vm = lambda: int(open("/proc/self/statm").read().split()[0])
before = vm()
for _ in range(20):
    a.open()
    a.play(0.1)
    a.shut()
check("closed windows give their memory back", vm() - before < 500, f"{vm() - before} pages")
check("opens and closes again and again", threads() == base_t and fds() == base_f)
a.open()
x11.XDestroyWindow(dpy, a.win)          # a host that destroys its window first
x11.XSync(dpy, 0)
time.sleep(0.3)
a.gui.destroy(a.p)
a.open()
a.end()                                 # and one that forgets to close ours
check("careless hosts are survived", threads() == base_t and fds() == base_f)

b = Open()                              # stopped audio: some hosts then call neither process nor flush
time.sleep(0.3)
click(1090, 230)
time.sleep(0.4)
blob = bytearray()
sink = Stream(None, IO(lambda _, p, n: blob.extend(C.string_at(p, n)) or n))
b.ext(b"clap.state", State).save(b.p, C.addressof(sink))
check("changes are saved while the audio is stopped", b.get(2) == 1 and blob[24:32] == array.array("d", [1]).tobytes())
data = bytes(blob[:24]) + array.array("d", [5]).tobytes() + bytes(blob[32:])
pos = [0]


def read(_, p, n):
    c = data[pos[0]:pos[0] + n]
    C.memmove(p, c, len(c))
    pos[0] += len(c)
    return len(c)


src = Stream(None, IO(read))
b.ext(b"clap.state", State).load(b.p, C.addressof(src))
time.sleep(0.2)
sent.clear()
stopped = b.get(2)
b.play(0.3)
check("a loaded state wins over changes made before it", stopped == b.get(2) == 5 and not [e for e in sent if e[0] == 5 and e[2] != 1], sent)
cpu = lambda: sum(map(int, open(f"/proc/self/task/{max(map(int, os.listdir('/proc/self/task')))}/stat").read().split()[13:15])) / os.sysconf("SC_CLK_TCK")
t0 = cpu()
b.play(3, [on(0, 60)])
print(f"      window thread: {(cpu() - t0) / 3:.0%} of one core while sound plays")
b.shut()
b.end()
print(f"SUMMARY  clap window: FAIL={fails}")
sys.exit(bool(fails))

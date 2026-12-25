#!/usr/bin/env python3
"""The window opens on an X server that asks for a password file, and says why when it cannot.

usage: x11_auth_test.py [binary]   (needs Xvfb; DISPLAY number from XVFB_DISPLAY, default :96)
"""
import os, shutil, struct, subprocess, sys, tempfile, time

if not shutil.which("Xvfb"):
    sys.exit("SKIP  needs Xvfb")

BIN = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "build/celluloid86.raw")
DISP = os.environ.get("XVFB_DISPLAY", ":96")
NUM = DISP[1:].encode()
HOST = os.uname().nodename.encode()
MIT = b"MIT-MAGIC-COOKIE-1"
GOOD, BAD = os.urandom(16), os.urandom(16)
WAIT = 2 if BIN.endswith(".raw") else 12       # the packed program takes about 6 s to unpack
fails = 0


def entry(family, addr, num, name, data):
    return struct.pack(">H", family) + b"".join(struct.pack(">H", len(f)) + f for f in (addr, num, name, data))


def run(tmp, content, env_extra=None):
    """-> (still running after WAIT seconds, stderr)"""
    path = os.path.join(tmp, ".Xauthority")
    if os.path.exists(path):
        os.remove(path)
    if content is not None:
        open(path, "wb").write(content)
    env = {**os.environ, "HOME": tmp, "DISPLAY": DISP, "CELLULOID_APLAY": "/bin/true"}
    env.pop("XAUTHORITY", None)
    env.update(env_extra or {})
    p = subprocess.Popen([BIN, "--ui"], cwd=tmp, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        out, err = p.communicate(timeout=WAIT)
        return False, (out + err).decode(errors="replace"), p.returncode
    except subprocess.TimeoutExpired:
        p.kill()
        p.communicate()
        return True, "", 0


def check(what, got, opens, text=""):
    global fails
    ok = got[0] == opens and text in got[1] and got[2] >= 0
    fails += not ok
    print(("ok    " if ok else "FAIL  ") + what + ("" if ok else f": {got}"))


with tempfile.TemporaryDirectory() as tmp:
    server_file = os.path.join(tmp, "server")
    good = entry(256, HOST, NUM, MIT, GOOD)
    open(server_file, "wb").write(good)
    xvfb = subprocess.Popen(["Xvfb", DISP, "-auth", server_file, "-screen", "0", "1280x800x24", "-nolisten", "tcp"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(50):
            if os.path.exists("/tmp/.X11-unix/X" + DISP[1:]):
                break
            time.sleep(0.1)
        time.sleep(0.3)
        check("~/.Xauthority", run(tmp, good), True)
        check("XAUTHORITY wins over HOME", run(tmp, entry(256, HOST, NUM, MIT, BAD), {"XAUTHORITY": server_file}), True)
        check("other displays, protocols and hosts are skipped", run(tmp,
              entry(256, HOST, b"7", MIT, BAD) + entry(256, HOST, NUM, b"XDM-AUTHORIZATION-1", BAD) +
              entry(0, b"\x7f\0\0\1", NUM, MIT, BAD) + entry(256, b"other", NUM, MIT, BAD) + good), True)
        check("machine renamed after login", run(tmp, entry(256, b"old-name", NUM, MIT, GOOD)), True)
        check("wildcard entry without a number", run(tmp, entry(65535, b"", b"", MIT, GOOD)), True)
        check("no file", run(tmp, None), False, "refused the connection: ")
        check("wrong password", run(tmp, entry(256, HOST, NUM, MIT, BAD)), False, "refused the connection: ")
        for n in range(len(good)):
            r = run(tmp, good[:n]) if n % 9 == 0 else None
            if r:
                check(f"file cut at {n} bytes", r, False, "refused the connection: ")
        check("damaged file", run(tmp, b"\xff" * 20000), False, "refused the connection: ")
        check("DISPLAY empty", run(tmp, None, {"DISPLAY": ""}), False, "no display")
        check("no such server", run(tmp, None, {"DISPLAY": ":5599"}), False, "cannot reach the X server")
    finally:
        xvfb.terminate()
        xvfb.wait()
print(f"x11_auth: {fails} failures")
sys.exit(bool(fails))

#!/usr/bin/env python3
"""ui_meter: peak per channel, fall, 1.5 s peak hold, silence, and full scale."""
import ctypes, glob, os, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N = 384


def main():
    with tempfile.TemporaryDirectory() as tmp:
        so = os.path.join(tmp, "ui.so")
        subprocess.run(["ld", "-shared", "-Bsymbolic", "-z", "noexecstack", "-o", so]
                       + glob.glob(os.path.join(ROOT, "build", "[!c]*.o")), check=True)
        syms = {l.split()[2]: int(l.split()[0], 16) for l in subprocess.check_output(["nm", "--defined-only", so], text=True).splitlines()}
        lib = ctypes.CDLL(so)
        base = ctypes.cast(lib.ui_meter, ctypes.c_void_p).value - syms["ui_meter"]
        lvl = (ctypes.c_float * 2).from_address(base + syms["ui_lvl"])
        pk = ctypes.c_float.from_address(base + syms["ui_pk"])
        scope = (ctypes.c_int16 * 128).from_address(base + syms["ui_scope"])

        def feed(left, right, blocks=1):
            buf = (ctypes.c_int16 * (2 * N))()
            buf[2 * N - 2], buf[1], buf[378 * 2 - 6] = left, right, left // 2      # last frame, first frame, a scope frame
            for _ in range(blocks):
                lib.ui_meter(buf, N)

        feed(-20000, 5000)
        assert (lvl[0], lvl[1], pk.value) == (20000, 5000, 20000), (lvl[:], pk.value)
        assert scope[125] == -10000 and not any(scope[:125]), scope[:]
        feed(0, 0, 40)                                  # 0.32 s
        assert 20000 * 0.35 < lvl[0] < 20000 * 0.42 and pk.value == 20000, (lvl[:], pk.value)
        feed(0, 0, 160)                                 # past the hold: the peak follows the bars
        assert pk.value < 1000, pk.value
        feed(0, 0, 1200)
        assert lvl[0] < 1 and pk.value < 1, (lvl[:], pk.value)
        feed(0, -32768)
        assert pk.value == 32768 and lvl[1] == 32768, (lvl[:], pk.value)
    print("ui_meter: ok")


if __name__ == "__main__":
    sys.exit(main())

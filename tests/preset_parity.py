#!/usr/bin/env python3
"""The assembled preset_get() must match tools/gen_presets.py for all 4,096 records."""
import ctypes, subprocess, sys, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import gen_presets as g

with tempfile.TemporaryDirectory() as d:
    so = f"{d}/p.so"
    subprocess.run(["ld", "-shared", "-Bsymbolic", "-o", so]
                   + [str(ROOT / "build" / f"{m}.o") for m in ("presets", "preset_text", "io")], check=True)
    get = ctypes.CDLL(so).preset_get
    get.restype = ctypes.c_void_p
    quad = g.build_quadrant_perms()[0]
    bad = [i for i in range(4096) if ctypes.string_at(get(i), 40) != bytes(g.simulate_preset(i, quad))]
if bad:
    sys.exit(f"FAIL  {len(bad)} records differ, first: {bad[:8]}")
print("PASS  4,096 assembled preset records match the generator")

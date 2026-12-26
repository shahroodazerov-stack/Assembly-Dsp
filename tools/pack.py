#!/usr/bin/env python3
"""
CELLULOID 86 v3 — 1-Stage Split Lazy Self-Unpacking ELF64 Packer.

Zero external dependencies (Python 3 stdlib + GNU as/ld/objcopy/nm + build/pack_cm).
Builds a strictly W^X-clean, NX-stack, 1-stage self-unpacking ELF64 executable:
  0x400000: 176 B ELF64 header (PT_LOAD R E + PT_GNU_STACK RW)
  0x4000B0: Pure-asm StateMap-PAQ lazy chunk loader + payload (C0, C1 warmed on C0, C2)
  0x500000: Chunk 0 (core DSP, FX, presets, CLI, audio, io; _start at 0x500000, window 768 KB)
  0x600000: Chunk 1 (lazy GUI/X11/vector font; unpacked only for --ui/--shot)
  0x700000: Chunk 2 (lazy verbatim preset text; unpacked only for text/UI)
"""

import os
import stat
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")
PACK_DIR = os.path.join(BUILD, "pack")

C0_OBJS = ["main.o", "io.o", "dsp.o", "fx.o", "audio.o", "presets.o"]
C1_OBJS = ["ui.o", "x11.o", "font.o", "perform.o", "drums.o", "layer.o", "idea.o", "loop.o", "metronome.o", "arp.o"]
C2_OBJS = ["preset_text.o"]

C0_BASE = 0x500000
C1_BASE = 0x600000
C2_BASE = 0x700000
STAGE0_BASE = 0x4000B0
LOADER_BASE = 0x480000

C0_LD = f"""SECTIONS {{
  . = {C0_BASE:#x};
  .text : {{ *(.text.start) *(.text) }}
  __text_end = .;
  . = ALIGN(32);
  __ro_start = .;
  .rodata : {{ *(.rodata) *(.rodata.cst*) }}
  __str_start = .;
  .rodata.str : {{ *(.rodata.str) }}
  __raw_end = .;
  . = ALIGN(4096);
  __bss_start = .;
  .bss : {{ *(.bss) *(COMMON) }}
  __bss_end = .;
}}
"""

C1_LD = f"""SECTIONS {{
  . = {C1_BASE:#x};
  .text : {{ *(.chunk1.entry) *(.text) }}
  __text_end = .;
  . = ALIGN(32);
  __ro_start = .;
  .rodata : {{ *(.rodata) *(.rodata.cst*) }}
  __str_start = .;
  .rodata.str : {{ *(.rodata.str) }}
  __raw_end = .;
  . = ALIGN(4096);
  __bss_start = .;
  .bss : {{ *(.bss) *(COMMON) }}
  __bss_end = .;
}}
"""

C2_LD = f"""SECTIONS {{
  . = {C2_BASE:#x};
  .chunk2.rodata : {{ *(.chunk2.rodata) }}
}}
"""

C1_VEC_ASM = """.intel_syntax noprefix
.section .chunk1.entry,"ax",@progbits
.byte 0xE9 ; .long x11_run - . - 4
.byte 0xE9 ; .long ui_init - . - 4
.byte 0xE9 ; .long ui_render_band - . - 4
.byte 0xE9 ; .long perf_render_midi - . - 4
.byte 0xE9 ; .long ui_meter - . - 4
.section .note.GNU-stack,"",@progbits
"""


def run(cmd):
    subprocess.check_call(cmd)


def get_syms(elf_path):
    out = subprocess.check_output(["nm", "--defined-only", elf_path], text=True)
    syms = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3:
            syms[parts[2]] = (int(parts[0], 16), parts[1])
    return syms


def extract_chunk_sections(elf_path, base, prefix):
    raw_path = os.path.join(PACK_DIR, f"{prefix}.raw")
    run(["objcopy", "-O", "binary", "-R", ".bss", "-R", ".note*", "-R", ".comment", elf_path, raw_path])
    raw = open(raw_path, "rb").read()
    syms = get_syms(elf_path)
    text_end = syms["__text_end"][0] - base
    str_start = syms["__str_start"][0] - base
    raw_end = syms["__raw_end"][0] - base
    bss_start = syms["__bss_start"][0]
    bss_end = syms["__bss_end"][0]
    assert raw_end == len(raw), f"{prefix}: raw_end {raw_end} != len(raw) {len(raw)}"

    c_t = raw[:text_end]
    c_r = raw[text_end:str_start]
    c_s = raw[str_start:raw_end]
    open(os.path.join(PACK_DIR, f"{prefix}.text"), "wb").write(c_t)
    open(os.path.join(PACK_DIR, f"{prefix}.bin"), "wb").write(c_r)
    open(os.path.join(PACK_DIR, f"{prefix}.str"), "wb").write(c_s)
    pages = ((bss_end - base) + 4095) // 4096
    bss_sz = bss_end - bss_start
    return len(c_t), len(c_r), len(c_s), pages, bss_sz, syms


def build_elf64(entry_vaddr: int, body: bytes) -> bytes:
    elf_hdr_sz = 64 + 2 * 56  # 176 B
    file_sz = elf_hdr_sz + len(body)
    ehdr = struct.pack(
        "<16sHHIQQQIHHHHHH",
        b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 8,
        2,              # ET_EXEC
        62,             # EM_X86_64
        1,              # EV_CURRENT
        entry_vaddr,    # e_entry (_start inside Stage-0)
        64,             # e_phoff
        0,              # e_shoff
        0,              # e_flags
        64,             # e_ehsize
        56,             # e_phentsize
        2,              # e_phnum
        0, 0, 0,
    )
    ph_load = struct.pack(
        "<IIQQQQQQ",
        1,              # PT_LOAD
        5,              # PF_R | PF_X (strictly W^X clean)
        0,              # p_offset
        0x400000,       # p_vaddr
        0x400000,       # p_paddr
        file_sz,        # p_filesz
        file_sz,        # p_memsz
        0x1000,         # p_align
    )
    ph_stack = struct.pack(
        "<IIQQQQQQ",
        0x6474E551,     # PT_GNU_STACK
        6,              # PF_R | PF_W (NX stack)
        0, 0, 0, 0, 0,
        16,
    )
    return ehdr + ph_load + ph_stack + body


def main():
    os.makedirs(PACK_DIR, exist_ok=True)
    out_bin = sys.argv[1] if len(sys.argv) > 1 else os.path.join(BUILD, "celluloid86")

    c0_ld = os.path.join(PACK_DIR, "c0.ld")
    c1_ld = os.path.join(PACK_DIR, "c1.ld")
    c2_ld = os.path.join(PACK_DIR, "c2.ld")
    open(c0_ld, "w").write(C0_LD)
    open(c1_ld, "w").write(C1_LD)
    open(c2_ld, "w").write(C2_LD)

    # 0. Assemble & link Stage-1 StateMap-PAQ loader at 0x480000 (_start at 0x480000)
    ld_o = os.path.join(PACK_DIR, "loader.o")
    ld_elf = os.path.join(PACK_DIR, "loader.elf")
    ld_bin = os.path.join(PACK_DIR, "loader.bin")
    run(["as", "--64", os.path.join(ROOT, "src", "loader.s"), "-o", ld_o])
    run(["ld", "-z", "noexecstack", "--build-id=none", f"-Ttext={LOADER_BASE:#x}", "-e", "_start", ld_o, "-o", ld_elf])
    ld_syms = get_syms(ld_elf)
    assert ld_syms["_start"][0] == LOADER_BASE, f"loader _start={ld_syms['_start'][0]:#x}"
    ldr_call = ld_syms["loader_load_chunk"][0]
    hdr_off = ld_syms["loader_hdr"][0] - LOADER_BASE
    run(["objcopy", "-O", "binary", "-j", ".text", ld_elf, ld_bin])
    loader_bytes = bytearray(open(ld_bin, "rb").read())
    assert hdr_off + 20 == len(loader_bytes), f"hdr_off+20 ({hdr_off+20}) != len(loader) ({len(loader_bytes)})"
    assert len(loader_bytes) + 4 <= 4096, f"Stage-1 loader ({len(loader_bytes)+4} B) > 4096 B"

    # Assemble Chunk 1 20-byte entry jump vector
    c1_vec_s = os.path.join(PACK_DIR, "c1_vec.s")
    c1_vec_o = os.path.join(PACK_DIR, "c1_vec.o")
    open(c1_vec_s, "w").write(C1_VEC_ASM)
    run(["as", "--64", c1_vec_s, "-o", c1_vec_o])

    # 1. Link Chunk 0 at 0x500000 (_start fixed at 0x500000!)
    c0_elf = os.path.join(PACK_DIR, "c0.elf")
    c0_inputs = [os.path.join(BUILD, o) for o in C0_OBJS]
    run([
        "ld", "-z", "noexecstack", "--build-id=none", "-T", c0_ld,
        f"--defsym=x11_run={C1_BASE:#x}",
        f"--defsym=ui_init={C1_BASE + 5:#x}",
        f"--defsym=ui_render_band={C1_BASE + 10:#x}",
        f"--defsym=perf_render_midi={C1_BASE + 15:#x}",
        f"--defsym=ui_meter={C1_BASE + 20:#x}",
        f"--defsym=preset_text_base={C2_BASE:#x}",
        f"--defsym=loader_load_chunk={ldr_call:#x}",
        "-o", c0_elf, *c0_inputs,
    ])
    c0_t, c0_r, c0_s, c0_pg, c0_bss, c0_syms = extract_chunk_sections(c0_elf, C0_BASE, "c0")
    assert c0_syms["_start"][0] == C0_BASE, f"C0 _start={c0_syms['_start'][0]:#x} != {C0_BASE:#x}"
    assert c0_syms["loader_load_chunk"][0] == ldr_call

    # 2. Link Chunk 1 at 0x600000
    skip = {"x11_run", "ui_init", "ui_render_band", "perf_render_midi", "ui_meter", "preset_text_base", "loader_load_chunk"}
    defsyms = [
        f"--defsym={name}={addr:#x}"
        for name, (addr, stype) in c0_syms.items()
        if name not in skip and not name.startswith("__") and stype in "TDBRtdb"
    ]
    c1_elf = os.path.join(PACK_DIR, "c1.elf")
    c1_inputs = [c1_vec_o] + [os.path.join(BUILD, o) for o in C1_OBJS]
    run([
        "ld", "-z", "noexecstack", "--build-id=none", "-T", c1_ld,
        f"--defsym=preset_text_base={C2_BASE:#x}",
        f"--defsym=loader_load_chunk={ldr_call:#x}",
        f"--defsym=__ehdr_start={C0_BASE:#x}", f"--defsym=_end={C1_BASE + 0xC0000:#x}",   # what src/layer.s copies
        *defsyms,
        "-o", c1_elf, *c1_inputs,
    ])
    c1_t, c1_r, c1_s, c1_pg, c1_bss, _ = extract_chunk_sections(c1_elf, C1_BASE, "c1")

    # 3. Link Chunk 2 at 0x700000
    c2_elf = os.path.join(PACK_DIR, "c2.elf")
    c2_raw = os.path.join(PACK_DIR, "c2.raw")
    run(["ld", "-z", "noexecstack", "--build-id=none", "-T", c2_ld, "-o", c2_elf, os.path.join(BUILD, C2_OBJS[0])])
    run(["objcopy", "-O", "binary", "-j", ".chunk2.rodata", c2_elf, c2_raw])
    c2_n = os.path.getsize(c2_raw)

    # 4. StateMap-PAQ encode C0, C1 (warmed on C0), C2
    pack_cm = os.path.join(BUILD, "pack_cm")
    run([
        pack_cm,
        os.path.join(PACK_DIR, "c0.text"), os.path.join(PACK_DIR, "c0.bin"), os.path.join(PACK_DIR, "c0.str"),
        os.path.join(PACK_DIR, "c1.text"), os.path.join(PACK_DIR, "c1.bin"), os.path.join(PACK_DIR, "c1.str"),
        c2_raw, PACK_DIR,
    ])
    z0 = open(os.path.join(PACK_DIR, "c0.z"), "rb").read()
    z1 = open(os.path.join(PACK_DIR, "c1.z"), "rb").read()
    z2 = open(os.path.join(PACK_DIR, "c2.z"), "rb").read()

    # Assert all chunks fit within fixed mmap windows (768 KB each; demand-paged, 0 RSS for unused pages)
    assert c0_r < 65536 and c0_s < 65536, f"C0 .rodata/.str ({c0_r}/{c0_s}) >= 65536"
    assert c1_t < 65536 and c1_r < 65536 and c1_s < 65536, f"C1 sections ({c1_t}/{c1_r}/{c1_s}) >= 65536"
    assert (c0_t + c0_r + c0_s) + (c1_t + c1_r + c1_s) <= 0x40000, (
        f"C0+C1 raw {(c0_t + c0_r + c0_s) + (c1_t + c1_r + c1_s)} > 256 KB (W_TMP limit)"
    )
    assert c0_pg * 4096 <= 0xC0000, f"C0 pages {c0_pg} > 192"
    assert c1_pg * 4096 <= 0xC0000, f"C1 pages {c1_pg} > 192"
    assert c2_n <= 0x10000, f"C2 raw {c2_n} > 65536"

    # 5. Patch 20-byte loader_hdr and compress Stage-1 loader with optimal NRV-S5
    hdr = struct.pack(
        "<10H",
        c0_t & 0xFFFF, c0_r, c0_s,
        c1_t, c1_r, c1_s,
        c2_n, len(z0), len(z1), c0_t >> 16,
    )
    loader_bytes[hdr_off:hdr_off + 20] = hdr
    ld_pat = os.path.join(PACK_DIR, "loader_patched.bin")
    ld_z = os.path.join(PACK_DIR, "loader.z")
    open(ld_pat, "wb").write(loader_bytes)
    run([pack_cm, "--s0", ld_pat, ld_z])
    ldr_z = open(ld_z, "rb").read()

    # 6. Assemble & link Stage-0 NRV-S5 unpacker at 0x4000B0
    s0_o = os.path.join(PACK_DIR, "stage0.o")
    s0_elf = os.path.join(PACK_DIR, "stage0.elf")
    s0_bin = os.path.join(PACK_DIR, "stage0.bin")
    run(["as", "--64", os.path.join(ROOT, "src", "stage0.s"), "-o", s0_o])
    run(["ld", "-z", "noexecstack", "--build-id=none", f"-Ttext={STAGE0_BASE:#x}", "-e", "_start", s0_o, "-o", s0_elf])
    run(["objcopy", "-O", "binary", "-j", ".text", s0_elf, s0_bin])
    s0_bytes = open(s0_bin, "rb").read()

    body = s0_bytes + struct.pack("<H", len(loader_bytes)) + ldr_z + z0 + z1 + z2
    elf_bytes = build_elf64(STAGE0_BASE, body)
    open(out_bin, "wb").write(elf_bytes)
    os.chmod(out_bin, os.stat(out_bin).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    print(
        f"  PACK  ELF=176  S0={len(s0_bytes)}  LDR={len(ldr_z)+2} (raw {len(loader_bytes)})  "
        f"C0={len(z0)} (raw {c0_t+c0_r+c0_s}, bss {c0_bss})  "
        f"C1={len(z1)} (raw {c1_t+c1_r+c1_s}, bss {c1_bss})  "
        f"C2={len(z2)} (raw {c2_n})"
    )
    print(f"  FILE  {len(elf_bytes)} bytes  (target <= 22203 B, delta {len(elf_bytes) - 22203:+d} B)")


if __name__ == "__main__":
    main()

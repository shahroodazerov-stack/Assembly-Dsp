# Architecture (v3)

CELLULOID 86 v3 is a single statically linked, W^X-clean Linux x86-64 ELF
(**`22,120` bytes** packed; **`54,952` bytes** unpacked). It has no dynamic
section, no libc, no interpreter, and no runtime libraries. Every byte of
runtime code — including the two-stage self-unpacker — is written in GNU `as`
(Intel syntax) across twelve `.s` files plus one shared include file (`4,640`
lines total).

```
src/stage0.s       178 B Stage-0 NRV-S5 + inverse E8 call-target unpacker (0x4000B0)
src/loader.s       Stage-1 StateMap-PAQ v5-256 W^X lazy chunk unpacker (0x480000)
src/main.s         CLI parser, WAV/BMP writers, voicings, benchmark, lazy chunk calls (Chunk 0)
src/io.s           raw-syscall I/O, printf-like formatter, parsing, env, clock (Chunk 0)
src/dsp.s          16-voice AVX2 + FMA synthesis engine, 8-wide ADAA, minimax sine (Chunk 0)
src/fx.s           stereo FX bus with 16-bit fixed-point rings, FDN reverb, shimmer (Chunk 0)
src/presets.s      procedural 4,096-cue synthesizer + bijective name mapper (Chunk 0)
src/audio.s        live audio pipe backend (aplay) with CLOEXEC exec handshake (Chunk 0)
src/ui.s           1280×800 studio console renderer + unified input dispatcher (Chunk 1, lazy)
src/font.s         compact vector stroke typography (59 glyphs, 408 B) (Chunk 1, lazy)
src/x11.s          raw X11 wire-protocol client, event loop, 1-scanline PutImage (Chunk 1, lazy)
src/preset_text.s  verbatim 672-string scene/texture/name corpus (26,366 B) (Chunk 2, lazy)
include/celluloid.inc  the single shared ABI contract
```

---

## Two-stage W^X lazy self-unpacking ELF (`22,120 B`)

To achieve a **20.08× binary-size reduction** from v2.0 (`444,064 B` → `22,120 B`)
while keeping the entire runtime pure x86-64 assembly and strictly W^X clean,
`tools/pack.py` links the ten application objects into three fixed-address
chunks and wraps them in a minimal 176-byte ELF64 container (`PT_LOAD R E` at
`0x400000` + `PT_GNU_STACK RW`):

| Region | Virtual address | Packed bytes | Unpacked bytes | Static `.bss` | Loaded when |
|---|---|---:|---:|---:|---|
| ELF64 header + 2 Phdrs | `0x400000` | 176 | — | 0 | Kernel load |
| Stage-0 (`src/stage0.s`) | `0x4000B0` | 178 | — | 0 | Kernel load |
| Stage-1 (`src/loader.s`) | `0x480000` | 2,494 | 2,955 | 0 | Startup (unpacked by Stage-0) |
| Chunk 0 (Core DSP/FX/CLI) | `0x500000` | 7,901 | 16,492 | 30,645 | Startup (unpacked by Stage-1) |
| Chunk 1 (UI/Font/X11) | `0x600000` | 3,610 | 7,544 | 11,776 | Lazy (`--shot` or GUI only) |
| Chunk 2 (Verbatim text corpus) | `0x700000` | 7,761 | 26,366 | 0 | Lazy (`--list`, `--show`, UI) |
| **Total packed ELF** | — | **`22,120`** | `53,357` | `30,645` (C0) | — |

### Stage-0 (`src/stage0.s`, `178 B`)
1. Preserves kernel `rsp` (`argc`/`argv`/`envp`) untouched on the stack.
2. Maps a `4,096 B` `PROT_READ|PROT_WRITE` page at `0x480000` (`MAP_FIXED|MAP_PRIVATE|MAP_ANONYMOUS`).
3. Decompresses `loader.s` using an optimal DP-encoded **NRV-S5** bitstream (`K = 5` low offset bits) and applies a bijective inverse `0xE8` call-target filter (`repne scasb`).
4. Writes the exact virtual address of the compressed chunk payload directly after `loader_hdr`.
5. Calls `mprotect(0x480000, 4096, PROT_READ|PROT_EXEC)` and jumps to `0x480000` (`loader.s _start`).

### Stage-1 (`src/loader.s`, `2,955 B` raw / `2,494 B` packed)
A pure x86-64 assembly **StateMap-PAQ v5-256** arithmetic context-mixing decoder
with bit-exact parity to the build-time host encoder (`tools/pack_cm.c`):

- **W^X guarantee:** `loader_load_chunk(edi = 0|1|2)` probes via `mprotect(addr, 1, prot)` if already loaded; otherwise maps a `64 KiB` `RW` chunk at `0x500000 + (id << 20)` plus a transient `23.6 MiB` anonymous work arena, decodes, applies inverse x86-64 BCJ (`E8`/`E9`/`0F 8x`/RIP-relative `modrm == 0x05`) for executable chunks 0 and 1, flips the target chunk to `PROT_READ|PROT_EXEC` (Chunks 0/1) or `PROT_READ` (Chunk 2), and immediately `munmap`s the entire work arena.
- **Compression model:**
  - Three specialized modes: Mode 0 (x86-64 `.text` with stateful instruction parser, `sr`/`rv` state keys, and 24 3-byte feature packs), Mode 1 (`.rodata` with byte-parity context), and Mode 2 (7-bit ASCII text with section/column/word-hash contexts).
  - Chunk 1 warms its model states on BCJ-filtered Chunk 0 so Chunk 1 `.text` benefits from cross-chunk instruction statistics.
  - 64-feature bit-history hash table (`2^21` 4-way associative buckets) + uncapped floating-point StateMap + 8 indirect byte-prediction contexts (`ictab`).
  - 6 base + 6 cascaded residual meta-mixers (`256` rows each) updated online with scalar IEEE-754 float32 Adagrad (`lr = 0.11`, meta `lr2 = 0.007`, `eps = 3.0`) and exact x87-computed `stretch[4096]` / `squash[4096]` lookup tables.

### Unpacked build (`build/celluloid86.raw`, `54,952 B`)
`make` also emits `build/celluloid86.raw` directly via `ld -z noexecstack --build-id=none -s`:
- `.text = 20,402 B`, `.rodata = 3,583 B`, `.data = 0 B`, `.bss = 42,432 B` (ELF file `54,952 B`).
- Instant startup and `96 KB` peak `VmHWM` for batch CLI workflows.

---

## ABI contract

`include/celluloid.inc` is the single source of truth shared across all modules:

| Symbol | Calling convention | Purpose |
|---|---|---|
| `dsp_init` | `rdi = preset*` → `eax=0` | Unpack f16 constants, select patch, clear voices/FX |
| `dsp_set_macros` | `rdi = s8[8]` | Apply live Timbre DNA macro offsets without cutting active voices or FX tails |
| `dsp_fx_update_live` | `rdi = preset*`, `rsi = s8[8]` | Smoothly update FX send/filter parameters without clearing delay/reverb rings |
| `dsp_voicing_notes` | `edi=root, esi=voicing, edx=cat, rcx=u8[8]` → `eax=count` | Expand `1`/`5TH`/`TRI`/`OPEN` feel-matched chord notes |
| `main_export_cue_wav` | `edi=preset, esi=note, edx=voicing, rcx=s8[8]` → `eax=ok` | Write `./celluloid86-XXXX.wav` (6 s, 48 kHz stereo) |
| `dsp_note_on` | `esi = midi note`, `edx = velocity` → `eax=0` | Trigger a voice |
| `dsp_note_off` | `edi = midi note` (`0` = all) | Enter exponential release |
| `dsp_render_block` | `rdi = s16 stereo out`, `esi = frames` → `eax` | Render 48 kHz S16 stereo in 96-frame AVX2 blocks |
| `dsp_fx_init` / `dsp_render_fx` | see include | Stereo FX bus + S16 conversion + scope/peak telemetry (`src/fx.s`) |
| `dsp_is_active` | → `eax=1/0` | Gate, release, or FX tail still audible |
| `preset_get` | `edi = index` → `rax = record*` | Procedurally synthesize 40-byte preset record on demand |
| `preset_build_*` | `rdi = record*`, `rsi = buffer` → `eax = len` | Build name/scene/texture/description (lazy-loads Chunk 2) |
| `ui_init` / `ui_render_band` | `rdi = ctx*`, `esi = row`, `rdx = 1280 px buf` | Render 1280×800 console & stream scanlines (Chunk 1) |
| `ui_click` / `ui_drag` / `ui_release` / `ui_key` | `rdi = ctx*`, `esi`/`edx` → `eax=changed` | Unified 12-action UI input dispatcher (Chunk 1) |
| `x11_run` | → `eax` | Interactive X11 session (Chunk 1) |
| `audio_live_start/write/stop` | see include | Optional `aplay` pipe (`src/audio.s`) |

---

## DSP engine (`src/dsp.s`, `src/fx.s`)

Requires **x86-64 + AVX2 + FMA + F16C**. FTZ/DAZ (`0x8040` in MXCSR) are enabled
at `dsp_init` to eliminate denormal stalls. All scalar constants are stored compactly
as IEEE-754 `float16` (`dsp_f16` / `fx_f16`) and unpacked once via `vcvtph2ps`.

### Voice architecture (`src/dsp.s`, `6,884 B` code, `4,760 B` `.bss`)

- **16 voices × `192`-byte L1-resident records** (`3,072 B` total, down from `6,144 B`
  in v2.0), addressed via disp8-biased base registers (`rbp = dsp_fc + 128`,
  `rbx = p_base + 112`, `r15 = voice + 64`, `r14 = VR`).
- **96-sample control rate (500 Hz)** with 8-wide AVX2 inner loops (`ymm0`–`ymm15`):
  - 8-wide PolyBLEP oscillators (`dsp_wave8`) + 8-wide `-100 dB` minimax polynomial
    sine (`dsp_sin8`, degree-7 odd minimax on triangle-folded phase).
  - Stereo 7-saw supersaw evaluated across all 8 SIMD lanes simultaneously.
  - Symmetric oscillator detune, stereo companion pair (Strings/Choir/Pluck),
    2-stage pluck/bell envelope, coherent zero-phase FM with velocity-shaped index
    envelope, adaptive organ drawbars, felt/flute harmonic overtones & transients,
    chord-safe Arp Pulse gating, and stereo vowel formants.
  - Unified 2-lane stereo **TPT SVF** (cascaded 4-lane SIMD for `LP24`; `LP12`,
    `BP`, `HP`, `Notch`, and additive Choir `BP`), followed by **8-wide 1st-order
    ADAA** cubic soft saturation (`dsp_adaa_block`).
- **Throughput:** **`665–805× realtime`** single-voice (`804.89× RT` on preset 173,
  `12.4 ms` for 10 s of 48 kHz stereo audio) — **>22× faster** than v2.0's `30–34× RT`.

### Stereo FX bus (`src/fx.s`, `3,956 B` code, `23,680 B` `.bss`)

```
mix_buf (96 frames × stereo f32)
   │
   ▼
stereo ensemble chorus (16-bit ring) ──► damped ping-pong delay (16-bit rings)
   │                                            │
   ├── (dry)                                    ▼ (send)
   │                        air shelf + stereo octave-up granular shimmer
   │                        + pre-delay + 4 diffusion allpasses
   │                        + 8-line modulated Walsh-Hadamard FDN (16-bit rings)
   ▼                                            │
   └──────────────────► sum ◄───────────────────┘
                         │
       bus warmth → low-end mono fold → DC blocker → peak limiter →
       soft-knee clip → deterministic TPDF dither → S16 stereo 48 kHz
       + live scope (fx_scope_l) & peak telemetry (fx_peak_l/r)
```

Replacing 32-bit float delay/reverb/shimmer rings with scaled **16-bit fixed-point
rings** shrunk `src/fx.s` `.bss` to **`23,680 bytes`** (keeping the entire audio
engine inside L1 cache) with zero audible noise-floor penalty (`-43 dB` to `-23 dB`
inharmonicity across all 31 quality-lab presets, zero clipping).

---

## Procedural preset library (`src/presets.s`, `src/preset_text.s`)

- `src/presets.s` (`1,299 B` code + `.rodata`, `165 B` `.bss`): replaces v2.0's
  `163,840`-byte flat table with a deterministic procedural synthesizer that
  constructs any `40`-byte preset record on demand from compact 16-archetype and
  16-feel tables, plus a bijective 64×64 adjective/noun permutation locking preset
  `0000` to `"Amber Aperture"`.
- `src/preset_text.s` (Chunk 2, `26,366 B` raw / `7,761 B` packed): preserves all
  **672 strings** (16 feels, 64 adjectives, 64 nouns, 256 scenes, 256 textures)
  **100% verbatim** at `0x700000`, unpacked lazily only when text is queried.

---

## UI renderer, vector font & X11 client (`src/ui.s`, `src/font.s`, `src/x11.s`)

All UI code lives in **Chunk 1** (`0x600000`, `7,544 B` raw / `3,610 B` packed,
`11,776 B` static `.bss`) and is never loaded for CLI audio rendering:

- **Typography (`src/font.s`, `408 B`):** replaces `168,662 B` of rasterized bitmap
  atlases with 59 compact polyline vector glyphs drawn via 12.4 fixed-point integer
  DDA lines (`ui_text_ex`) with automatic small-caps scaling, italic shear, and bold
  stroke doubling across 7 visual styles.
- **Studio console (`src/ui.s`, `5,137 B`):** renders 1px-chamfered hardware-rack
  panels via column-major static box/label tables, a 3-byte RGB palette (`36 × 3 B`
  for chrome + 16 feel accents), live oscilloscope and L/R peak meters, 6-bar
  ADSR/FLT telemetry, 8 vertical Timbre DNA macro faders, 8-card cue shelf, and a
  2-octave keyboard with voicing highlights.
- **Lazy canvas + 1-scanline X11 streaming (`src/x11.s`, `1,978 B`):** allocates the
  1280×800 offscreen canvas lazily via anonymous `mmap` only on the first UI frame
  (keeping static `.bss` tiny) and streams scanlines via `PutImage` over
  `/tmp/.X11-unix/X<N>` using template X11 packets.

---

## Memory budget (measured)

| Consumer | Bytes | Kind |
|---|---:|---|
| `build/celluloid86` on disk (ELF + Stage-0 + Stage-1 + Chunks 0/1/2) | 22,120 | ELF file (`R E`) |
| `build/celluloid86.raw` on disk (unpacked static ELF) | 54,952 | ELF file |
| Chunk 0 static `.bss` (`main` + `io` + `dsp` + `fx` + `audio` + `presets`) | **30,645** | `.bss` (**21.82×** vs v2.0 `668,728 B`) |
| Chunk 1 static `.bss` (`ui` + `x11`, lazy-loaded for UI/shots only) | 11,776 | `.bss` |
| Steady-state `VmRSS` during `--bench` (`build/celluloid86`, `/proc`) | **92 KB** | Live resident set (`44 KB VmData`) |
| Peak `VmHWM` during `--bench` (`build/celluloid86.raw`, `/proc`) | **96 KB** | Peak resident set |
| Transient unpack peak `VmHWM` (`build/celluloid86`, `munmap`'d pre-`main`) | 19,968 KB | Temporary Stage-1 PAQ arena |

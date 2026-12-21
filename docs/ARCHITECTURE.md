# Architecture (v3)

CELLULOID 86 v3 is a single statically linked, W^X-clean Linux x86-64 ELF
(**`27,509` bytes** packed; **`70,960` bytes** unpacked). It has no dynamic
section, no libc, no interpreter, and no runtime libraries. Every byte of
runtime code — including the two-stage self-unpacker — is written in GNU `as`
(Intel syntax) across twelve `.s` files plus one shared include file (`6,706`
lines total).

```
src/stage0.s       178 B Stage-0 NRV-S5 + inverse E8 call-target unpacker (0x4000B0)
src/loader.s       Stage-1 StateMap-PAQ v5-256 W^X lazy chunk unpacker (0x480000)
src/main.s         CLI parser, WAV/BMP writers, voicings, benchmark, lazy chunk calls (Chunk 0)
src/io.s           raw-syscall I/O, printf-like formatter, parsing, env, clock (Chunk 0)
src/dsp.s          16-voice AVX2+FMA synthesis engine, PolyBLEP4/BLAMP4, 2x HIIR OS, ZDF ladder (Chunk 0)
src/fx.s           24 kHz/48 kHz float32 spatial FX, FDN reverb, shimmer, mastering EQ/TP limiter/TPDF (Chunk 0)
src/presets.s      procedural 4,096-cue synthesizer + bijective name mapper (Chunk 0)
src/audio.s        live audio pipe backend (aplay) with CLOEXEC exec handshake (Chunk 0)
src/ui.s           1280×800 studio console renderer + unified input dispatcher (Chunk 1, lazy)
src/font.s         compact vector stroke typography (59 glyphs, 408 B) (Chunk 1, lazy)
src/x11.s          raw X11 wire-protocol client, event loop, 1-scanline PutImage (Chunk 1, lazy)
src/preset_text.s  verbatim 672-string scene/texture/name corpus (26,366 B) (Chunk 2, lazy)
include/celluloid.inc  the single shared ABI contract
```

---

## Two-stage W^X lazy self-unpacking ELF (`27,509 B`)

To achieve a **16.14× binary-size reduction** from v2.0 (`444,064 B` → `27,509 B`)
while running a full float32, 2× oversampled, scoring-stage synthesis and
mastering pipeline in pure x86-64 assembly (strictly W^X clean), `tools/pack.py`
links the ten application objects into three fixed-address chunks and wraps them
in a minimal 176-byte ELF64 container (`PT_LOAD R E` at `0x400000` +
`PT_GNU_STACK RW`):

| Region | Virtual address | Packed bytes | Unpacked bytes | Static `.bss` | Loaded when |
|---|---|---:|---:|---:|---|
| ELF64 header + 2 Phdrs | `0x400000` | 176 | — | 0 | Kernel load |
| Stage-0 (`src/stage0.s`) | `0x4000B0` | 178 | — | 0 | Kernel load |
| Stage-1 (`src/loader.s`) | `0x480000` | 2,494 | 2,955 | 0 | Startup (unpacked by Stage-0) |
| Chunk 0 (Core DSP/FX/CLI) | `0x500000` | 13,292 | 30,948 | 408,213 | Startup (unpacked by Stage-1) |
| Chunk 1 (UI/Font/X11) | `0x600000` | 3,608 | 7,544 | 11,776 | Lazy (`--shot` or GUI only) |
| Chunk 2 (Verbatim text corpus) | `0x700000` | 7,761 | 26,366 | 0 | Lazy (`--list`, `--show`, UI) |
| **Total packed ELF** | — | **`27,509`** | `67,813` | `408,213` (C0) | — |

### Stage-0 (`src/stage0.s`, `178 B`)
1. Preserves kernel `rsp` (`argc`/`argv`/`envp`) untouched on the stack.
2. Maps a `4,096 B` `PROT_READ|PROT_WRITE` page at `0x480000` (`MAP_FIXED|MAP_PRIVATE|MAP_ANONYMOUS`).
3. Decompresses `loader.s` using an optimal DP-encoded **NRV-S5** bitstream (`K = 5` low offset bits) and applies a bijective inverse `0xE8` call-target filter (`repne scasb`).
4. Writes the exact virtual address of the compressed chunk payload directly after `loader_hdr`.
5. Calls `mprotect(0x480000, 4096, PROT_READ|PROT_EXEC)` and jumps to `0x480000` (`loader.s _start`).

### Stage-1 (`src/loader.s`, `2,955 B` raw / `2,494 B` packed)
A pure x86-64 assembly **StateMap-PAQ v5-256** arithmetic context-mixing decoder
with bit-exact parity to the build-time host encoder (`tools/pack_cm.c`):

- **W^X guarantee:** `loader_load_chunk(edi = 0|1|2)` probes via `mprotect(addr, 1, prot)` if already loaded; otherwise maps a `768 KiB` (`0xC0000`) anonymous `RW` window for Chunk 0 (`108/192` pages used) or `64 KiB` for Chunks 1/2 at `0x500000 + (id << 20)` plus a transient `23.6 MiB` work arena, decodes, applies inverse x86-64 BCJ (`E8`/`E9`/`0F 8x`/RIP-relative `modrm == 0x05`) for executable chunks 0 and 1, flips only the code/rodata pages to `PROT_READ|PROT_EXEC` (Chunks 0/1) or `PROT_READ` (Chunk 2) leaving `.bss` strictly `RW`, and immediately `munmap`s the entire work arena.
- **Compression model:**
  - Three specialized modes: Mode 0 (x86-64 `.text` with stateful instruction parser, `sr`/`rv` state keys, and 24 3-byte feature packs), Mode 1 (`.rodata` with byte-parity context), and Mode 2 (7-bit ASCII text with section/column/word-hash contexts).
  - Chunk 1 warms its model states on BCJ-filtered Chunk 0 so Chunk 1 `.text` benefits from cross-chunk instruction statistics.
  - 64-feature bit-history hash table (`2^21` 4-way associative buckets) + uncapped floating-point StateMap + 8 indirect byte-prediction contexts (`ictab`).
  - 6 base + 6 cascaded residual meta-mixers (`256` rows each) updated online with scalar IEEE-754 float32 Adagrad (`lr = 0.11`, meta `lr2 = 0.007`, `eps = 3.0`) and exact x87-computed `stretch[4096]` / `squash[4096]` lookup tables.

### Unpacked build (`build/celluloid86.raw`, `70,960 B`)
`make` also emits `build/celluloid86.raw` directly via `ld -z noexecstack --build-id=none -s`:
- `.text = 31,150 B`, `.rodata = 7,304 B`, `.chunk2.rodata = 26,366 B`, `.data = 0 B`, `.bss = 420,000 B` (ELF file `70,960 B`).
- Instant startup and **`480 kB`** live `VmRSS` (`412 kB VmData`) for zero-latency CLI batching.

---

## ABI contract

`include/celluloid.inc` is the single source of truth shared across all modules:

| Symbol | Calling convention | Purpose |
|---|---|---|
| `dsp_init` | `rdi = preset*` → `eax=0` | Set MXCSR FTZ/DAZ, unpack constants, select patch, clear voices/FX |
| `dsp_set_macros` | `rdi = s8[8]` | Slew live Timbre DNA macro offsets (`tau = 20 ms`, snapped pre-frame 0) |
| `dsp_fx_update_live` | `rdi = preset*`, `rsi = s8[8]` | Smoothly update FX send/T60/filter parameters without clearing delay/reverb rings |
| `dsp_voicing_notes` | `edi=root, esi=voicing, edx=cat, rcx=u8[8]` → `eax=count` | Expand `1`/`5TH`/`TRI`/`OPEN` feel-matched chord notes |
| `main_export_cue_wav` | `edi=preset, esi=note, edx=voicing, rcx=s8[8]` → `eax=ok` | Write `./celluloid86-XXXX.wav` (6 s, 48 kHz stereo) |
| `dsp_note_on` | `esi = midi note`, `edx = velocity` → `eax=0` | Trigger a voice (click-free stealing via `dsp_steal_lr` decay) |
| `dsp_note_off` | `edi = midi note` (`0` = all) | Enter exponential release with harmonic damping |
| `dsp_render_block` | `rdi = s16 stereo out`, `esi = frames` → `eax` | Render 48 kHz S16 stereo in mult-of-8 sub-blocks (`<= 96` frames) |
| `dsp_fx_init` / `dsp_render_fx` | see include | 24/48 kHz float32 FX bus + mastering + TPDF S16 conversion (`src/fx.s`) |
| `dsp_is_active` | → `eax=1/0` | Gate, release, or FX tail (`dsp_tail = 432,000` / 9.0 s) still audible |
| `preset_get` | `edi = index` → `rax = record*` | Procedurally synthesize 40-byte preset record on demand |
| `preset_build_*` | `rdi = record*`, `rsi = buffer` → `eax = len` | Build name/scene/texture/description (lazy-loads Chunk 2) |
| `ui_init` / `ui_render_band` | `rdi = ctx*`, `esi = row`, `rdx = 1280 px buf` | Render 1280×800 console & stream scanlines (Chunk 1) |
| `ui_click` / `ui_drag` / `ui_release` / `ui_key` | `rdi = ctx*`, `esi`/`edx` → `eax=changed` | Unified 12-action UI input dispatcher (Chunk 1) |
| `x11_run` | → `eax` | Interactive X11 session (Chunk 1) |
| `audio_live_start/write/stop` | see include | Optional `aplay` pipe (`src/audio.s`) |

---

## DSP engine (`src/dsp.s`, `src/fx.s`)

Requires **x86-64 + AVX2 + FMA + F16C** (zero AVX-512 / EVEX instructions).
FTZ/DAZ (`0x8040` in MXCSR, preserving round-to-nearest-even `RC=00`) are
enabled at `dsp_init` to eliminate denormal stalls.

### Voice architecture (`src/dsp.s`, `12,504 B` code, `1,939 B` `.rodata`, `7,968 B` `.bss`)

- **16 voices × `384`-byte L1-resident records** (`6,144 B` total, `V_SIZE=384, V_BIAS=128`),
  addressed via disp8-biased base registers (`rbp = dsp_fc + 128`, `rbx = p_base + 128`,
  `r15 = voice + 128`, `r14 = rsp + 128`).
- **Mult-of-8 sub-blocks (`<= 96` frames, 500 Hz control rate)** with 8-wide AVX2 inner loops:
  - **High-precision math:** Remez degree-5 `dsp_exp2` with exact f32 `1/12` (`<= 0.0005 c` tuning error across MIDI 12..108) and Remez degree-9 `dsp_sin8` (`-136.1 dB` max error, `-163.2 dBc` max spur).
  - **Branchless 4th-order antialiasing:** cubic B-spline `PolyBLEP4` and `PolyBLAMP4` residuals for saw, square, 25% pulse, stereo 7-saw supersaw (scaled `2.25×` for centered balance), triangle, and fixed Wave 7 (`0.5 * (saw + square)`). Pitch-centered detune keeps fundamentals dead on concert pitch.
  - **Physical & acoustic modeling per family:**
    - *FM (`eng 2`)*: decoupled pure-sine modulator, Carson-rule anti-alias index cap, detuned stereo carrier pair (`±` evolving chorus), strike feedback, and inharmonic bell ratios.
    - *Choir (`eng 3`)*: analytically DC-free Rosenberg differentiated glottal pulse (`OQ=0.62`, softened toward sine at high `dt` to suppress high-note foldback) driving a **pre-SVF** 3-formant (`+F1 − F2 + F3`, boosted F3 singer's formant) vowel-morph filter bank (`v0 /u/` .. `v4 /i/`).
    - *Brass (`tex 5`)*: phase-aligned `0.55 * saw_blep4 − 0.45 * brass_pm` lip-buzz wave-steepening horn core.
    - *Strings (`tex 1`)*: Helmholtz slip-stick shape (`saw_blep4 − 0.16 * sin`) plus BP bow rosin noise (`1.3–4.2 kHz`).
    - *Felt Piano / Harp (`tex 0, 7`)*: wire stiffness inharmonicity `B` scaling partials, velocity-shaped LP hammer transient (`650–2600 Hz`), and Nyquist partial muting (`ov_rat * dt >= 0.45`).
    - *Flute / Organ / Sub / Hybrid*: 50 ms BP breath-jet chiff (`tex 8`), 16' rank & balanced drawbars (`tex 9`, decoupled from `tex 14` Drone), phase-locked sub + warm H2/H3 (`eng 5`, mono-centered), and `[2.756, 5.404, 1.4142]` metallic strike partials (`tex 15`). Noise textures (`tex 11`) use a 3-pole pink filter.
  - **Single-pass 2× `HIIR-4c` oversampling + nonlinear filters:**
    - Equiripple 4-coeff polyphase allpass halfband (`0.000057 dB` passband ripple to 19 kHz) wraps both the filter and saturator at 96 kHz.
    - `LP24`: true ZDF **4-pole nonlinear OTA ladder** (`k` capped `4.02`, 1-step Newton-Raphson, `-6 dB` internal headroom). `LP12/BP/HP/Notch`: Cytomic **TPT SVF** (`k_min=0.14` on BP/HP/Notch).
    - **Hz-domain cutoff modulation** with per-sample 96 kHz linear ramp (eliminates 500 Hz zipper spurs and fixes the legacy `+0.005` R-channel skew).
    - **Asymmetric tube/tape waveshaper** (`tanh_p54` with drive-proportional bias for even-harmonic H2 warmth, exact small-signal gain norm, and 11.5 Hz DF2T DC blocker), followed by a **2-band per-voice acoustic body/soundboard TPT peaking EQ** (non-Choir).
  - **Expression & articulation:**
    - Exact `r32` exponential decays/releases (fixing legacy `DC_45` 10×-too-fast decay and `DC_120` pluck clamp typos).
    - RC capacitor attacks (`< 30 ms`) and C1 smoothstep S-curve swells (`>= 30 ms`), velocity-scaled.
    - Key-tracked decay/release/filter-env times, harmonic release damper, `-90 dBFS` ramp-to-0 release tail, click-free voice-steal exponential tail (`dsp_steal_lr`, `tau=1.5 ms`), delayed-onset vibrato with per-voice rate jitter, 2-pole orthogonal Brownian micro-drift (`PR_GLIDE`), wired `PR_VEL_SENS` / `PR_PENV`, zero-zipper live macro slew (`tau=20 ms`), and `dsp_tail = 432,000` (9.0 s).
- **Throughput:** **`22.0–39.2× realtime`** single-voice (`--bench --seconds 4`, uncontended; `29.27–29.53× RT` on preset 173, `39.18× RT` on preset 741), **`15.20× RT`** 4-voice 10 s chord render (`657.9 ms` incl. WAV I/O).

### Spatial FX & mastering bus (`src/fx.s`, `7,967 B` code, `1,664 B` `.rodata`, `398,048 B` `.bss`)

```
mix_buf (<= 96 frames × stereo float32 @ 48 kHz)
   │
   ├── 19-tap Blackman Half-Band FIR (48 kHz → 24 kHz float32 bus)
   │     ├─ 6-tap staggered Solina ensemble chorus (Hermite4, dual-rate sine, 135 Hz HPF, 8.5 kHz BBD LPF)
   │     ├─ 1.0 s true stereo ping-pong tape delay (Hermite4, 110/180 Hz LF cut, dual-pole LP, Padé sat, wow/flutter, ducking)
   │     └─ grain-free octave shimmer (260 Hz HP, 4-pole BW2 AA @ 4.2 kHz, 85.3 ms dual-grain Hann OLA, 90° L/R, ±3c detune, BW2 LP @ 7.2 kHz)
   │   19-tap Blackman Half-Band FIR (24 kHz → 48 kHz)
   │
   ├── 48 kHz float32 scoring-stage reverb
   │     ├─ 16-tap Abbey-Road/AIR early reflections (8.3–62.5 ms, 6.5 kHz air LP)
   │     ├─ shared 12–38 ms pre-delay (+1.48 ms R offset) + 110 Hz input HPF
   │     ├─ 4-stage stereo Schroeder allpass diffuser
   │     └─ interleaved 8-line prime FDN ([1409..3803] samp, vgatherdps Hermite4, per-sample sine mod,
   │        Jot per-line T60+HF damping, 15 Hz DC block, orthogonal sign-flipped rotated Hadamard Q)
   │
   ▼ 48 kHz float32 Hollywood mastering bus
   NaN/Inf guard → sub_hp25 (25 Hz BW2) → M/S (side_hp LR4 @ 165 Hz + side_air +1.2 dB @ 2.8 kHz)
   → mud_350 (-1.2 dB) → silk_3800 (-0.3 dB) → air_8500 (+2.8 dB)
   → transformer/tape Padé sat + 10 Hz DC servo → ult_lp19k (19 kHz BW2)
   → dual-stage log2 soft-knee glue compressor (-14 dBFS, 2:1, +1.5 dB makeup)
   → 32-sample Kaiser true-peak lookahead limiter + C2 ceiling (-1.21 dBFS)
   → deterministic AVX2 TPDF dither → unbiased S16LE 48 kHz + scope/peak telemetry
```

All internal delay, chorus, shimmer, diffuser, and FDN rings run in **32-bit
IEEE float** (no legacy 16-bit tank noise or 12 kHz Nyquist wall). Total
`src/fx.s` `.bss` is **`398,048 bytes`** (`~388.7 KiB`), keeping the pure `T11`
reverb IR decay smooth (`decay_mono 0.983`, `RT60 4.34 / 5.58 / 5.38 / 3.94 s` at
125/500/2k/8k Hz, `End50 -88.69 dBFS`).

---

## Procedural preset library (`src/presets.s`, `src/preset_text.s`)

- `src/presets.s` (`1,036 B` code + `1,254 B` `.rodata`, `165 B` `.bss`): pure-integer
  procedural generator emitted by `tools/gen_presets.py` (verified byte-exact
  across all `163,840` record bytes via `tools/gen_presets.py --check`), constructing
  any `40`-byte record on demand from 16-archetype and 16-feel tables plus a
  bijective 64×64 adjective/noun permutation locking preset `0000` to
  `"Amber Aperture"`.
- `src/preset_text.s` (Chunk 2, `26,366 B` raw / `7,761 B` packed): preserves all
  **672 strings** (16 feels, 64 adjectives, 64 nouns, 256 scenes, 256 textures)
  **100% verbatim** at `0x700000`, unpacked lazily only when text is queried.

---

## UI renderer, vector font & X11 client (`src/ui.s`, `src/font.s`, `src/x11.s`)

All UI code lives in **Chunk 1** (`0x600000`, `7,544 B` raw / `3,608 B` packed,
`11,776 B` static `.bss`) and is never loaded for CLI audio rendering:

- **Typography (`src/font.s`, `408 B`):** 59 compact polyline vector glyphs drawn
  via 12.4 fixed-point integer DDA lines (`ui_text_ex`) with automatic small-caps
  scaling, italic shear, and bold stroke doubling across 7 visual styles.
- **Studio console (`src/ui.s`, `4,053 B` code + `1,084 B` `.rodata`):** renders
  1px-chamfered hardware-rack panels via column-major static box/label tables, a
  3-byte RGB palette (`36 × 3 B` for chrome + 16 feel accents), live oscilloscope
  and L/R peak meters, 6-bar ADSR/FLT telemetry, 8 vertical Timbre DNA macro
  faders, 8-card cue shelf, and a 2-octave keyboard with voicing highlights.
- **Lazy canvas + 1-scanline X11 streaming (`src/x11.s`, `1,846 B` code):**
  allocates the 1280×800 offscreen canvas lazily via anonymous `mmap` only on the
  first UI frame and streams scanlines via `PutImage` over `/tmp/.X11-unix/X<N>`
  using template X11 packets.

---

## Memory budget (measured)

| Consumer | Bytes | Kind |
|---|---:|---|
| `build/celluloid86` on disk (ELF + Stage-0 + Stage-1 + Chunks 0/1/2) | **27,509** | ELF file (`R E`) |
| `build/celluloid86.raw` on disk (unpacked static ELF) | **70,960** | ELF file |
| Chunk 0 static `.bss` (`main` + `io` + `dsp` + `fx` + `audio` + `presets`) | **408,213** | `.bss` (`398,048 B` float32 FX pool) |
| Chunk 1 static `.bss` (`ui` + `x11`, lazy-loaded for UI/shots only) | 11,776 | `.bss` |
| Steady-state `VmRSS` during `--bench` (`build/celluloid86`, `/proc`) | **476 KB** | Live resident set (`736 KB VmData`) |
| Steady-state `VmRSS` during `--bench` (`build/celluloid86.raw`, `/proc`) | **480 KB** | Live resident set (`412 KB VmData`) |
| Transient unpack peak `VmHWM` (`build/celluloid86`, `munmap`'d pre-`main`) | 19,968 KB | Temporary Stage-1 PAQ arena |

# Architecture

CELLULOID 86 is a single statically linked Linux x86-64 ELF. It has no dynamic
section, no libc, no interpreter, and no heap. The whole instrument is ten GNU
`as` (Intel syntax) translation units plus one shared include file.

```
src/main.s        CLI parser, WAV/BMP writers, benchmark, _start
src/io.s          raw-syscall I/O, decimal/integer parsing, env, sleep, clock
src/dsp.s         16-voice SSE2 synthesis engine + voice FX sends
src/fx.s          stereo FX bus, FDN reverb, limiter and S16 output stage
src/presets.s     4,096 × 40-byte packed preset records
src/preset_text.s feels, scenes, textures, names, runtime text builders
src/audio.s       live audio pipe backend (aplay) with CLOEXEC exec handshake
src/ui.s          1280×800 band-based software UI renderer + input mapping
src/font.s         generated 8-bit alpha glyph atlases (7 fonts × 102 glyphs)
src/x11.s          raw X11 wire-protocol client, event loop, audition state machine
include/celluloid.inc  the single shared ABI contract
```

## Build and binary layout

```bash
as --64 -Iinclude -o build/x.o src/x.s
ld -z noexecstack --build-id=none -s -o build/celluloid86 build/*.o
```

- Output type: `ELF 64-bit LSB executable, x86-64, statically linked, stripped`.
- No dynamic section; no PLT/GOT runtime dependencies; no libc startup files.
- Entry point `_start` is in `src/main.s`. It reads `argc`/`argv`/`envp` from the
  initial stack, calls `io_init_environ`, ignores `SIGPIPE`, runs the CLI, and
  exits with `exit_group`.
- The linker `-s` flag strips local symbols; `-z noexecstack` marks the stack
  non-executable; `--build-id=none` keeps the file small.

### Section sizes

| Section | Bytes | Notes |
|---|---:|---|
| `.text` | 51,429 | All executable code (DSP, FX, UI, X11, CLI, text builders) |
| `.rodata` | 385,968 | Font atlases (7 fonts, 168,662 bitmap bytes); preset table 163,840; text pools + DSP/UI/CLI data |
| `.data` | 328 | Small writable scalars and effect descriptors |
| `.bss` | 668,728 | Zero-filled working memory (voices, doubled delay/pre-delay/shimmer rings, scope buffers, X11/band buffers); pages faulted on demand |
| ELF file | 444,064 | Headers + sections above, stripped |

The larger `.bss` reflects the expanded 384-byte voice records (`V_SIZE`),
doubled stereo delay lines (`32,768` floats each for dynamic ping-pong timing),
stereo reverb pre-delay (`4,096` floats each), stereo shimmer ring (`4,096`
floats), and live oscilloscope ring/point buffers (`fx_scope_l/r`,
`ui_scope_pts/_r`). No heap allocator is used.

ISA note: the ABI is written in Intel syntax with RIP-relative addressing and
is position-dependent (`ET_EXEC`) for compact absolute data references.

## ABI contract

`include/celluloid.inc` is the single source of truth. All modules agree on:

| Symbol | Calling convention | Purpose |
|---|---|---|
| `dsp_init` | `rdi = preset*` → `eax=0` | Select patch, clear voices/FX |
| `dsp_set_macros` | `rdi = s8[8]` | Apply live Timbre DNA macro offsets without cutting active voices or FX tails |
| `dsp_fx_update_live` | `rdi = preset*`, `rsi = s8[8]` | Smoothly update FX send/filter parameters without clearing delay/reverb rings |
| `dsp_voicing_notes` | `edi=root, esi=voicing, edx=cat, rcx=u8[8]` → `eax=count` | Expand `1`/`5TH`/`TRI`/`OPEN` feel-matched chord notes (`src/main.s`) |
| `main_export_cue_wav` | `edi=preset, esi=note, edx=voicing, rcx=s8[8]` → `eax=ok` | Write `./celluloid86-XXXX.wav` (6 s, 48 kHz stereo) |
| `dsp_note_on` | `esi = midi note`, `edx = velocity` → `eax=0` | Trigger a voice (note: first arg is in `esi`) |
| `dsp_note_off` | `edi = midi note` (`0` = all) | Enter release |
| `dsp_render_block` | `rdi = s16 stereo out`, `esi = frames` → `eax` | Render 48 kHz S16 stereo |
| `dsp_fx_init` | `rdi = preset*` → `eax` | Reset FX state and map preset FX bytes (`src/fx.s`) |
| `dsp_render_fx` | `rdi = s16 stereo out`, `esi = frames ≤ 256` → `eax` | Process `mix_buf` through FX, update live scope/peak telemetry, and write S16 (`src/fx.s`) |
| `dsp_is_active` | → `eax=1/0` | Gate, release, or FX tail still audible |
| `preset_get` | `edi = index` → `rax = record*` | Clamped random access |
| `preset_build_*` | `rdi = record*`, `rsi = buffer` → `eax = len` | Build name/scene/texture/description |
| `ui_init` | `rdi = ctx*` | Default UI state (`UI_SIZE = 128`) |
| `ui_render_band` | `rdi = ctx*`, `esi = band_y`, `rdx = 1280×16 px buf` | Draw one 16-row band |
| `ui_click` / `ui_drag` / `ui_release` / `ui_key` | `rdi = ctx*`, `esi`/`edx = input` → `eax=changed` | State transitions including knob drag/double-click |
| `x11_run` | → `eax` | Interactive X11 session |
| `audio_live_start/write/stop/active` | see include | Optional `aplay` pipe |
| `io_*` | see include | Syscall and formatting helpers |

All code preserves the System V callee-saved registers (`rbx`, `rbp`,
`r12`–`r15`). No module calls libc. Cross-module helpers are limited to the
names above; everything else is local (`.L...`) or file-private.

## DSP engine (`src/dsp.s`, `src/fx.s`)

Baseline x86-64 + SSE2 only. FTZ/DAZ are enabled to make denormals impossible
in the recursive filter and reverb paths. Voice synthesis lives in `src/dsp.s`;
the stereo effect bus and output stage live in `src/fx.s` (the two files share
`mix_buf` and the preset byte layout).

### Voice architecture

- Up to **16 voices** in a **384-byte** voice record (`V_SIZE`). Allocation
  prefers an unused voice, then the released voice with the lowest envelope,
  then steals the active voice with the lowest envelope. Normal note-off enters
  an exponential release; there is no hard cut.
- Per voice:
  - two PolyBLEP oscillators (`PR_WAVE1`, `PR_WAVE2`), sub oscillator, and a
    stereo noise source; subtle per-voice stereo note panning (mono-centered
    below MIDI 50 and on Sub/Warm Bass);
  - **symmetric detune**: osc1 runs half the detune below the note, osc2 half
    above; FM carrier stays locked to the note while osc2 modulates;
  - 8 wave shapes: `0` sine, `1` triangle, `2` saw, `3` square, `4` pulse 25 %,
    `5` **stereo 7-saw supersaw**, `6` hollow (sine + 2nd harmonic), `7` saw +
    square hybrid;
  - 8 engine flavors with archetype-specific realism: delayed vibrato (Strings,
    Brass, Flute), lip-bloom filter ramp (Brass Swell), chord-safe rhythmic
    amp/filter gate + alternating +1 octave sine ping (Arp Pulse, `tex == 12`),
    moving **stereo** feel-shifted vowel formants (Choir Pad), adaptive organ
    drawbars driven by cutoff + drive (Cathedral Organ), wool-LP hammer
    transient and register-scaled decay (Felt Piano / Harp), band-pass
    breath-jet chiff (Breathy Flute), and inharmonic FM / Hybrid partials.
  - Stereo TPT state-variable filter (`LP24`, `LP12`, `BP`, `HP`, `Notch`),
    control-rate octave filter modulation interpolated per sample, pitch
    envelope, slow analog drift, per-voice drive, ADSR, LFO (5 shapes), and
    per-engine loudness trims.
- Live macro tweaks (`dsp_set_macros`) update synthesis and FX parameters in
  real time without resetting active voices or tails.

### Signal flow

```
preset bytes + live s8[8] macro offsets
   │
   ▼
voice allocator (≤16) ──► osc1 (+stereo companions) + osc2 + sub + noise
   │                       (+ stereo formants / drawbars / arp ping / chiff)
   │                              │
   │                              ▼
   │                    stereo TPT SVF ◄── filter env + lip bloom + vel + LFO
   │                              │
   │                    drive + ADSR VCA (arp gate, delayed vibrato, pan)
   ▼                              ▼
voice mix (stereo mix_buf) ──► 3-tap ensemble chorus ──► dynamic ping-pong delay
                                                         (32,768-float rings)
                                    ┌──────────────────────────────┤
                                    │ (dry)                        ▼ (send)
                                    │          stereo air shelf + stereo octave
                                    │          shimmer (2,048-sample cosine)
                                    │          + dynamic pre-delay (9..40 ms L)
                                    │          + 4 diffusion allpasses
                                    │          + 8-line modulated FDN (cross-blend)
                                    ▼                              │
                                    └──────────────► sum ◄─────────┘
                                                      │
                                    bus warmth (Grit macro) → low-end mono fold →
                                    DC blocker → limiter → soft-knee clip →
                                    TPDF dither → S16 stereo 48 kHz + scope/peak telemetry
```

- **`src/fx.s`** exports live telemetry for the UI: `fx_scope_l/r` (256 floats
  each, 4:1 downsampled post-master), `fx_scope_pos`, and `fx_peak_l/r`.
- **Delay**: doubled 32,768-float L/R lines (~682 ms max) with per-cue dynamic
  timing (`tex_delay_ms × cat_delay_scale`), feedback (0.32..0.64), and damping.
- **Reverb**: dynamic stereo pre-delay (4,096 floats/ch, 9..40 ms L / 1.16× R),
  4 diffusion allpasses, and an 8-line modulated Walsh-Hadamard FDN with
  mono-compatible stereo cross-blend (`0.66 / 0.34`) and feel-biased decay.
- **Shimmer / air**: true stereo air shelf (`air_lp_l/r`) and 2,048-sample
  raised-cosine stereo octave shimmer (`shim_buf_l`, quadrature R tap).

### Numerical strategy

- `exp2`/`log2`/`sin`/`tan` use SSE2 polynomial approximations with range
  reduction (no x87 transcendentals). FTZ/DAZ are enabled.
- Rendering is deterministic: noise, drift, and TPDF dither are seeded strictly
  from the preset table, producing byte-identical WAVs across runs.

## Preset storage and text composition

- `src/presets.s`: `.rodata` label `preset_table`, `4096 × 40 = 163,840` bytes.
  Record ABI (`PRESET_SIZE = 40`) is unchanged.
- `src/preset_text.s`: 16 feels, 64 adjectives, 64 nouns, 256 scenes,
  256 textures, pointer tables, and runtime builders.
- `tools/gen_presets.py` uses `build_name_table()` for a feel-matched bijective
  64×64 assignment (locking `0000` to `"Amber Aperture"`) with greedy snake
  draft and neighbor-repeat spacing.

## UI renderer (`src/ui.s`, `src/font.s`)

### Band rendering

- Screen: `1280 × 800`, pixel = `uint32 0x00RRGGBB`.
- Band: `1280 × 16` pixels (`81,920` bytes), 50 bands total, zero full-screen
  framebuffer. Both X11 and `--shot` use `ui_render_band`.

### Visual system (Luxury Scoring-Stage Console)

- Unified per-feel accent (`ui_accents`) drives the active feel rail, Play
  button, knob LED arcs/needles, dual-trace oscilloscope, meter bars, active
  piano key, voicing pill, and cue selection over neutral brushed obsidian and
  warm champagne ivory chrome.
- Left sidebar (`236 px`): `Celluloid 86` editorial wordmark, 16 feel rows,
  footer spec (`v2.0`).
- Top bar: status LED, `SCORING CONSOLE | 48 kHz · 16V · SSE2 · 4096 CUES`,
  `RANDOM`, `EXPORT WAV` (with save flash), and audio status pill.
- Hero: feel/cue breadcrumb, archetype badge pill, 52 px Cormorant Garamond
  title, dynamic-height accent quote rule, italic scene sentence, texture
  signature, `AUDITION`/`PLAYING`, prev/next, and `RESET`.
- Right shelf (`322 px`): texture filter strip (`ALL TEXTURES` / 16 archetypes)
  and 8 cue cards with texture tags.
- Signal console (`656 × 240`): dual-trace stereo oscilloscope (`fx_scope_l/r`
  when playing, preset-derived stereo harmonic preview when idle), calibrated
  16-segment L/R peak LED bridge with center-rail dB ticks, mini ADSR and filter
  response curves, and patch telemetry readout.
- Timbre DNA rack (`656 × 194`): 8 interactive machined rotary knobs with
  top-left metallic bevel, 12 o'clock detent tick, 2.2 px LED arc, needle tip
  dot, vertical drag, double-click reset, and signed delta readouts.
- Play surface (`1000 × 124`): octave −/+, feel-matched chord voicing pills
  (`1`, `5TH`, `TRI`, `OPEN`), red felt strip, and symmetric 2-octave keyboard.

### Fonts

- Cormorant Garamond and Manrope (OFL) rasterized offline by `tools/gen_fonts.py`
  into **7 fonts × 102 glyphs** (168,662 bitmap bytes in `src/font.s`):
  `FONT_DISPLAY` (52), `FONT_ITALIC` (21), `FONT_UI` (13), `FONT_LABEL` (11),
  `FONT_CUE` (14), `FONT_BRAND` (42), `FONT_VAL` (12).

### State and input

`UI_CTX` is **128 bytes** (`UI_SIZE`), holding navigation/playback fields plus
`UI_TEX_FILTER`, `UI_VOICING`, `UI_MACROS` (`8×s8`), `UI_EXPORT_FLASH`,
`UI_EXPORT_REQ`, `UI_EXPORT_OK`, `UI_DRAG_KNOB`, `UI_DRAG_START_Y`,
`UI_DRAG_START_VAL`, `UI_MACROS_DIRTY`, `UI_LAST_KNOB`, and `UI_LAST_CLICK_MS`.

- `ui_key`: arrows, `[`/`]` texture filter, Space/Return, Z/X octave, `v`
  voicing, `r` reset macros, `p` export WAV, and `a..k` notes.
- `ui_click` / `ui_drag` / `ui_release`: sidebar, filter strip, cue cards,
  `RANDOM`, `EXPORT WAV`, `RESET`, prev/next, Play, knob vertical drag and
  double-click reset, octave −/+, voicing pills, and piano keys.

## X11 client (`src/x11.s`)

CELLULOID 86 is its own X11 client; no libX11 is linked.

1. Read `DISPLAY` (`:N`, `:N.S`, `unix:N`), connect to
   `/tmp/.X11-unix/X<N>` with `socket(AF_UNIX, SOCK_STREAM, 0)`.
2. Send the LSB-first X11 11.0 setup request and select the 24-bit TrueColor
   visual.
3. Create a 1280×800 `InputOutput` window, GC, `WM_NAME`, and `WM_CLASS`
   (`Celluloid86`), map, and stream all 50 bands via `PutImage`.
4. Event loop via `poll`: `Expose`, `KeyPress` (including `r`, `v`, `p`, `[`,
   `]`), `ButtonPress`, `ButtonRelease` (`ui_release`), and `MotionNotify`
   (`ui_drag` while dragging), plus live macro push (`UI_MACROS_DIRTY`),
   voicing chord re-trigger, and `UI_EXPORT_REQ` WAV save.
5. `WM_NAME` format remains `CELLULOID 86 | cue=… | playing=… | note=… |
   octave=… | audio=…`.

### Audition state machine

- Audio starts lazily on the first play request. On play / preset / note change
  while playing: `dsp_init(preset_get(cur))`, `dsp_note_on(note, 105)`, then
  `audio_live_start()` if no backend is connected.
- With a backend: each loop renders 1024 frames (4 KB) with `dsp_render_block`
  and writes them to the `aplay` pipe. Pipe writes pace the loop at real time;
  `UI_TICK` advances and the frame redraws about every third block.
- Without a backend: `UI_AUDIO_LIVE = 0`, `UI_STATUS = 1`; playing keeps animating
  with a short sleep instead of blocking and remains exportable via CLI.
- On release: `dsp_note_off(0, 0)` releases all voices, and the loop keeps
  rendering the FX tail while `dsp_is_active()` and a backend is connected, then
  calls `audio_live_stop()`. Escape or window destroy stops the backend and closes
  the socket.

Limits: local unix sockets only; no Xauthority cookie exchange; no TCP displays.

## Live audio backend (`src/audio.s`)

- `audio_live_start` checks `CELLULOID_APLAY`, then `/usr/bin/aplay`,
  `/bin/aplay`, `/usr/local/bin/aplay`.
- It creates a data pipe and a CLOEXEC handshake pipe, forks, `dup2`s the data
  read end to stdin, and `execve`s `aplay -q -t raw -f S16_LE -r 48000 -c 2`
  with the inherited environment. If `execve` fails, the child writes the errno
  to the handshake pipe; the parent reads EOF on success or data on failure.
- `audio_live_write` loops on partial writes and `EINTR`; `EPIPE` marks the
  backend dead. `SIGPIPE` is ignored in `_start`. `audio_live_stop` closes the
  pipe and reaps the child with a bounded wait.

## CLI and file formats (`src/main.s`, `src/io.s`)

- `src/io.s` exports the `io_*` helpers: `write`/`read` loops, file open/close,
  string length/printing, unsigned decimal formatting, strict signed `atoi`,
  seconds-to-milliseconds parsing, `nanosleep`, `CLOCK_MONOTONIC` microseconds,
  and environment lookup backed by `io_environ`.
- WAV: 44-byte RIFF/WAVE header, PCM format 1, 2 channels, 48000 Hz, 16-bit,
  byte rate 192000, block align 4, data chunk pre-sized from
  `duration_ms × 48`. Rendering streams 2048-frame blocks (8 KB), so no
  minutes-long audio buffer is allocated.
- BMP: BITMAPFILEHEADER + BITMAPINFOHEADER with `height = -800` (top-down),
  32 bpp BI_RGB, pixel data copied directly from the UI's BGRX memory layout:
  4,096,054 bytes per 1280×800 frame.
- Benchmark: renders 512-frame blocks for `seconds × 48000` frames, times with
  `clock_gettime(CLOCK_MONOTONIC)`, then reports peak RSS from
  `/proc/self/status` `VmHWM` (with `getrusage` `ru_maxrss` as fallback). The
  `/proc` path is preferred because some sandbox kernels inflate `ru_maxrss`.
- Errors go to stderr; usage/range/I/O errors exit with code 2.

## Memory budget

| Consumer | Bytes | Kind |
|---|---:|---|
| Preset table (4096 × 40) | 163,840 | `.rodata` |
| Font atlases (7 × 102 glyphs, bitmaps) | 168,662 | `.rodata` |
| Preset text pools + pointer tables | ~32,000 | `.rodata` |
| Total `.bss` (voices, doubled FX rings, scope, X11, band) | 668,728 | `.bss` |

Peak RSS measured on the test VM (VmHWM via `/proc`): `--bench` **548–616 KB**
(uncontended across presets 0, 173, 741, 2937, 4062). No `brk`/`mmap` heap
allocator is used.

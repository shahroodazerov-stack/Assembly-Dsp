# Architecture

CELLULOID 86 is a single statically linked Linux x86-64 ELF. It has no dynamic
section, no libc, no interpreter, and no heap. The whole instrument is nine GNU
`as` (Intel syntax) translation units plus one shared include file.

```
src/main.s        CLI parser, WAV/BMP writers, benchmark, _start
src/io.s          raw-syscall I/O, decimal/integer parsing, env, sleep, clock
src/dsp.s         16-voice SSE2 synthesis engine + stereo FX + limiter
src/presets.s     4,096 × 40-byte packed preset records
src/preset_text.s feels, scenes, textures, names, runtime text builders
src/audio.s       live audio pipe backend (aplay) with CLOEXEC exec handshake
src/ui.s          1280×800 band-based software UI renderer + input mapping
src/font.s        generated 8-bit alpha glyph atlases (5 fonts × 102 glyphs)
src/x11.s         raw X11 wire-protocol client, event loop, audition state machine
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
| `.text` | 35,792 | All executable code (DSP, UI, X11, CLI, text builders) |
| `.rodata` | 339,180 | Font atlases 136,704; preset table 163,840; text pools 31,744; UI/code tables ~6.9k |
| `.data` | 344 | Small writable scalars and reverb descriptors |
| `.bss` | 465,640 | Zero-filled working memory; pages are faulted on demand |
| ELF file | 381,696 | Headers + sections above, stripped |

The large `.bss` is almost entirely two things: DSP voice/effect memory
(215,112 B, mostly the delay line and reverb tails) and the X11/screenshot band
buffer (81,920 B, shared by `--shot` and X11 in separate modules). A typical
run touches only ~350–470 KB resident memory; auditioning under Xvfb with a
live audio pipe raises peak RSS to ~670 KB.

ISA note: the ABI is written in Intel syntax with RIP-relative addressing and
is position-dependent (`ET_EXEC`) for compact absolute data references.

## ABI contract

`include/celluloid.inc` is the single source of truth. All modules agree on:

| Symbol | Calling convention | Purpose |
|---|---|---|
| `dsp_init` | `rdi = preset*` → `eax=0` | Select patch, clear voices/FX |
| `dsp_note_on` | `esi = midi note`, `edx = velocity` → `eax=0` | Trigger a voice (note: first arg is in `esi`) |
| `dsp_note_off` | `edi = midi note` (`0` = all) | Enter release |
| `dsp_render_block` | `rdi = s16 stereo out`, `esi = frames` → `eax` | Render 48 kHz S16 stereo |
| `dsp_is_active` | → `eax=1/0` | Gate, release, or FX tail still audible |
| `preset_get` | `edi = index` → `rax = record*` | Clamped random access |
| `preset_build_*` | `rdi = record*`, `rsi = buffer` → `eax = len` | Build name/scene/texture/description |
| `ui_init` | `rdi = ctx*` | Default UI state |
| `ui_render_band` | `rdi = ctx*`, `esi = band_y`, `rdx = 1280×16 px buf` | Draw one 16-row band |
| `ui_click` / `ui_key` | `rdi = ctx*`, `esi`/`edx = input` → `eax=changed` | State transitions |
| `x11_run` | → `eax` | Interactive X11 session |
| `audio_live_start/write/stop/active` | see include | Optional `aplay` pipe |
| `io_*` | see include | Syscall and formatting helpers |

All code preserves the System V callee-saved registers (`rbx`, `rbp`,
`r12`–`r15`). No module calls libc. Cross-module helpers are limited to the
names above; everything else is local (`.L...`) or file-private.

## DSP engine (`src/dsp.s`)

Baseline x86-64 + SSE2 only. FTZ/DAZ are enabled to make denormals impossible
in the recursive filter and reverb paths.

### Voice architecture

- Up to **16 voices**. Voice stealing picks the oldest/quietest suitable voice
  and restarts it from a zero-start attack. Normal note-off enters an
  exponential release; there is no hard cut.
- Per voice:
  - two PolyBLEP oscillators (`PR_WAVE1`, `PR_WAVE2`), sub oscillator, noise;
  - 8 wave shapes: `0` sine, `1` triangle, `2` saw, `3` square, `4` pulse 25 %,
    `5` supersaw stack (three oscillators), `6` hollow (sine + 2nd harmonic),
    `7` saw + square hybrid;
  - 8 engine flavors: `0` Analog Poly, `1` String Ensemble, `2` FM glass/bell,
    `3` Choir/Pad, `4` Pluck/Keys, `5` Sub Bass, `6` Organ/Drone, `7` Hybrid
    Texture. Engine behavior changes oscillator combination/FM/ring/saturation
    and trims cutoff (sub ≈ ×0.75, FM ≈ ×1.15, organ ≈ ×1.10). String and choir
    engines add a detuned companion oscillator on stack phases for ensemble
    width. The FM engine selects inharmonic modulator ratios (`wave2` index:
    1.0, 1.5, 2.0, 2.76, 3.5, 4.0, 1.414, 0.5) for bell-like partials.
  - Stereo TPT state-variable filter with `LP24` (cascaded), `LP12`, `BP`,
    `HP`, `Notch`; resonance maps to Q up to roughly 18.6.
  - Filter modulation in octaves: `PR_FENV_AMT`/`PR_FENV_DECAY` close a resonant
    filter envelope from the note start, `PR_VEL_SENS` opens the filter with
    velocity, and the LFO adds slow sweeps. The modulation factor is refreshed
    every 16 samples (control rate) to keep the engine fast.
  - Pitch envelope (`PR_PENV`: high nibble semitones, low nibble decay time)
    gives hits and basses a short downward pitch drop; `PR_GLIDE` sets a slow
    random analog pitch drift per voice (about ±2–6 cents).
  - A short attack-noise transient scaled by engine type (piano/pluck, hybrid,
    organ, bass) adds percussive realism.
  - Per-voice drive with normalized soft saturation.
  - ADSR envelope, exponential release.
  - LFO with sine, triangle, saw, square, and sample-&-hold shapes; drives
    vibrato (up to about ±20 cents), filter movement, and tremolo.
- Parameter byte mappings are documented in `include/celluloid.inc` and
  reproduced in `docs/PRESETS.md`.

### Signal flow

```
preset bytes
   │
   ▼
voice allocator (≤16) ──► osc1 (+companion) + osc2 + sub + noise
   │                                   (+ attack transient)
   │                              │
   │                              ▼
   │                    stereo TPT SVF ◄── filter envelope + velocity + LFO
   │                              │
   │                    drive + ADSR VCA (LFO tremolo,
   │                    pitch envelope + analog drift on oscillators)
   ▼                              ▼
voice mix (stereo) ──► two-tap chorus ──► ping-pong delay ──► shimmer / air shelf
                                                                     │
                                    ┌────────────────────────────────┤
                                    │ (dry)                          ▼ (send)
                                    │                   pre-delay ─► 2 diffusion
                                    │                   allpasses ─► 8 combs /
                                    │                   4 allpasses ─► LP return
                                    ▼                                │
                                    └──────────────► sum ◄───────────┘
                                                      │
                                                      ▼
                                    DC blocker ──► soft limiter ──► S16 stereo 48 kHz
```

- Chorus mixes two modulated delay taps per channel (576 ± 192 and 320 ± 96
  samples, quarter-cycle phase offsets) for a denser ensemble.
- Delay is a stereo ping-pong line; most of the DSP `.bss` is this ring buffer.
- Reverb is an 8-comb/4-allpass network with stereo spreading, preceded by a
  ~18.75 ms pre-delay and two input-diffusion allpasses; the comb bank is
  averaged and its return passes through a gentle low-pass to keep the tail
  smooth and avoid metallic fizz.
- Shimmer/air adds a high-frequency shelf to the dry signal and a high-passed
  send into the reverb before the DC blocker and limiter. The limiter caps
  full-scale output without hard clipping.
- `dsp_is_active()` stays true for a short tail period (about 2.5 s) after the
  last voice is gone, so the interactive loop can drain reverb/delay cleanly.

### Numerical strategy

- `exp2`/`log2`/`sin`/`tan` are implemented with SSE2 polynomial
  approximations and range reduction; there is no x87 transcendental reliance.
  Filter-envelope, velocity and LFO cutoff modulation is evaluated as
  `g * 2^octaves`; the `exp2` factor is recomputed every 16 samples per voice.
- Every parameter byte is clamped before mapping; `NULL` preset, zero frames,
  negative frames, and calls before `dsp_init` are handled safely.
- Voice output is summed in float, level-managed, soft-limited, and converted to
  signed 16-bit with saturation.

## Preset storage and text composition

- `src/presets.s`: `.rodata` label `preset_table`, exactly
  `4096 × 40 = 163,840` bytes. Index order is
  `category*256 + scene*16 + texture`. Bytes 36–39 append filter-envelope
  depth/decay, velocity sensitivity and the packed pitch-envelope byte; the
  original 0–35 layout (including all eight macro bytes) is unchanged.
- `src/preset_text.s`: category names/subtitles, 64 adjectives, 64 nouns,
  256 scene phrases, 256 texture phrases, pointer tables, and runtime builders.
  - Preset name = `adjective[name_id & 63] + " " + noun[name_id >> 6]`.
  - Full description = `scene + " " + U+2014 (em dash) + " " + texture + "."`.
  - `preset_build_scene` and `preset_build_texture` are exposed separately so
    the UI can style scene and sonic signature differently.
- No duplicate names or descriptions; bounds are handled by `preset_get`
  clamping `edi` into `0..4095`.
- `tools/gen_presets.py` is the deterministic asset compiler that writes both
  `.s` files. It checks phrase lengths, capitalisation, uniqueness, coverage,
  and record packing. See `docs/PRESETS.md`.

## UI renderer (`src/ui.s`, `src/font.s`)

### Band rendering

- Screen: `1280 × 800`, pixel = `uint32 0x00RRGGBB` (memory bytes B, G, R, 0).
- Band: `1280 × 16` pixels = `20,480` pixels = `81,920` bytes.
- 50 bands total. `ui_render_band(ctx, band_top, fb)` must completely overwrite
  all 20,480 pixels with correct clipping, for any band order. The QA suite
  verifies forward and reverse band order produce byte-identical frames.
- X11 sends each band with one `PutImage` request at `(0, band_top)`. `--shot`
  writes band rows to a top-down 32-bit BMP. There is no full-screen buffer.

### Visual system

- Background: obsidian gradient, warm radial glow driven by the active feel
  accent, subtle grain and vignette; SDF/analytic antialiased rounded rectangles,
  hairlines, and soft glows.
- Left sidebar: wordmark `CELLULOID 86`, subtitle, 16 feel rows with numbers,
  per-feel accent, gold active rail, footer stats.
- Top bar: engine status, 48 kHz / 16 voices / SSE2, 4096 cues, audio status
  pill (`LIVE AUDIO` vs `WAV EXPORT READY`).
- Hero: feel/cue breadcrumb, large Cormorant Garamond preset name, gold quote
  rule, scene sentence wrapped in italic serif, sonic signature in gold, Play
  pill, circular prev/next buttons.
- Right shelf: 8 visible cue rows (`UI_LIST_SCROLL` 0..248) with number, name,
  one-line texture excerpt, active accent highlight; clipped to its panel.
- Centerpiece: Signal Reel visualizer with sprocket rail, grid, mirrored stereo
  bar waveform, gradient accent bars, seed from preset bytes + `UI_TICK`,
  timecode derived from cue data.
- Timbre DNA: 8 antialiased rotary knobs (Warmth, Air, Grit, Width, Motion,
  Tension, Space, Bloom) read directly from `PR_M_*`.
- Keyboard: 14 white keys / 10 black keys (two octaves), C labels C4/C5/C6 as
  octave changes, accent-highlighted active note, octave −/+ controls and hint
  text.

### Fonts

- Cormorant Garamond (display + italic) and Manrope (UI sans) are rasterized
  offline into 8-bit alpha atlases by `tools/gen_fonts.py`: 5 fonts × 102 glyphs
  covering ASCII 32–126 plus em dash, middle dot, bullet, and four arrows. The
  full atlas is 136,704 bytes in `src/font.s`; no font files are loaded at
  runtime.
- OFL license texts ship in `assets/fonts/`.

### State and input

`UI_CTX` is 64 bytes with fields `UI_CUR_PRESET`, `UI_CATEGORY`,
`UI_LIST_SCROLL`, `UI_PLAYING`, `UI_NOTE`, `UI_OCTAVE`, `UI_TICK`,
`UI_AUDIO_LIVE`, `UI_STATUS`, `UI_NEED_REDRAW`.

- `ui_key`: Left/Right move cue (wrap 0..255 inside the feel, scroll follows),
  Up/Down move feel (wrap 16, select cue 0), Space/Return toggle playing, Z/X
  change octave (2..6), and `a w s e d f t g y h u j k` select C..C and start
  audition. Escape/Q quit is handled by `x11.s`.
- `ui_click`: hit-tests feel rows, cue rows, prev/next, Play pill, octave
  buttons, and piano keys. Changing a piano key sets the note and starts
  audition.
- `ui_click`/`ui_key` return 1 when state changed.

## X11 client (`src/x11.s`)

CELLULOID 86 is its own X11 client; no libX11 is linked.

1. Read `DISPLAY` (`:N`, `:N.S`, `unix:N`), connect to
   `/tmp/.X11-unix/X<N>` with `socket(AF_UNIX, SOCK_STREAM, 0)`.
2. Send the LSB-first X11 11.0 setup request and parse the setup reply: roots,
   screens, visual types, image byte order, max request length, resource-id
   base/mask. Pick the root 24-bit TrueColor visual.
3. Create a 1280×800 `InputOutput` window, a GC, set `WM_NAME` and
   `WM_CLASS` (`Celluloid86`), map the window, and flush.
4. Stream all 50 bands with `PutImage` (ZPixmap, depth 24, 32 bpp).
5. Event loop via `poll`:
   - `Expose` triggers a full redraw.
   - `KeyPress` maps evdev keycodes (standard Xorg: arrows, letters, Space,
     Return, Escape, Z/X, A–K, digits) to keysyms passed to `ui_key`.
   - `ButtonPress`/`ButtonRelease`/`MotionNotify` pass event coordinates to
     `ui_click`.
   - Destroy/close/connection loss exits cleanly; X protocol errors are decoded
     and reported to stderr.
6. `WM_NAME` is kept in sync as `CELLULOID 86 | cue=… | playing=… | note=… |
   octave=… | audio=…`. This is the hook used by `tests/x11_smoke.sh`.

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
| Preset text pools + pointer tables | 31,744 | `.rodata` |
| Preset table (4096 × 40) | 163,840 | `.rodata` |
| Font atlases (5 × 102 glyphs) | 136,704 | `.rodata` |
| DSP voices + FX rings | 215,112 | `.bss` |
| X11 frame/input buffers | 152,296 | `.bss` |
| Main band buffer + block/status buffers | 95,192 | `.bss` |
| UI static state | 3,024 | `.bss` |

Peak RSS measured on the build VM (VmHWM via `/proc`):
`--bench` 352–420 KB; live X11 UI 468 KB idle and ≈670 KB while auditioning
under Xvfb with a mock `aplay` backend. No `brk`/`mmap` allocator is used.

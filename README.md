<div align="center">

# CELLULOID 86

**The feel-first film score synthesizer.**
**4,096 cues in 16 feelings. Every line of runtime code is pure x86-64 assembly.**

![x86-64](https://img.shields.io/badge/x86--64-pure%20assembly-e7b567?style=flat-square&labelColor=11151b)
![binary](https://img.shields.io/badge/binary-373%20KB-e7b567?style=flat-square&labelColor=11151b)
![presets](https://img.shields.io/badge/presets-4%2C096-e7b567?style=flat-square&labelColor=11151b)
![feels](https://img.shields.io/badge/feels-16-e7b567?style=flat-square&labelColor=11151b)
![dependencies](https://img.shields.io/badge/runtime%20deps-none-e7b567?style=flat-square&labelColor=11151b)
![license](https://img.shields.io/badge/license-MIT-e7b567?style=flat-square&labelColor=11151b)

[![CELLULOID 86 — AWE / Amber Aperture](docs/screenshots/hero-awe.png)](docs/screenshots/hero-awe.png)

</div>

CELLULOID 86 is a complete software film-score synthesizer that fits in a single
373 KB Linux ELF binary. There is no libc, no framework, no dynamic linker, no
VST host, no Electron shell, and no C. The DSP engine, the 4,096-cue preset library,
the software UI renderer, the font raster data, the X11 protocol client, the WAV
writer, and the CLI are all written in GNU x86-64 assembly.

It is organized the way a film composer thinks: **by the feeling of the scene**,
not by oscillator type. Choose a feel, read the scene, pick the cue, hit
<kbd>Space</kbd>. Every cue is a complete sonic answer: a scene moment, a
specific texture, a tuned synth patch, and eight timbre-DNA macros.

---

## Hear it

The **16 Feels Reel** is 77 seconds — one cue from each feel, equal-power
crossfaded and loudness-trimmed for the reel. Every sound is rendered by the
assembly engine from the shipped presets.

| Demo | Length | What it is |
|---|---|---|
| [**celluloid86-16-feels-reel.wav**](docs/audio/celluloid86-16-feels-reel.wav) | 77.25 s | The full tour: AWE → TRIUMPH, one cue per feel |
| [01-amber-aperture.wav](docs/audio/01-amber-aperture.wav) | 8.00 s | AWE / 0000 Amber Aperture — raw single-note render |
| [02-ivory-harbor.wav](docs/audio/02-ivory-harbor.wav) | 8.50 s | GRIEF / 0741 Ivory Harbor — raw single-note render |
| [03-amber-postcard.wav](docs/audio/03-amber-postcard.wav) | 9.00 s | TRIUMPH / 4095 Amber Postcard — raw single-note render |

All files are 48 kHz stereo 16-bit PCM WAV. The reel peaks at −6.24 dBFS, averages
−21.02 dBFS RMS, and has zero clipped samples. The three feature cues are raw
`--render` output with no post-processing.

<details>
<summary><b>Reel timeline (16 feels)</b></summary>

| Start | Feel | Cue | ID |
|---:|---|---|---:|
| 00:00.00 | AWE | Amber Aperture | 0000 |
| 00:05.45 | DREAD | Dusk Season | 0373 |
| 00:09.90 | GRIEF | Ivory Harbor | 0741 |
| 00:14.85 | TENDERNESS | Feral Halo | 0768 |
| 00:19.30 | NOSTALGIA | Silent Cathedral | 1066 |
| 00:23.75 | HOPE | Restless Nocturne | 1315 |
| 00:28.70 | HEROISM | Wandering Harbor | 1578 |
| 00:33.15 | SUSPENSE | Pale Meridian | 2027 |
| 00:37.60 | ROMANCE | Pale Daybreak | 2133 |
| 00:42.05 | MYSTERY | Dusk Halo | 2389 |
| 00:46.50 | SOLITUDE | Gentle Reliquary | 2560 |
| 00:51.45 | FURY | Cinder Signal | 2937 |
| 00:55.90 | REVERIE | Soft Prelude | 3301 |
| 01:00.85 | MIRTH | Pale Aurora | 3328 |
| 01:05.30 | REVERENCE | Scarlet Constellation | 3669 |
| 01:10.25 | TRIUMPH | Amber Postcard | 4095 |

</details>

---

## Screenshots

Every frame below is rendered by the assembly UI (`celluloid86 --shot`) and
converted from its top-down 32-bit BMP to PNG. No HTML mockups, no design tool,
no compositing.

| GRIEF — 0741 Ivory Harbor, auditioning | FURY — 2937 Cinder Signal, live audio + low octave |
|---|---|
| ![GRIEF](docs/screenshots/grief-ivory-harbor.png) | ![FURY](docs/screenshots/fury-cinder-signal.png) |
| **TRIUMPH — 3882 Soft Symphony, live audio + upper octave** | **AWE — 0000 Amber Aperture, landing view** |
| ![TRIUMPH](docs/screenshots/triumph-soft-symphony.png) | ![AWE](docs/screenshots/hero-awe.png) |

Each feel recolors the active state, rotary DNA knobs, waveform, and piano
highlight. The 1280×800 interface is drawn in 50 horizontal bands of 16 rows,
so the program never allocates a full-screen framebuffer.

---

## What is inside

### A feel-first library of 4,096 cues

- **16 feels × 256 cues = 4,096 presets**, each with a unique name and a unique,
  specific scene description.
- Descriptions are built from **256 hand-written scene moments × 256 hand-written
  sonic textures**, composed at runtime in assembly. Examples:
  - *A daughter dialling a number she cannot delete — low brass swell bending into a sigh.*
  - *A firefighter climbing the stairwell as the roof gives way — towering supersaw stacking fifths at full width.*
  - *A riot shield line advancing through tear gas — full organ roaring with every stop pulled out.*
  - *A student opening the envelope with a scholarship inside — clear FM bells ringing out over rooftops.*
- Names are built from **64 adjectives × 64 nouns** (4,096 combinations), mapped
  bijectively across the library.
- Cue parameters are designed musically, not randomized: each texture archetype
  (felt piano, string ensemble, glass bells, FM bells, sub pulse, brass swell,
  choir pad, plucked harp, breathy flute, cathedral organ, supersaw, noise
  texture, arp pulse, warm bass, drone, hybrid hit) is bent by feel-level mood
  shifts and scene-level variation.

### A real synthesizer, not a sample player

- **16-voice polyphonic engine** with voice stealing; SSE2 only, no AVX needed.
- Per voice: two PolyBLEP oscillators, sub oscillator, noise, **8 wave shapes**
  (sine, triangle, saw, square, 25% pulse, supersaw stack, hollow, saw+square),
  **8 engine flavors** (Analog Poly, String Ensemble, FM Glass/Bell, Choir/Pad,
  Pluck/Keys, Sub Bass, Organ/Drone, Hybrid Texture). String and choir engines
  add a detuned companion voice; the FM engine selects inharmonic modulator
  ratios for bell-like partials.
- Stereo TPT state-variable filter: **LP24, LP12, band-pass, high-pass, notch**;
  resonance up to self-oscillation-adjacent peaks; per-voice drive.
- Per-voice ADSR plus a resonant **filter envelope**, **velocity-to-brightness**
  response, attack transient, pitch-drop envelope, and slow analog pitch drift.
  A tempo-free **LFO** (sine, triangle, saw, square, sample & hold) drives
  vibrato, filter movement, and tremolo.
- Global stereo **chorus** (two modulated taps per channel), **ping-pong delay**,
  8-comb/4-allpass **reverb** with pre-delay, input diffusion and a damped
  return, **shimmer/air** shelf, DC blocker, and soft limiter.
- Output: 48 kHz stereo 16-bit PCM. Deterministic offline WAV renderer and live
  output through `aplay` when it is installed.

### An instrument you can look at

- 1280×800 obsidian-and-brass interface with editorial typography
  (Cormorant Garamond + Manrope, OFL), category accent colors, animated
  **Signal Reel** visualizer, eight real **Timbre DNA** knobs, a scrollable cue
  shelf, and a clickable two-octave keyboard.
- Band-based software renderer: 50 bands × 16 rows × 1280 px, 32-bit pixels,
  no full-screen buffer.
- Full mouse support for feels, cues, prev/next, Play, octave, and piano keys.
- Keyboard-first workflow: arrows browse, Space auditions, A–K play notes, Z/X
  transpose, Esc quits.

### Tiny by construction

| Measurement | Result |
|---|---|
| Stripped static ELF on disk | **381,696 bytes** (≈ 373 KiB) |
| `.text` (all code) | **35,792 bytes** |
| `.rodata` (preset table, phrases, font atlases, constants) | **339,180 bytes** |
| `.data` | **344 bytes** |
| `.bss` (zero-filled working memory, pages touched on demand) | **465,640 bytes** |
| Peak RSS during `--bench` (1–5 s cue, VmHWM) | **352–420 KB** |
| RSS of live X11 UI, idle / auditioning (Xvfb + mock audio backend) | **468 KB / ≈ 670 KB** |
| Render speed, single voice | **≈ 143–180× realtime** |
| Render speed, 16-voice chord | **≈ 20–28× realtime** |
| Runtime dependencies | **none** (no libc, libX11, libasound, dynamic loader, or framework) |

That is roughly **0.6–0.7 % of one CPU core** for one voice in real time and
**4–5 %** for a full 16-voice chord. Numbers were measured in the Linux x86-64
test VM; timings vary by machine. The UI's own redraw cost is not included in
the audio benchmark.

### Verification at a glance

- `tests/run_checks.sh`: **40 checks, all passing** — CLI, 4,096-cue listing
  validation, benchmark, 17 audio renders across every feel analyzed with
  `tools/verify_wav.py`, 3 UI screenshots, and a live 13-step X11 smoke test
  (window, geometry, keys, mouse, audio pipe, clean exit).
- Full-library DSP sweep (1.5 s per preset, C4, velocity 110): **4,096/4,096
  presets render with 0 silent patches and 0 clipped samples**; average RMS
  −20.0 dBFS, and no preset falls below −48 dBFS (quietest −44.4 dBFS).
- 80-cue audio-analysis sweep across all feels × five textures: **80/80 pass**.
- All 4,096 names and 4,096 descriptions are unique; every feel contains
  exactly 256 cues.

See [docs/TESTING.md](docs/TESTING.md) for exact commands, measurements, and
what could not be tested in the sandbox.

---

## Quick start

### Requirements

- Linux **x86-64** with an SSE2-capable CPU (every x86-64 CPU qualifies).
- GNU `as` and GNU `ld` (binutils) and `make` to build.
- Any local X11 display for the UI (`DISPLAY=:0`, Xvfb, Xephyr, …), 24-bit
  TrueColor. No Xlib is linked; CELLULOID 86 speaks the X11 wire protocol itself.
- Optional: `aplay` (alsa-utils) for live speaker output. Without it the UI
  still runs and audio can be rendered to WAV.
- Optional for QA and asset regeneration: Python 3 (Pillow only for
  `tools/make_screenshots.py`). **None of this is needed to build or run.**

### Build and launch

```bash
git clone https://github.com/shahroodazerov-stack/Assembly-Dsp.git
cd Assembly-Dsp
make
./build/celluloid86
```

`make` assembles nine `.s` files with `as --64` and links one static stripped
ELF with `ld`. No network, package manager, compiler driver, or Python is used.

```bash
make check        # full QA harness (CLI, audio, presets, UI, X11 smoke)
make render       # render an 8 s preview cue to build/preview.wav
make docs-assets  # regenerate docs screenshots + demo audio (optional)
```

### Live UI controls

| Input | Action |
|---|---|
| <kbd>←</kbd> / <kbd>→</kbd> | Previous / next cue inside the current feel |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous / next feel (wraps 16 feels) |
| <kbd>Space</kbd> / <kbd>Return</kbd> | Toggle audition of the selected cue |
| <kbd>Z</kbd> / <kbd>X</kbd> | Keyboard octave down / up (2–6) |
| <kbd>A</kbd> <kbd>W</kbd> <kbd>S</kbd> <kbd>E</kbd> <kbd>D</kbd> <kbd>F</kbd> <kbd>T</kbd> <kbd>G</kbd> <kbd>Y</kbd> <kbd>H</kbd> <kbd>U</kbd> <kbd>J</kbd> <kbd>K</kbd> | Play C · C♯ · D · D♯ · E · F · F♯ · G · G♯ · A · A♯ · B · C from the current octave |
| Mouse | Click feels, cue cards, prev/next, Play, octave −/+, or any piano key |
| <kbd>Esc</kbd> / <kbd>Q</kbd> | Quit (audio backend is stopped and reaped) |

The status pill in the top bar reads **LIVE AUDIO** when `aplay` is connected
and **WAV EXPORT READY** when it is not. See
[docs/MANUAL.md](docs/MANUAL.md) for display and audio troubleshooting.

### CLI in ten seconds

```bash
./build/celluloid86 --help
./build/celluloid86 --list --category 2 --limit 8
./build/celluloid86 --show 741
./build/celluloid86 --render my_cue.wav --preset 741 --note 55 --duration 8
./build/celluloid86 --render pad.wav --category 12 --track 229 --note 60 --duration 10
./build/celluloid86 --shot cover.bmp --preset 2937 --playing --audio-live --note 57 --octave 3
./build/celluloid86 --bench --preset 173 --seconds 5
```

`--list` prints all 4,096 cues; `--show N` prints one cue's full description and
every synth parameter; `--render` writes a 48 kHz stereo 16-bit WAV; `--shot`
writes a 1280×800 32-bit BMP directly from the assembly UI renderer.

---

## The 16 feels

| # | Feel | Emotional territory | Showcase cue |
|---:|---|---|---|
| 01 | **AWE** | scale, wonder, the sublime | 0000 Amber Aperture |
| 02 | **DREAD** | fear, foreboding, unease | 0373 Dusk Season |
| 03 | **GRIEF** | loss, absence, letting go | 0741 Ivory Harbor |
| 04 | **TENDERNESS** | intimacy, care, quiet love | 0768 Feral Halo |
| 05 | **NOSTALGIA** | memory, youth, what remains | 1066 Silent Cathedral |
| 06 | **HOPE** | resolve, first light, repair | 1315 Restless Nocturne |
| 07 | **HEROISM** | courage, sacrifice, ascent | 1578 Wandering Harbor |
| 08 | **SUSPENSE** | tension, pursuit, the edge | 2027 Pale Meridian |
| 09 | **ROMANCE** | longing, devotion, desire | 2133 Pale Daybreak |
| 10 | **MYSTERY** | secrets, shadows, the unsaid | 2389 Dusk Halo |
| 11 | **SOLITUDE** | isolation, stillness, inward | 2560 Gentle Reliquary |
| 12 | **FURY** | rage, rupture, collision | 2937 Cinder Signal |
| 13 | **REVERIE** | dream, drift, weightless | 3301 Soft Prelude |
| 14 | **MIRTH** | play, mischief, delight | 3328 Pale Aurora |
| 15 | **REVERENCE** | sacred, solemn, eternal | 3669 Scarlet Constellation |
| 16 | **TRIUMPH** | catharsis, victory, homecoming | 4095 Amber Postcard |

More on the taxonomy, record format, and regeneration in
[docs/PRESETS.md](docs/PRESETS.md).

---

## Architecture at a glance

```
src/main.s         CLI, WAV + BMP writers, benchmark         → _start
src/io.s           raw-syscall I/O, parsing, env, time
src/dsp.s          16-voice SSE2 synth + chorus/delay/reverb/limiter
src/presets.s      4,096 × 40-byte packed preset table
src/preset_text.s  feels, scene/texture/name pools, text builders
src/audio.s        live PCM pipe backend (aplay) with CLOEXEC handshake
src/ui.s           band-based 1280×800 software renderer + input
src/font.s         generated 8-bit alpha glyph atlases (5 fonts, 102 glyphs)
src/x11.s          X11 wire-protocol client, event loop, audio state machine
include/celluloid.inc  the single shared ABI contract
```

- **No libc, no dynamic loader.** `_start` reads argc/argv/envp and talks to the
  Linux kernel with raw `syscall` instructions. The result has no dynamic
  section (`readelf -d` reports none) and is stripped at link time.
- **No libX11.** `src/x11.s` connects to `/tmp/.X11-unix/X<N>`, completes the
  X11 11.0 handshake, creates a 1280×800 TrueColor window, streams the 50 UI
  bands with `PutImage`, and decodes key, button, motion, and expose events.
- **No libasound.** `src/audio.s` pipes raw S16 stereo blocks to an
  `aplay` child process; a CLOEXEC pipe reports exec failure before playback is
  assumed. If no player exists, the UI falls back to silent mode and WAV export.
- **No full-screen framebuffer.** `ui_render_band(ctx, y, buf)` draws 16 rows
  at a time into an 80 KB buffer. The same renderer feeds X11 and `--shot`.
- **No heap.** Every buffer is a static `.bss` symbol; pages are faulted in only
  when used. That is why a 373 KB binary can run an X11 instrument inside a
  sub-megabyte working set.

Deep dive: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### How "pure assembly" is kept honest

- Runtime code and generated data live in `src/*.s` and `include/celluloid.inc`
  (≈ 26,000 lines, including generated preset/font data). Everything assembled
  into the binary is GNU x86-64 assembly.
- `tools/gen_presets.py`, `tools/gen_fonts.py`, `tools/verify_*.py`, and
  `tools/make_*.py` are offline asset compilers and verification helpers. They
  are never executed by CELLULOID 86 and are not part of the build (`make`
  invokes only `as` and `ld`). Regenerating presets or fonts rewrites checked-in
  `.s` files.
- The only external program the instrument itself can invoke is the optional
  `aplay` live-output player. Offline WAV rendering does not even need that.

---

## Documentation

| Document | What it covers |
|---|---|
| [docs/MANUAL.md](docs/MANUAL.md) | Build, controls, CLI reference, output formats, live-audio and display troubleshooting |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module map, ABI, DSP signal chain, preset layout, band renderer, X11 protocol subset, memory budget |
| [docs/PRESETS.md](docs/PRESETS.md) | The 16 feels, 256 scenes × 256 textures, 40-byte record format, archetypes, regeneration |
| [docs/TESTING.md](docs/TESTING.md) | QA harness, WAV analyzer, preset validator, Xvfb smoke test, measurements, known limits |
| [LICENSE](LICENSE) | MIT for code and rendered audio; OFL notices for the source typefaces |

---

## Scope and known limits (v1.0)

- CELLULOID 86 is a **Linux x86-64** instrument. It is not a macOS/Windows
  binary, a VST/AU plug-in, or a sample library. It is a parametric synthesizer.
- The live UI auditions **one note/cue at a time**; the DSP underneath is
  16-voice polyphonic and the offline engine exposes note-on/note-off for
  chords, but there is no sequencer or MIDI input yet.
- The X11 client supports **local unix-socket displays** (`:N`, `unix:N`) with
  no Xauthority cookie exchange. On a desktop that protects the local display
  with cookies, run under Xvfb/Xephyr or grant local-user access (`xhost`).
  TCP displays and remote X11 are out of scope.
- Live speaker output relies on **`aplay`** (or any program set in
  `CELLULOID_APLAY`). The sandbox used to build this release has no ALSA device,
  so live output was verified through a mock `aplay` pipe. See
  [docs/TESTING.md](docs/TESTING.md) for exactly what was and was not tested.
- Presets are parametric patches. They cover a wide dynamic range; sparse or
  high-register cues are quieter than full-organ or supersaw cues.

---

<div align="center">
<sub>CELLULOID 86 — 4,096 ways to score a scene, in 373 KB of assembly.</sub>
</div>

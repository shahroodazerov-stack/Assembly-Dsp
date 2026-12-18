<div align="center">

# CELLULOID 86

**The feel-first film score synthesizer.**
**4,096 cues in 16 feelings. Every line of runtime code is pure x86-64 assembly.**

![x86-64](https://img.shields.io/badge/x86--64-pure%20assembly-e7b567?style=flat-square&labelColor=11151b)
![binary](https://img.shields.io/badge/binary-434%20KB-e7b567?style=flat-square&labelColor=11151b)
![presets](https://img.shields.io/badge/presets-4%2C096-e7b567?style=flat-square&labelColor=11151b)
![feels](https://img.shields.io/badge/feels-16-e7b567?style=flat-square&labelColor=11151b)
![dependencies](https://img.shields.io/badge/runtime%20deps-none-e7b567?style=flat-square&labelColor=11151b)
![license](https://img.shields.io/badge/license-MIT-e7b567?style=flat-square&labelColor=11151b)

[![CELLULOID 86 — AWE / Amber Aperture](docs/screenshots/awe-amber-aperture.png)](docs/screenshots/awe-amber-aperture.png)

</div>

CELLULOID 86 is a complete software film-score synthesizer that fits in a single
434 KiB Linux ELF binary (`444,064` bytes). There is no libc, no framework, no dynamic linker, no
VST host, no Electron shell, and no C. The DSP engine, the 4,096-cue preset library,
the software UI renderer, the font raster data, the X11 protocol client, the WAV
writer, and the CLI are all written in GNU x86-64 assembly.

It is organized the way a film composer thinks: **by the feeling of the scene**,
not by oscillator type. Choose a feel, read the scene, pick the cue, hit
<kbd>Space</kbd>. Every cue is a complete sonic answer: a scene moment, a
specific texture, a tuned synth patch, and eight live timbre-DNA macros.

---

## Hear it

The **16 Feels Reel** is 87 seconds — one cue from each feel, voiced as a chord
with a short strum (`--notes` + `--strum-ms`), equal-power crossfaded, and
safety-trimmed to −1 dBFS. Every sound is rendered by the assembly engine from
the shipped presets.

| Demo | Length | What it is |
|---|---|---|
| [**celluloid86-16-feels-reel.wav**](docs/audio/celluloid86-16-feels-reel.wav) | 86.75 s | The full tour: AWE → TRIUMPH, one chord-voiced cue per feel |
| [01-amber-aperture.wav](docs/audio/01-amber-aperture.wav) | 8.00 s | AWE / 0000 Amber Aperture — raw single-note render |
| [02-winter-requiem.wav](docs/audio/02-winter-requiem.wav) | 8.50 s | GRIEF / 0741 Winter Requiem — raw single-note render |
| [03-gilded-symphony.wav](docs/audio/03-gilded-symphony.wav) | 9.00 s | TRIUMPH / 4095 Gilded Symphony — raw single-note render |

All files are 48 kHz stereo 16-bit PCM WAV. The reel peaks at −6.27 dBFS, averages
−20.84 dBFS RMS, has stereo correlation +0.634, and has zero clipped samples
(final 50 ms digital silence). The three feature cues are raw single-note
`--render` output with no post-processing.

<details>
<summary><b>Reel timeline (16 feels)</b></summary>

| Start | Feel | Cue | ID |
|---:|---|---|---:|
| 00:00.00 | AWE | Amber Aperture | 0000 |
| 00:05.95 | DREAD | Drowned Signal | 0373 |
| 00:10.90 | GRIEF | Winter Requiem | 0741 |
| 00:16.35 | TENDERNESS | Pearl Keeper | 0768 |
| 00:21.30 | NOSTALGIA | Fading Compass | 1066 |
| 00:26.25 | HOPE | First Tide | 1315 |
| 00:32.20 | HEROISM | Iron Choir | 1578 |
| 00:37.65 | SUSPENSE | Restless Hourglass | 2027 |
| 00:42.10 | ROMANCE | Quiet Sapphire | 2133 |
| 00:47.05 | MYSTERY | Black Vessel | 2389 |
| 00:52.00 | SOLITUDE | Silent Passage | 2560 |
| 00:57.45 | FURY | Broken Pulse | 2937 |
| 01:02.90 | REVERIE | Azure Lullaby | 3301 |
| 01:08.35 | MIRTH | Winter Serenade | 3328 |
| 01:12.80 | REVERENCE | Crystal Vigil | 3669 |
| 01:18.75 | TRIUMPH | Gilded Symphony | 4095 |

</details>

---

## Screenshots

Every frame below is rendered by the assembly UI (`celluloid86 --shot`) and
converted from its top-down 32-bit BMP to PNG. No HTML mockups, no design tool,
no compositing.

| GRIEF — 0741 Winter Requiem, live scope + OPEN + modified DNA | FURY — 2937 Broken Pulse, live audio + TRI + low octave |
|---|---|
| ![GRIEF](docs/screenshots/grief-winter-requiem.png) | ![FURY](docs/screenshots/fury-broken-pulse.png) |
| **TRIUMPH — 3882 Muted Aurora, live audio + OPEN + upper octave** | **AWE — 0000 Amber Aperture, landing view** |
| ![TRIUMPH](docs/screenshots/triumph-muted-aurora.png) | ![AWE](docs/screenshots/awe-amber-aperture.png) |

Each feel unifies its accent color across the entire instrument — Play button,
LED rotary knob arcs, dual-trace stereo oscilloscope, calibrated L/R meters,
voicing pill, active cue card, and Steinway key highlight. The 1280×800
interface is drawn in 50 horizontal bands of 16 rows, so the program never
allocates a full-screen framebuffer.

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
  shifts and a coherent scene axis (brightness, space, motion, weight), with
  only a ±1 micro-variation around the edges.

### A real synthesizer, not a sample player

- **16-voice polyphonic engine** with quietest-voice stealing; SSE2 only, no AVX needed.
- Per voice: two PolyBLEP oscillators with **symmetric detune** centred on the
  note, sub oscillator, noise, and **8 wave shapes** (sine, triangle, saw,
  square, 25 % pulse, **stereo 7-saw supersaw**, hollow, saw + square).
  **8 engine flavours** (Analog Poly, String Ensemble, FM Glass/Bell, Choir/Pad,
  Pluck/Keys, Sub Bass, Organ/Drone, Hybrid Texture) add their own synthesis:
  String, Choir and Pluck/Keys add a **stereo detuned companion pair**; Choir
  adds two moving **vowel formants**; Pluck/Keys and FM bells get a **two-stage
  pluck/bell decay**, and Pluck/Keys a hammer transient; the FM engine uses a
  coherent zero-phase strike, a velocity-shaped **modulation-index envelope**
  and inharmonic ratios; Organ adds **drawbar partials** (2nd–4th harmonics);
  Sub Bass adds 2nd/3rd harmonics; Hybrid adds an inharmonic metallic partial.
- Stereo TPT state-variable filter: **LP24, LP12, band-pass, high-pass, notch**;
  resonance up to self-oscillation-adjacent peaks; per-voice drive.
- Per-voice ADSR plus a resonant **filter envelope**, **velocity-to-brightness**
  response, hammer/attack transient, pitch-drop envelope, and slow analog pitch
  drift. Filter cutoff modulation is computed at control rate and interpolated
  every sample. A tempo-free **LFO** (sine, triangle, saw, square, sample &
  hold) drives vibrato, filter movement, and tremolo. Per-engine loudness
  trims keep the 16 textures at a matched level.
- Global stereo effects: a **3-tap ensemble chorus**; a modulated, damped
  **cross-feedback ping-pong delay**; an FDN **reverb** with 17.5/20.1 ms stereo
  pre-delay, 4 input-diffusion allpasses and 8 modulated Walsh-Hadamard delay
  lines whose damping follows patch cutoff and whose decay follows release;
  **air shelf** and real **octave-up granular shimmer**; low-end mono fold; DC
  blocker; envelope limiter, soft-knee clip, and deterministic **TPDF dither**.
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
| Stripped static ELF on disk | **444,064 bytes** (≈ 434 KiB) |
| `.text` (all code) | **51,429 bytes** |
| `.rodata` (preset table, phrases, 7-font atlases, constants) | **385,968 bytes** |
| `.data` | **328 bytes** |
| `.bss` (zero-filled working memory, pages touched on demand) | **668,728 bytes** |
| Peak RSS during `--bench` (3 s cue, VmHWM) | **548–616 KB** |
| Render speed, single voice | **≈ 30–34× realtime** (varies with VM load) |
| Render speed, 16-voice chord (incl. WAV I/O) | **≈ 7.5–8.9× realtime** (varies with VM load) |
| Runtime dependencies | **none** (no libc, libX11, libasound, dynamic loader, or framework) |

That is roughly **3 % of one CPU core** for one voice in real time and
**11–13 %** for a full 16-voice chord. Numbers were measured in the Linux x86-64
test VM; timings vary by machine. The UI's own redraw cost is not included in
the audio benchmark.

### Verification at a glance

- `make check` (`tests/run_checks.sh`): **45/45 checks pass** including the
  13-step live **Xvfb + xdotool** X11 smoke test (window, geometry, keys,
  mouse click on piano key, mock `aplay` PCM pipe, clean Escape exit), CLI,
  `verify_presets.py`, `--bench`, 17 cues across all 16 feels,
  `tools/quality_lab.py` (selftest 14/14, determinism, C4 +7.7 c / A4 +2.0 c
  pitch guards, 17-cue batch), and 3 BMP screenshots.
- Additional interactive X11 check under Xvfb verified knob drag, `OPEN`
  voicing click, `]` texture filter, `R` macro reset, and `EXPORT WAV`
  writing a valid 6.00 s 48 kHz stereo `celluloid86-0000.wav`.
- Full-library DSP sweep (1.5 s per preset, C4, velocity 110): **4,096/4,096
  presets render with 0 silent patches and 0 samples at ±32767**; RMS spans
  −28.76 to −10.86 dBFS (median −18.24 dBFS, p5 −22.68, p95 −13.82); peak
  stays at or below −0.54 dBFS (preset 1059). Feel medians span −19.69 to
  −17.16 dBFS; texture medians span −22.37 to −14.85 dBFS.
- 31-cue quality sweep (`tools/quality_lab.py --sweep`, 3 s each, all 16
  feels): **31/31 pass**; stereo correlation min −0.07 / median +0.62 / max
  +0.98, width 0.02–1.07 (median 0.38), gate-delta ratio max 2.30 (preset
  3308 rhythmic Arp Pulse; hard limit 2.5).
- 16-note chords on presets 0, 2937, 4095, and 1578 render clean: peaks −0.46
  to −0.34 dBFS, RMS −12.59 to −11.16 dBFS, 0 samples at ±32767.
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
- Optional for QA and asset regeneration: Python 3 (standard library only;
  no Pillow or other packages). **None of this is needed to build or run.**

### Build and launch

```bash
git clone https://github.com/shahroodazerov-stack/Assembly-Dsp.git
cd Assembly-Dsp
make
./build/celluloid86
```

`make` assembles ten `.s` files with `as --64` and links one static stripped
ELF with `ld`. No network, package manager, compiler driver, or Python is used.

```bash
make check        # full QA harness (CLI, audio, presets, UI, X11 smoke)
make render       # render an 8 s preview cue to build/preview.wav
make docs-assets  # regenerate docs screenshots + demo audio (optional)
```

### Live UI controls

| Input | Action |
|---|---|
| <kbd>←</kbd> / <kbd>→</kbd> | Previous / next cue inside the current feel (respects active texture filter) |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous / next feel (wraps 16 feels) |
| <kbd>[</kbd> / <kbd>]</kbd> | Cycle cue-library texture filter (`ALL TEXTURES` or any of the 16 archetypes) |
| <kbd>Space</kbd> / <kbd>Return</kbd> | Toggle audition of the selected cue |
| <kbd>Z</kbd> / <kbd>X</kbd> | Keyboard octave down / up (2–6) |
| <kbd>V</kbd> | Cycle feel-matched chord voicing (`1`, `5TH`, `TRI`, `OPEN`) |
| <kbd>R</kbd> | Reset all live Timbre DNA macro tweaks |
| <kbd>P</kbd> | Export the active cue to `./celluloid86-XXXX.wav` |
| <kbd>A</kbd> <kbd>W</kbd> <kbd>S</kbd> <kbd>E</kbd> <kbd>D</kbd> <kbd>F</kbd> <kbd>T</kbd> <kbd>G</kbd> <kbd>Y</kbd> <kbd>H</kbd> <kbd>U</kbd> <kbd>J</kbd> <kbd>K</kbd> | Play C · C♯ · D · D♯ · E · F · F♯ · G · G♯ · A · A♯ · B · C from the current octave |
| Drag knob / double-click knob | Adjust live Timbre DNA macro offset (−100..+100) / reset single knob |
| Mouse | Click feels, texture filter arrows, cue cards, `RANDOM`, `EXPORT WAV`, `RESET`, prev/next, Play, octave −/+, voicing pills, or any piano key |
| <kbd>Esc</kbd> / <kbd>Q</kbd> | Quit (audio backend is stopped and reaped) |

The status pill in the top bar reads **LIVE AUDIO** when `aplay` is connected
and **OFFLINE · WAV READY** when it is not. See
[docs/MANUAL.md](docs/MANUAL.md) for display and audio troubleshooting.

### CLI in ten seconds

```bash
./build/celluloid86 --help
./build/celluloid86 --list --category 2 --limit 8
./build/celluloid86 --show 741
./build/celluloid86 --render my_cue.wav --preset 741 --note 55 --duration 8
./build/celluloid86 --render pad.wav --preset 741 --note 60 --voicing 3 --macros 15,20,30,10,0,25,-10,0
./build/celluloid86 --render chord.wav --preset 4095 --notes 48,55,60,64 --duration 8
./build/celluloid86 --render strum.wav --preset 0 --notes 60,64,67 --strum-ms 90
./build/celluloid86 --shot cover.bmp --preset 2937 --playing --audio-live --voicing 2 --note 57 --octave 3
./build/celluloid86 --bench --preset 173 --seconds 5
```

`--list` prints all 4,096 cues; `--show N` prints one cue's full description and
every synth parameter; `--render` writes a 48 kHz stereo 16-bit WAV with
optional `--voicing`, `--macros`, `--notes` (1–16 notes), and `--strum-ms`;
`--shot` writes a 1280×800 32-bit BMP directly from the assembly UI renderer.

---

## The 16 feels

| # | Feel | Emotional territory | Showcase cue |
|---:|---|---|---|
| 01 | **AWE** | scale, wonder, the sublime | 0000 Amber Aperture |
| 02 | **DREAD** | fear, foreboding, unease | 0373 Drowned Signal |
| 03 | **GRIEF** | loss, absence, letting go | 0741 Winter Requiem |
| 04 | **TENDERNESS** | intimacy, care, quiet love | 0768 Pearl Keeper |
| 05 | **NOSTALGIA** | memory, youth, what remains | 1066 Fading Compass |
| 06 | **HOPE** | resolve, first light, repair | 1315 First Tide |
| 07 | **HEROISM** | courage, sacrifice, ascent | 1578 Iron Choir |
| 08 | **SUSPENSE** | tension, pursuit, the edge | 2027 Restless Hourglass |
| 09 | **ROMANCE** | longing, devotion, desire | 2133 Quiet Sapphire |
| 10 | **MYSTERY** | secrets, shadows, the unsaid | 2389 Black Vessel |
| 11 | **SOLITUDE** | isolation, stillness, inward | 2560 Silent Passage |
| 12 | **FURY** | rage, rupture, collision | 2937 Broken Pulse |
| 13 | **REVERIE** | dream, drift, weightless | 3301 Azure Lullaby |
| 14 | **MIRTH** | play, mischief, delight | 3328 Winter Serenade |
| 15 | **REVERENCE** | sacred, solemn, eternal | 3669 Crystal Vigil |
| 16 | **TRIUMPH** | catharsis, victory, homecoming | 4095 Gilded Symphony |

More on the taxonomy, record format, and regeneration in
[docs/PRESETS.md](docs/PRESETS.md).

---

## Architecture at a glance

```
src/main.s         CLI, WAV + BMP writers, voicings, export  → _start
src/io.s           raw-syscall I/O, parsing, env, time
src/dsp.s          16-voice SSE2 synthesis engine + live macro overrides
src/fx.s           stereo FX bus: chorus, dynamic delay, FDN reverb, stereo shimmer, telemetry
src/presets.s      4,096 × 40-byte packed preset table
src/preset_text.s  feels, scene/texture/name pools, text builders
src/audio.s        live PCM pipe backend (aplay) with CLOEXEC handshake
src/ui.s           Luxury Scoring-Stage Console 1280×800 band renderer + input
src/font.s         generated 8-bit alpha glyph atlases (7 fonts, 102 glyphs)
src/x11.s          X11 wire-protocol client, event loop, drag/export/audio state machine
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
  when used. That is why a 434 KiB binary can run an X11 instrument inside a
  sub-megabyte working set.

Deep dive: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### How "pure assembly" is kept honest

- Runtime code and generated data live in `src/*.s` and `include/celluloid.inc`
  (34,236 lines, including generated preset/font data). Everything assembled
  into the binary is GNU x86-64 assembly.
- `tools/gen_presets.py`, `tools/gen_fonts.py`, `tools/verify_*.py`,
  `tools/quality_lab.py`, `tools/wav_common.py`, and `tools/make_*.py` are
  offline asset compilers and verification helpers. They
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

## Scope and known limits (v2.0)

- CELLULOID 86 is a **Linux x86-64** instrument. It is not a macOS/Windows
  binary, a VST/AU plug-in, or a sample library. It is a parametric synthesizer.
- The live UI supports **feel-matched chord voicings** (`1`, `5TH`, `TRI`, `OPEN`)
  and `--render --notes LIST [--strum-ms MS]` renders up to 16-note strummed
  chords offline; there is no built-in sequencer or MIDI hardware input yet.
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
<sub>CELLULOID 86 — 4,096 ways to score a scene, in 434 KiB of assembly.</sub>
</div>

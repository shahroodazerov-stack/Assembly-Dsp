<div align="center">

# CELLULOID 86

**The feel-first film score synthesizer.**
**4,096 cues in 16 feelings. Every line of runtime code is pure x86-64 assembly.**

![x86-64](https://img.shields.io/badge/x86--64-pure%20assembly-e7b567?style=flat-square&labelColor=11151b)
![binary](https://img.shields.io/badge/binary-21.6%20KiB-e7b567?style=flat-square&labelColor=11151b)
![presets](https://img.shields.io/badge/presets-4%2C096-e7b567?style=flat-square&labelColor=11151b)
![feels](https://img.shields.io/badge/feels-16-e7b567?style=flat-square&labelColor=11151b)
![dependencies](https://img.shields.io/badge/runtime%20deps-none-e7b567?style=flat-square&labelColor=11151b)
![license](https://img.shields.io/badge/license-MIT-e7b567?style=flat-square&labelColor=11151b)

[![CELLULOID 86 — AWE / Amber Aperture](docs/screenshots/awe-amber-aperture.png)](docs/screenshots/awe-amber-aperture.png)

</div>

CELLULOID 86 v3 is a complete software film-score synthesizer that fits in a single
**21.6 KiB** static Linux ELF binary (**`22,120` bytes** — **20.08× smaller** than v2.0's
`444,064` bytes). There is no libc, no framework, no dynamic linker, no VST host, no
Electron shell, and no C in the runtime. The AVX2+FMA DSP engine, the procedural
4,096-cue preset library, the verbatim 672-string scene/texture corpus, the software UI
renderer, the vector stroke typography, the X11 protocol client, the WAV/BMP writers,
the CLI, and the W^X-clean two-stage lazy self-unpacker are all written in GNU x86-64
assembly.

It is organized the way a film composer thinks: **by the feeling of the scene**,
not by oscillator type. Choose a feel, read the scene, pick the cue, hit
<kbd>Space</kbd>. Every cue is a complete sonic answer: a scene moment, a
specific texture, a tuned synth patch, and eight live timbre-DNA macros.

---

## Hear it

The **16 Feels Reel** is 87 seconds — one cue from each feel, voiced as a chord
with a short strum (`--notes` + `--strum-ms`), equal-power crossfaded, and
safety-trimmed to −1 dBFS. Every sound is rendered by the v3 assembly engine from
the shipped presets.

| Demo | Length | What it is |
|---|---|---|
| [**celluloid86-16-feels-reel.wav**](docs/audio/celluloid86-16-feels-reel.wav) | 86.75 s | The full tour: AWE → TRIUMPH, one chord-voiced cue per feel |
| [01-amber-aperture.wav](docs/audio/01-amber-aperture.wav) | 8.00 s | AWE / 0000 Amber Aperture — raw single-note render |
| [02-winter-requiem.wav](docs/audio/02-winter-requiem.wav) | 8.50 s | GRIEF / 0741 Winter Requiem — raw single-note render |
| [03-gilded-symphony.wav](docs/audio/03-gilded-symphony.wav) | 9.00 s | TRIUMPH / 4095 Burnished Nocturne — raw single-note render |

All files are 48 kHz stereo 16-bit PCM WAV. The reel peaks at −6.00 dBFS, averages
−20.90 dBFS RMS, has stereo correlation +0.766, harmonicity 0.9984, and zero clipped
samples (final 50 ms at −101.6 dBFS digital silence). The three feature cues are raw
single-note `--render` output with no post-processing.

<details>
<summary><b>Reel timeline (16 feels)</b></summary>

| Start | Feel | Cue | ID |
|---:|---|---|---:|
| 00:00.00 | AWE | Amber Aperture | 0000 |
| 00:05.95 | DREAD | Hidden Horizon | 0373 |
| 00:10.90 | GRIEF | Winter Requiem | 0741 |
| 00:16.35 | TENDERNESS | Gentle Bloom | 0768 |
| 00:21.30 | NOSTALGIA | Long Prism | 1066 |
| 00:26.25 | HOPE | Gilded Pulse | 1315 |
| 00:32.20 | HEROISM | First Passage | 1578 |
| 00:37.65 | SUSPENSE | Restless Current | 2027 |
| 00:42.10 | ROMANCE | Velvet Fragment | 2133 |
| 00:47.05 | MYSTERY | Iron Lullaby | 2389 |
| 00:52.00 | SOLITUDE | Gentle Aperture | 2560 |
| 00:57.45 | FURY | Broken Pulse | 2937 |
| 01:02.90 | REVERIE | Glass Archive | 3301 |
| 01:08.35 | MIRTH | Sacred Bloom | 3328 |
| 01:12.80 | REVERENCE | Velvet Keeper | 3669 |
| 01:18.75 | TRIUMPH | Burnished Nocturne | 4095 |

</details>

---

## Screenshots

Every frame below is rendered by the v3 assembly UI (`celluloid86 --shot`) and
converted from its top-down 32-bit BMP to PNG. No HTML mockups, no design tool,
no compositing.

| GRIEF — 0741 Winter Requiem, live scope + OPEN + modified DNA | FURY — 2937 Broken Pulse, live audio + TRI + low octave |
|---|---|
| ![GRIEF](docs/screenshots/grief-winter-requiem.png) | ![FURY](docs/screenshots/fury-broken-pulse.png) |
| **TRIUMPH — 3882 First Postcard, live audio + OPEN + upper octave** | **AWE — 0000 Amber Aperture, landing view** |
| ![TRIUMPH](docs/screenshots/triumph-muted-aurora.png) | ![AWE](docs/screenshots/awe-amber-aperture.png) |

Each feel unifies its accent color across the entire instrument — Play button,
8 studio vertical macro faders, live oscilloscope, calibrated L/R meters, ADSR/FLT
telemetry bars, voicing pill, active cue card, and keyboard highlight. The 1280×800
interface is drawn using crisp 1px-chamfered hardware-rack panels and small-caps
vector stroke typography, streamed to X11 one scanline at a time (`PutImage`).

---

## What is inside

### A feel-first library of 4,096 cues

- **16 feels × 256 cues = 4,096 presets**, each with a unique name and a unique,
  specific scene description.
- Descriptions are built from **256 hand-written scene moments × 256 hand-written
  sonic textures** (`26,366` bytes of 100% verbatim text corpus stored in lazy
  Chunk 2 and composed at runtime in assembly). Examples:
  - *A daughter dialling a number she cannot delete — low brass swell bending into a sigh.*
  - *A riot shield line advancing through tear gas — full organ roaring with every stop pulled out.*
  - *A soldier walking through the airport arrivals gate — towering supersaw with all voices stacked to the sky.*
  - *The last brick placed on a house built by the whole street — hybrid hit with brass and bells ringing into a long tail.*
- Names are built from **64 adjectives × 64 nouns** (4,096 combinations), mapped
  bijectively across the library with preset `0000` locked to `"Amber Aperture"`.
- Cue parameters are synthesized deterministically on demand (`src/presets.s`) from
  compact archetype/feel tables rather than storing 160 KiB of redundant flat records:
  each of the 16 texture archetypes (felt piano, string ensemble, glass bells, FM bells,
  sub pulse, brass swell, choir pad, plucked harp, breathy flute, cathedral organ,
  supersaw, noise texture, arp pulse, warm bass, drone, hybrid hit) is shaped by
  feel-level mood shifts and coherent scene axes.

### A real AVX2 + FMA synthesizer, not a sample player

- **16-voice polyphonic AVX2 + FMA engine** with quietest-voice stealing, 96-sample
  (500 Hz) control rate, 8-wide SIMD oscillators, 1st-order ADAA soft saturation, and
  −100 dB minimax sine approximation.
- Per voice (`192`-byte L1-cache-resident voice record):
  - Two 8-wide PolyBLEP oscillators with **symmetric detune** centred on the note,
    sub oscillator, stereo noise/transient generator, and **8 wave shapes** (sine,
    triangle, saw, square, 25 % pulse, **stereo 7-saw supersaw**, hollow, pulse).
  - **8 engine flavours** (Analog Poly, String Ensemble, FM Glass/Bell, Choir/Pad,
    Pluck/Keys, Sub Bass, Organ/Drone, Hybrid Texture) with archetype-specific
    synthesis: stereo detuned companion pairs, moving stereo vowel formants,
    two-stage pluck/bell decay, felt/breath transients, coherent zero-phase FM with
    velocity-shaped modulation-index envelopes, adaptive organ drawbars, and
    chord-safe Arp Pulse gating.
  - Unified 2-lane stereo **TPT state-variable filter** (`LP24` cascaded, `LP12`,
    `BP`, `HP`, `Notch`), per-voice ADAA drive, smooth ADSR, resonant filter
    envelope, tempo-free 5-shape LFO (vibrato + filter modulation), and per-engine
    loudness trims.
- Global stereo effects (`src/fx.s`, compact 16-bit fixed-point delay/reverb/shimmer
  rings inside a `23.7 KB` `.bss` footprint):
  - Stereo **ensemble chorus**, damped **ping-pong delay**, 4-allpass + 8-line
    modulated Walsh-Hadamard **FDN reverb** with pre-delay, **air shelf** and stereo
    **octave-up granular shimmer**, low-end mono fold, DC blocker, peak limiter,
    soft-knee clip, and deterministic **TPDF dither**.
- Output: 48 kHz stereo 16-bit PCM. Deterministic offline WAV renderer and live
  output through `aplay` when it is installed.

### An instrument you can look at

- 1280×800 obsidian-and-brass studio console with crisp small-caps vector stroke
  typography (`src/font.s`, 408 bytes), category accent colors (3-byte RGB palette),
  live oscilloscope (`fx_scope_l`) and L/R peak meters, mini ADSR/FLT meters, eight
  live **Timbre DNA** vertical macro faders, a scrollable cue shelf, and a clickable
  two-octave keyboard.
- Full mouse support for feels, cues, prev/next, Play, RESET, EXPORT, octave, voicing
  pills, macro faders, and piano keys.
- Keyboard-first workflow: arrows browse, Space auditions, A–K play notes, Z/X
  transpose, V cycles voicings, R resets macros, P exports WAV, Esc/Q quits.

### 20× optimization across every axis (v2.0 → v3)

| Metric | v2.0 | v3 | Improvement |
|---|---:|---:|---:|
| Stripped static ELF on disk (`build/celluloid86`) | `444,064 B` (434 KiB) | **`22,120 B`** (21.6 KiB) | **20.08× smaller** |
| Unpacked static ELF (`build/celluloid86.raw`) | `444,064 B` | **`54,952 B`** (53.7 KiB) | **8.08× smaller** |
| Core audio static `.bss` (Chunk 0) | `668,728 B` | **`30,645 B`** | **21.82× less static RAM** |
| Steady-state `VmRSS` during `--bench` (`/proc`) | `548–616 KB` | **`92 KB`** packed (`96 KB` raw) | **~6× lower live RSS** |
| Single-voice render speed (`--bench --seconds 10`) | `30–34× RT` | **`665–805× RT`** (`804.89×` on #173) | **>22× faster** |
| 4-voice chord render (`10 s`, incl. WAV I/O, `.raw`) | — | **`314.8× RT`** (`31.8 ms`) | — |
| ELF security & dependencies | W^X, zero libc | **W^X clean** (`LOAD R E` + `GNU_STACK RW`), **zero libc** | Preserved |

- **Binary breakdown (`22,120 B` total):** `ELF headers = 176 B`, `Stage-0 NRV-S5 + E8 = 178 B`,
  `Stage-1 StateMap-PAQ v5-256 lazy unpacker = 2,494 B` (raw `2,955 B`), `Chunk 0 (Core DSP/FX/CLI) = 7,901 B`
  (raw `16,492 B`), `Chunk 1 (UI/Font/X11) = 3,610 B` (raw `7,544 B`), `Chunk 2 (Verbatim 672-string text corpus) = 7,761 B`
  (raw `26,366 B`).
- **RAM note:** The packed binary temporarily maps a `23 MB` anonymous scratch arena during
  one-time Stage-1 PAQ decoding (`VmHWM = 19,968 KB`) and immediately `munmap`s it before
  entering `main`, leaving **`92 KB` steady-state `VmRSS`** (`44 KB VmData`, `30,645 B` Chunk 0 `.bss`).
  The unpacked `build/celluloid86.raw` (`54,952 B`) runs with **`96 KB` peak `VmHWM`** and instant startup.

### Verification at a glance

- `make check` (`tests/run_checks.sh`): **45/45 checks pass** on `build/celluloid86` (`22,120 B`),
  including CLI basics, `verify_presets.py` (4,096/4,096 unique names/descriptions/em-dashes
  across 16 feels × 256), `--bench` (`783–805× RT`), 17 WAV renders across all 16 feels,
  `tools/quality_lab.py` (selftest 14/14, byte-identical determinism on preset 741, pitch/tuning
  guards C4 **`+0.76 c`** & A4 **`+1.41 c`**, 17/17 batch quality), 3 BMP screenshots, and the
  13-step live **Xvfb + xdotool** X11 smoke test (window geometry, keys, mouse click, mock
  `aplay` PCM pipe, clean Escape exit).
- 31-cue quality sweep (`tools/quality_lab.py --bin ./build/celluloid86 --sweep`, all 16 feels):
  **31/31 pass (0 failures)**; peak −14.82 to −1.28 dBFS (median −9.97 dBFS, zero clipping),
  RMS −26.48 to −14.31 dBFS (median −22.14 dBFS), stereo correlation +0.63 to +0.99 (median +0.85),
  median inharmonicity −23.83 dB, gate-delta ratio 0.47–1.23 (median 0.91).

See [docs/TESTING.md](docs/TESTING.md) for exact commands and verification harness details.

---

## Quick start

### Requirements

- Linux **x86-64** CPU with **AVX2 + FMA + F16C** (Intel Haswell 2013+ / AMD Excavator 2015+).
- Build tools: GNU `as`, GNU `ld` (binutils), `gcc` (build-time compressor only), `make`,
  and Python 3 (standard library only, build-time ELF packer).
- **Runtime dependencies: none.** `build/celluloid86` and `build/celluloid86.raw` are
  self-contained static pure-assembly executables with zero libc or shared libraries.
- Any local X11 display for the UI (`DISPLAY=:0`, Xvfb, Xephyr, …), 24-bit TrueColor.
- Optional: `aplay` (alsa-utils) for live speaker output.

### Build and launch

```bash
git clone https://github.com/shahroodazerov-stack/Assembly-Dsp.git
cd Assembly-Dsp
make
./build/celluloid86
```

`make` builds both the 21.6 KiB packed binary (`build/celluloid86`) and the 53.7 KiB
unpacked binary (`build/celluloid86.raw`).

```bash
make check        # full QA harness (45 checks: CLI, audio, presets, UI, X11 smoke)
make raw          # build only the unpacked 53.7 KiB static ELF (instant startup)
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
| <kbd>V</kbd> | Cycle feel-matched chord voicing (`1`, `5TH`, `TRI`, `OPEN`) |
| <kbd>R</kbd> | Reset all live Timbre DNA macro tweaks |
| <kbd>P</kbd> | Export the active cue to `./celluloid86-XXXX.wav` |
| <kbd>A</kbd> <kbd>W</kbd> <kbd>S</kbd> <kbd>E</kbd> <kbd>D</kbd> <kbd>F</kbd> <kbd>T</kbd> <kbd>G</kbd> <kbd>Y</kbd> <kbd>H</kbd> <kbd>U</kbd> <kbd>J</kbd> <kbd>K</kbd> | Play C · C♯ · D · D♯ · E · F · F♯ · G · G♯ · A · A♯ · B · C from the current octave |
| Drag fader | Adjust live Timbre DNA macro offset (−100..+100) |
| Mouse | Click feels, cue cards, `EXPORT`, `RESET`, prev/next, Play, octave −/+, voicing pills, or any piano key |
| <kbd>Esc</kbd> / <kbd>Q</kbd> | Quit (audio backend is stopped and reaped) |

The status pill in the top bar reads **LIVE** when `aplay` is connected and **IDLE**
when it is not. See [docs/MANUAL.md](docs/MANUAL.md) for display and audio troubleshooting.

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
./build/celluloid86 --bench --preset 173 --seconds 10
```

---

## The 16 feels

| # | Feel | Emotional territory | Showcase cue |
|---:|---|---|---|
| 01 | **AWE** | scale, wonder, the sublime | 0000 Amber Aperture |
| 02 | **DREAD** | fear, foreboding, unease | 0373 Hidden Horizon |
| 03 | **GRIEF** | loss, absence, letting go | 0741 Winter Requiem |
| 04 | **TENDERNESS** | intimacy, care, quiet love | 0768 Gentle Bloom |
| 05 | **NOSTALGIA** | memory, youth, what remains | 1066 Long Prism |
| 06 | **HOPE** | resolve, first light, repair | 1315 Gilded Pulse |
| 07 | **HEROISM** | courage, sacrifice, ascent | 1578 First Passage |
| 08 | **SUSPENSE** | tension, pursuit, the edge | 2027 Restless Current |
| 09 | **ROMANCE** | longing, devotion, desire | 2133 Velvet Fragment |
| 10 | **MYSTERY** | secrets, shadows, the unsaid | 2389 Iron Lullaby |
| 11 | **SOLITUDE** | isolation, stillness, inward | 2560 Gentle Aperture |
| 12 | **FURY** | rage, rupture, collision | 2937 Broken Pulse |
| 13 | **REVERIE** | dream, drift, weightless | 3301 Glass Archive |
| 14 | **MIRTH** | play, mischief, delight | 3328 Sacred Bloom |
| 15 | **REVERENCE** | sacred, solemn, eternal | 3669 Velvet Keeper |
| 16 | **TRIUMPH** | catharsis, victory, homecoming | 4095 Burnished Nocturne |

More on the taxonomy and record format in [docs/PRESETS.md](docs/PRESETS.md).

---

## Architecture at a glance

```
src/stage0.s       178 B Stage-0 NRV-S5 + inverse E8 call-target unpacker (0x4000B0)
src/loader.s       Stage-1 StateMap-PAQ v5-256 W^X lazy chunk unpacker (0x480000)
src/main.s         CLI, WAV + BMP writers, voicings, export, lazy chunk dispatch (Chunk 0)
src/io.s           raw-syscall I/O, formatting, parsing, env, clock (Chunk 0)
src/dsp.s          16-voice AVX2 + FMA synthesis engine + 8-wide ADAA (Chunk 0)
src/fx.s           stereo FX bus: chorus, ping-pong delay, FDN reverb, shimmer, 16-bit rings (Chunk 0)
src/presets.s      procedural 4,096-cue synthesizer + bijective name mapper (Chunk 0)
src/audio.s        live PCM pipe backend (aplay) with CLOEXEC handshake (Chunk 0)
src/ui.s           1280×800 studio console renderer + input dispatcher (Chunk 1, lazy)
src/font.s         compact vector stroke typography (59 glyphs, 408 B) (Chunk 1, lazy)
src/x11.s          X11 wire-protocol client, event loop, 1-scanline PutImage (Chunk 1, lazy)
src/preset_text.s  verbatim 672-string scene/texture/name corpus (26,366 B) (Chunk 2, lazy)
include/celluloid.inc  the single shared ABI contract
```

- **Strictly W^X clean, zero libc, zero dynamic loader.** `build/celluloid86` contains
  only `PT_LOAD R E` and `PT_GNU_STACK RW`. Every runtime chunk is decoded into an
  anonymous `PROT_READ|PROT_WRITE` mapping, inverse-BCJ filtered if executable, and
  flipped to `PROT_READ|PROT_EXEC` (Chunks 0/1) or `PROT_READ` (Chunk 2) before use —
  no page is ever simultaneously writable and executable.
- **3-Chunk Lazy Architecture.** Audio-only CLI commands (`--bench`, `--render`) unpack
  only Chunk 0 (`0x500000`) and never touch UI/X11 (Chunk 1, `0x600000`) or the text
  corpus (Chunk 2, `0x700000`).
- **No libX11, no libasound.** `src/x11.s` speaks the X11 11.0 core protocol directly
  over `/tmp/.X11-unix/X<N>`; `src/audio.s` streams raw S16 stereo PCM to `aplay`.

Deep dive: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### How "pure assembly" is kept honest

- All runtime code and data live in 12 `.s` files and `include/celluloid.inc`
  (**4,640 lines total**). Every byte that executes inside `build/celluloid86` (including
  Stage-0 and Stage-1 unpackers) is hand-written GNU x86-64 assembly.
- `tools/pack_cm.c` and `tools/pack.py` are **build-time** compressor/packer utilities
  only; neither is linked into or executed by `build/celluloid86`.
- `tools/verify_presets.py`, `tools/quality_lab.py`, `tools/make_screenshots.py`, and
  `tools/make_demo_reel.py` are offline QA and documentation helpers.
- The only external program the instrument itself can invoke is the optional `aplay`
  live-output player. Offline WAV rendering and BMP screenshots need nothing at all.

---

## Documentation

| Document | What it covers |
|---|---|
| [docs/MANUAL.md](docs/MANUAL.md) | Build, controls, CLI reference, output formats, live-audio and display troubleshooting |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 2-stage W^X lazy unpacker, AVX2+FMA DSP signal chain, 16-bit FX rings, procedural presets, X11 client, memory budget |
| [docs/PRESETS.md](docs/PRESETS.md) | The 16 feels, 256 scenes × 256 textures, 40-byte record format, archetypes |
| [docs/TESTING.md](docs/TESTING.md) | QA harness, WAV analyzer, preset validator, Xvfb smoke test, measurements |
| [LICENSE](LICENSE) | MIT for code and rendered audio |

---

## Scope and known limits (v3)

- CELLULOID 86 v3 is a **Linux x86-64 (AVX2 + FMA + F16C)** instrument. It is not a
  macOS/Windows binary, a VST/AU plug-in, or a sample library.
- The packed `build/celluloid86` (`22,120 B`) performs a one-time `~0.88 s` Stage-1
  StateMap-PAQ decode of Chunk 0 on startup (using a `23 MB` temporary scratch arena
  that is immediately `munmap`'d before `main`). For zero-latency CLI batching or
  minimal peak `VmHWM` (`96 KB`), use `build/celluloid86.raw` (`54,952 B`).
- The X11 client supports **local unix-socket displays** (`:N`, `unix:N`) with no
  Xauthority cookie exchange.
- Live speaker output relies on **`aplay`** (or `CELLULOID_APLAY`).

---

<div align="center">
<sub>CELLULOID 86 v3 — 4,096 ways to score a scene, in 21.6 KiB of pure x86-64 assembly.</sub>
</div>

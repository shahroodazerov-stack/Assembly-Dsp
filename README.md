<div align="center">

# CELLULOID 86

**The feel-first film score synthesizer.**
**4,096 cues in 16 feelings. Every line of runtime code is pure x86-64 assembly.**

![x86-64](https://img.shields.io/badge/x86--64-pure%20assembly-e7b567?style=flat-square&labelColor=11151b)
![binary](https://img.shields.io/badge/binary-26.9%20KiB-e7b567?style=flat-square&labelColor=11151b)
![presets](https://img.shields.io/badge/presets-4%2C096-e7b567?style=flat-square&labelColor=11151b)
![feels](https://img.shields.io/badge/feels-16-e7b567?style=flat-square&labelColor=11151b)
![dependencies](https://img.shields.io/badge/runtime%20deps-none-e7b567?style=flat-square&labelColor=11151b)
![license](https://img.shields.io/badge/license-MIT-e7b567?style=flat-square&labelColor=11151b)

[![CELLULOID 86 — AWE / Amber Aperture](docs/screenshots/awe-amber-aperture.png)](docs/screenshots/awe-amber-aperture.png)

</div>

CELLULOID 86 v3 is a complete software film-score synthesizer that fits in a single
**26.9 KiB** static Linux ELF binary (**`27,509` bytes** — **16.14× smaller** than v2.0's
`444,064` bytes). There is no libc, no framework, no dynamic linker, no VST host, no
Electron shell, and no C in the runtime. The 2× oversampled AVX2+FMA DSP engine, the
float32 scoring-stage spatial FX & mastering chain, the procedural 4,096-cue preset
library, the verbatim 672-string scene/texture corpus, the software UI renderer, the
vector stroke typography, the X11 protocol client, the WAV/BMP writers, the CLI, and
the W^X-clean two-stage lazy self-unpacker are all written in GNU x86-64 assembly.

It is organized the way a film composer thinks: **by the feeling of the scene**,
not by oscillator type. Choose a feel, read the scene, pick the cue, hit
<kbd>Space</kbd>. Every cue is a complete sonic answer: a scene moment, a
specific texture, a tuned synth patch, and eight live timbre-DNA macros.

---

## Hear it

The **16 Feels Reel** is 98.25 seconds — one cue from each feel, voiced as a
mood-matched chord with a short strum (`--notes` + `--strum-ms`), stitched with
attack-preserving tail-overlapped cosine fades, active-RMS leveled, 4× true-peak
checked (`−1.0 dBTP` ceiling), and TPDF-dithered. Every sound is rendered directly
by the signed-off v3 assembly engine (`build/celluloid86`, `27,509 B`) from the
shipped presets.

| Demo | Length | What it is |
|---|---|---|
| [**celluloid86-16-feels-reel.wav**](docs/audio/celluloid86-16-feels-reel.wav) | 98.25 s | The full tour: AWE → TRIUMPH, one chord-voiced cue per feel |
| [01-amber-aperture.wav](docs/audio/01-amber-aperture.wav) | 8.50 s | AWE / 0000 Amber Aperture — raw single-note render (C4) |
| [02-winter-requiem.wav](docs/audio/02-winter-requiem.wav) | 9.00 s | GRIEF / 0741 Winter Requiem — raw single-note render (G3) |
| [03-gilded-symphony.wav](docs/audio/03-gilded-symphony.wav) | 10.00 s | TRIUMPH / 4095 Burnished Nocturne — raw single-note render (C4) |

All files are 48 kHz stereo 16-bit PCM WAV passing `tools/verify_wav.py` with
**0 failures, 0 warnings, and 0 clipped samples**. The reel peaks at **−3.86 dBFS**
(**−3.80 dBTP** 4× true peak), averages **−20.21 dBFS RMS**, measures stereo
correlation **+0.801** (**+0.944** below 150 Hz!), DC `0.0`, and decays into
**−95.77 dBFS** TPDF-dithered silence on the final 50 ms. The three feature cues
are raw single-note `--render` output with no post-processing (peaks −11.37 /
−11.07 / −6.70 dBFS, tails −60.94 / −71.43 / −70.87 dBFS, `last_abs = 0`).

<details>
<summary><b>Reel timeline (16 feels)</b></summary>

| Start | Feel | Cue | ID | Voicing |
|---:|---|---|---:|---|
| 00:00.00 | AWE | Amber Aperture | 0000 | C3 G3 C4 E4 G4 C5 (40 ms) |
| 00:06.55 | DREAD | Hidden Horizon | 0373 | G2 C♯3 G3 A♯3 (30 ms) |
| 00:12.10 | GRIEF | Winter Requiem | 0741 | E2 B2 E3 G3 B3 (35 ms) |
| 00:18.25 | TENDERNESS | Gentle Bloom | 0768 | E3 G♯3 B3 E4 G♯4 (45 ms) |
| 00:23.80 | NOSTALGIA | Long Prism | 1066 | A2 E3 A3 C♯4 E4 (30 ms) |
| 00:29.35 | HOPE | Gilded Pulse | 1315 | C4 E4 G4 C5 E5 G5 (75 ms) |
| 00:35.90 | HEROISM | First Passage | 1578 | E2 B2 E3 B3 E4 (35 ms) |
| 00:42.05 | SUSPENSE | Restless Current | 2027 | G2 G3 C♯4 (25 ms) |
| 00:47.20 | ROMANCE | Velvet Fragment | 2133 | A2 E3 A3 C♯4 E4 A4 (40 ms) |
| 00:52.95 | MYSTERY | Iron Lullaby | 2389 | G2 D3 F♯3 A♯3 D4 (35 ms) |
| 00:58.70 | SOLITUDE | Gentle Aperture | 2560 | C3 G3 C4 D4 (200 ms) |
| 01:04.85 | FURY | Broken Pulse | 2937 | E2 A2 E3 A3 C4 E4 (15 ms) |
| 01:11.00 | REVERIE | Glass Archive | 3301 | C3 G3 C4 E4 G4 D5 (55 ms) |
| 01:17.15 | MIRTH | Sacred Bloom | 3328 | G3 C4 E4 G4 B4 E5 (70 ms) |
| 01:22.10 | REVERENCE | Velvet Keeper | 3669 | C2 G2 C3 E3 G3 C4 (45 ms) |
| 01:29.25 | TRIUMPH | Burnished Nocturne | 4095 | C2 C3 G3 C4 E4 G4 C5 (12 ms) |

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
- Cue parameters are synthesized deterministically on demand (`src/presets.s`) with
  verified byte-exact `163,840 / 163,840` ASM↔Python parity (`tools/gen_presets.py --check`),
  shaping all 16 texture archetypes across distinct feel moods and recentered DNA macros.

### A hyperreal 2× oversampled AVX2 + FMA synthesizer

- **16-voice polyphonic AVX2 + FMA engine** (`384`-byte L1-resident voice records)
  with click-free voice stealing (`1.5 ms` exponential tail), mult-of-8 sub-blocks
  (`<= 96` frames), Remez degree-5 `dsp_exp2` (`<= 0.0005 c` tuning error across
  MIDI 12..108), and Remez degree-9 `dsp_sin8` (`-136.1 dB` max error).
- **Physical & acoustic oscillators:** branchless cubic B-spline `PolyBLEP4` /
  `PolyBLAMP4` waves (including centered stereo 7-saw supersaw and `0.5*(saw+sq)`
  Wave 7), decoupled pure-sine FM with Carson AA index cap & stereo detuned
  carriers, Choir **Rosenberg glottal pulse** (`OQ=0.62`) feeding a pre-SVF
  3-formant (`+F1 − F2 + F3`) vowel-morph filter bank, phase-aligned **Brass**
  `saw + lip-buzz PM` horn core, **Bowed String** Helmholtz slip-stick + BP rosin
  noise, **Piano/Harp** wire stiffness `B` + LP wool hammer, 50 ms **Flute** breath
  chiff, 16' organ drawbars, phase-locked warm sub bass, 3-pole pink noise textures,
  and `[2.756, 5.404, 1.4142]` **Hybrid Hit** metallic partials.
- **2× `HIIR-4c` oversampled nonlinear filter & saturation:** equiripple polyphase
  halfband wraps a **ZDF 4-pole nonlinear OTA ladder** (`LP24`) or **Cytomic TPT SVF**
  (`LP12/BP/HP/Notch`) modulated in Hz with per-sample 96 kHz ramping, followed by an
  asymmetric tube/tape `tanh_p54` waveshaper, 11.5 Hz DC blocker, and 2-band
  per-voice **acoustic body/soundboard TPT peaking EQ**.
- **Organic expression:** exact `r32` exponential key-tracked decays/releases
  (with harmonic release damper and `-90 dBFS` ramp-to-0 tail), RC & smoothstep
  S-curve attacks, delayed-onset vibrato with rate jitter, 2-pole orthogonal
  Brownian micro-drift (`PR_GLIDE`), wired `PR_VEL_SENS`/`PR_PENV`, zero-zipper
  live macro slew (`tau = 20 ms`), and `9.0 s` FX tail tracking (`dsp_tail = 432,000`).
- **Float32 scoring-stage spatial FX & Hollywood mastering bus (`src/fx.s`, `398,048 B` `.bss`):**
  - 24 kHz float32 bus (19-tap Blackman halfband FIR 48k↔24k): **6-tap Solina
    ensemble chorus**, **1.0 s true stereo ping-pong tape delay** (Hermite4,
    wow/flutter, Padé sat, ducking), and **grain-free octave shimmer** (4-pole AA,
    85.3 ms dual-grain Hann OLA, 90° L/R stagger, `±3 c` detune).
  - 48 kHz float32 **scoring-stage reverb**: 16-tap Abbey-Road/AIR early reflections,
    12–38 ms pre-delay, 110 Hz HPF, 4-stage Schroeder allpass diffuser, and an
    interleaved **8-line mutually-prime FDN** (`[1409..3803]`, Hermite4, Jot
    per-line T60 + HF damping, 15 Hz DC block, orthogonal sign-flipped rotated
    Hadamard `Q`).
  - 48 kHz float32 **mastering bus**: NaN/Inf guard, Cytomic TPT-SVFs (`25 Hz` sub HP,
    M/S **LR4 @ 165 Hz** + air widener, `350 Hz` mud dip, `3.8 kHz` silk, **`+2.8 dB`
    @ `8.5 kHz` air shelf**), transformer/tape saturation + DC servo, `19 kHz`
    ultrasonic LP, dual-stage log2 glue compressor (`-14 dBFS`, 2:1), **32-sample
    Kaiser true-peak lookahead limiter** + C2 ceiling (`-1.21 dBFS`), and
    **deterministic AVX2 TPDF dither** → unbiased S16LE.

### Hyperrealism upgrades (BEFORE → AFTER3 measured)

| Metric | v3.0 Baseline (`22,120 B`) | v3.x Hyperreal (`27,509 B`) | Improvement |
|---|---:|---:|---:|
| High-note aliasing (22 tests, mean / worst) | `−114.88` / `−14.36 dBc` | **`−133.43` / `−49.11 dBc`** | **−18.6 dB mean / −34.8 dB worst** |
| Max chord 4× true peak (16 feels, `verifier-audio`) | `+0.24 dBTP` | **`−1.42 dBTP`** (`0` clips) | **Zero intersample overs** |
| Low-band `<150 Hz` corr (16 chords mean) | `+0.84` (min `+0.53` QA) | **`+0.97`** (`0.92..0.99`) | **Rock-solid cinema bass** |
| Pure reverb IR (`decay_mono` / `p2m` / `RT60`) | `0.750` / `21.35 dB` / `15.5 s` flat | **`0.983` / `17.15 dB` / `4.34–5.58–5.38–3.94 s`** | **Smooth Abbey-Road decay** |
| Tail cepstral metallic-ring z (QA median, single/low) | `23.09` / `19.82` | **`13.09` / `6.03`** | **−43 % / −70 % ringing** |
| 16-texture loudness spread (`verifier-audio`) | `11.32 LU` | **`6.35 LU`** (`std 1.50 LU`) | **−4.97 LU tighter** |
| Note-off `d2` click level (mean) | `−20.74 dBFS` | **`−36.62 dBFS`** | **−15.9 dB cleaner** |
| Tuning error `\|cents_fft\|` (mean) | `3.55 c` | **`1.64 c`** (`U_sub ±0.17 c`) | **2.2× tighter** |
| Stripped static ELF (`build/celluloid86`) | `22,120 B` (v2.0: `444,064 B`) | **`27,509 B`** (26.9 KiB) | **16.14× vs v2.0** |
| Unpacked ELF (`build/celluloid86.raw`) | `54,952 B` | **`70,960 B`** (69.3 KiB) | **6.26× vs v2.0** |
| Single-voice speed (`--bench --seconds 4`) | `693× RT` (12 kHz int16) | **`22.0–39.2× RT`** (`15.2×` 4-voice) | **~3–4.5 % of 1 core live** |
| Steady-state `VmRSS` (`/proc`) | `92 KB` | **`476 KB`** packed / **`480 KB`** raw | **Fits inside L2 cache** |
| ELF security & deps | W^X, zero libc | **W^X clean** (`R E` + `GNU_STACK RW`), **zero libc** | Preserved |

- **Binary breakdown (`27,509 B` total):** `ELF headers = 176 B`, `Stage-0 NRV-S5 + E8 = 178 B`,
  `Stage-1 StateMap-PAQ v5-256 = 2,494 B` (raw `2,955 B`), `Chunk 0 (Core DSP/FX/CLI) = 13,292 B`
  (raw `30,948 B`), `Chunk 1 (UI/Font/X11) = 3,608 B` (raw `7,544 B`), `Chunk 2 (Verbatim 672-string corpus) = 7,761 B`
  (raw `26,366 B`).
- **RAM note:** The packed binary temporarily maps a `23.6 MiB` scratch arena during
  one-time Stage-1 PAQ decoding (`VmHWM = 19,968 KB`) and immediately `munmap`s it before
  `main`, leaving **`476 KB` steady-state `VmRSS`** (`408,213 B` Chunk 0 `.bss`, dominated
  by the `398,048 B` float32 FX pool). The unpacked `build/celluloid86.raw` (`70,960 B`)
  starts instantly with **`480 KB` live `VmRSS`**.

### Verification at a glance

- `make check` (`tests/run_checks.sh`): **45/45 checks pass** on `build/celluloid86` (`27,509 B`),
  including CLI basics, `verify_presets.py` (4,096/4,096 unique names/descriptions/em-dashes),
  `gen_presets.py --check` (`163,840 / 163,840` byte parity), `quality_lab.py` (selftest 20/20,
  batch 17/17, determinism 3/3), 3 distinct BMP screenshots, and the 13-step **Xvfb + xdotool**
  X11 smoke test (`mock aplay` PCM streaming + clean `Escape` exit).
- Fuzz battery: **176/176 pass** across all 16 feels, 16 textures ×2, 8 engines × MIDI 12..120,
  chords, strums, ±100 macros, combined extremes, and 12 s tails (`0` clips, `0` NaN/Inf,
  `last=0`, tails `−79.9..−98.7 dBFS`).

See [docs/TESTING.md](docs/TESTING.md) for the complete verification matrix and delta tables.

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

`make` builds both the 26.9 KiB packed binary (`build/celluloid86`) and the 69.3 KiB
unpacked binary (`build/celluloid86.raw`).

```bash
make check        # full QA harness (45 checks: CLI, audio, presets, UI, X11 smoke)
make raw          # build only the unpacked 69.3 KiB static ELF (instant startup)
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

See [docs/MANUAL.md](docs/MANUAL.md) for display and audio troubleshooting.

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
./build/celluloid86 --bench --preset 173 --seconds 4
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
src/dsp.s          16-voice AVX2+FMA engine: PolyBLEP4/BLAMP4, 2x HIIR OS, ZDF ladder (Chunk 0)
src/fx.s           24/48 kHz f32 FX: Solina, tape delay, shimmer, FDN reverb, master bus (Chunk 0)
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
  flipped to `PROT_READ|PROT_EXEC` (Chunks 0/1) or `PROT_READ` (Chunk 2) before use.
- **3-Chunk Lazy Architecture.** Audio-only CLI commands (`--bench`, `--render`) unpack
  only Chunk 0 (`0x500000`) and never touch UI/X11 (Chunk 1, `0x600000`) or the text
  corpus (Chunk 2, `0x700000`).
- **No libX11, no libasound.** `src/x11.s` speaks the X11 11.0 core protocol directly
  over `/tmp/.X11-unix/X<N>`; `src/audio.s` streams raw S16 stereo PCM to `aplay`.

Deep dive: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### How "pure assembly" is kept honest

- All runtime code and data live in 12 `.s` files and `include/celluloid.inc`
  (**6,706 lines total**). Every byte that executes inside `build/celluloid86` (including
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
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 2-stage W^X lazy unpacker, 2× HIIR + ZDF DSP chain, float32 FX/FDN/master bus, memory budget |
| [docs/PRESETS.md](docs/PRESETS.md) | The 16 feels, 256 scenes × 256 textures, procedural 40-byte record, archetypes |
| [docs/TESTING.md](docs/TESTING.md) | QA harness, WAV analyzer, fuzz/X11 verification, BEFORE → AFTER3 delta tables |
| [LICENSE](LICENSE) | MIT for code and rendered audio |

---

## Scope and known limits (v3)

- CELLULOID 86 v3 is a **Linux x86-64 (AVX2 + FMA + F16C)** instrument. It is not a
  macOS/Windows binary, a VST/AU plug-in, or a sample library.
- The packed `build/celluloid86` (`27,509 B`) performs a one-time Stage-1
  StateMap-PAQ decode of Chunk 0 on startup (using a `23.6 MiB` temporary scratch arena
  that is immediately `munmap`'d before `main`). For zero-latency CLI batching, use
  `build/celluloid86.raw` (`70,960 B`, `480 KB` live `VmRSS`).
- The X11 client supports **local unix-socket displays** (`:N`, `unix:N`) with no
  Xauthority cookie exchange.
- Live speaker output relies on **`aplay`** (or `CELLULOID_APLAY`).

---

<div align="center">
<sub>CELLULOID 86 v3 — 4,096 ways to score a scene, in 26.9 KiB of pure x86-64 assembly.</sub>
</div>

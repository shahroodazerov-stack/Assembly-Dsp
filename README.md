<div align="center">

# CELLULOID 86

**The feel-first film score synthesizer.**
**4,096 cues in 16 feelings. Every line of runtime code is pure x86-64 assembly.**

![x86-64](https://img.shields.io/badge/x86--64-pure%20assembly-e7b567?style=flat-square&labelColor=11151b)
![binary](https://img.shields.io/badge/binary-39.9%20KiB-e7b567?style=flat-square&labelColor=11151b)
![presets](https://img.shields.io/badge/presets-4%2C096-e7b567?style=flat-square&labelColor=11151b)
![feels](https://img.shields.io/badge/feels-16-e7b567?style=flat-square&labelColor=11151b)
![dependencies](https://img.shields.io/badge/runtime%20deps-none-e7b567?style=flat-square&labelColor=11151b)
![license](https://img.shields.io/badge/license-MIT-e7b567?style=flat-square&labelColor=11151b)

[![CELLULOID 86 — AWE / Amber Aperture](docs/screenshots/awe-amber-aperture.png)](docs/screenshots/awe-amber-aperture.png)

</div>

CELLULOID 86 (v4 Physical & Acoustic Hyperrealism Engine) is a complete software
film-score synthesizer that fits in a single **39.9 KiB** static Linux ELF binary
(**`40,838` bytes** — **10.87× smaller** than v2.0's `444,064` bytes). There is no
libc, no framework, no dynamic linker, no VST host, no Electron shell, and no C in
the runtime. The 2× oversampled AVX2+FMA physical-modeling DSP engine, the
48 kHz float32 scoring-stage 16-line FDN reverb, WSOLA shimmer, RE-201 tape echo,
and Abbey Road / Sterling mastering chain, the procedural 4,096-cue preset library,
the verbatim 672-string scene/texture corpus, the software UI renderer, the vector
stroke typography, the X11 protocol client, the WAV/BMP writers, the CLI, and the
W^X-clean two-stage lazy self-unpacker are all written in GNU x86-64 assembly.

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
by the signed-off v4 assembly engine (`build/celluloid86`, `40,838 B`) from the
shipped presets.

| Demo | Length | What it is |
|---|---|---|
| [**celluloid86-16-feels-reel.wav**](docs/audio/celluloid86-16-feels-reel.wav) | 98.25 s | The full tour: AWE → TRIUMPH, one chord-voiced cue per feel |
| [01-amber-aperture.wav](docs/audio/01-amber-aperture.wav) | 8.50 s | AWE / 0000 Amber Aperture — raw single-note render (C4) |
| [02-winter-requiem.wav](docs/audio/02-winter-requiem.wav) | 9.00 s | GRIEF / 0741 Winter Requiem — raw single-note render (G3) |
| [03-gilded-symphony.wav](docs/audio/03-gilded-symphony.wav) | 10.00 s | TRIUMPH / 4095 Burnished Nocturne — raw single-note render (C4) |

All files are 48 kHz stereo 16-bit PCM WAV passing `tools/verify_wav.py` with
**0 failures, 0 warnings, and 0 clipped samples**. The reel peaks at **−3.09 dBFS**
(**−3.00 dBTP** 4× true peak), averages **−20.25 dBFS RMS** (**−16.8 LUFS**),
measures stereo correlation **+0.850** (**+0.990** below 150 Hz, **+0.997** below
80 Hz), DC `0.0`, and decays into **−92.40 dBFS** TPDF-dithered silence on the
final 50 ms. The three feature cues are raw single-note `--render` output with no
post-processing (4× true peaks −1.47 / −4.79 / −2.09 dBTP, `<150 Hz` correlation
+0.988 / +0.987 / +0.987, pitch errors +0.7 / +0.7 / +0.1 c, tails −65.49 /
−69.06 / −67.74 dBFS, `last_abs = 0`).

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

Every frame below is rendered by the assembly UI (`build/celluloid86 --shot`,
capturing the live v4 oscilloscope, meters, and DNA) and converted from its
top-down 32-bit BMP to PNG. No HTML mockups, no design tool, no compositing.

| GRIEF — 0741 Winter Requiem, live scope + OPEN + modified DNA | FURY — 2937 Broken Pulse, live audio + TRI + low octave |
|---|---|
| ![GRIEF](docs/screenshots/grief-winter-requiem.png) | ![FURY](docs/screenshots/fury-broken-pulse.png) |
| **TRIUMPH — 3882 First Postcard, live audio + OPEN + upper octave** | **AWE — 0000 Amber Aperture, landing view** |
| ![TRIUMPH](docs/screenshots/triumph-muted-aurora.png) | ![AWE](docs/screenshots/awe-amber-aperture.png) |

Each feel unifies its accent color across the entire instrument — Play button,
8 studio vertical macro faders, live oscilloscope, calibrated L/R meters, ADSR/FLT
telemetry bars, voicing pill, active cue card, and keyboard highlight. The 1280×800
interface is drawn using crisp 1px-chamfered hardware-rack panels and antialiased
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
  verified byte-exact `163,840 / 163,840` ASM↔Python parity and **116 parameter
  guards** (`tools/gen_presets.py --check`), shaping all 16 texture archetypes
  across distinct feel moods and recentered DNA macros.

### v4 Physical & Acoustic Hyperrealism Engine (2× Oversampled AVX2 + FMA)

- **16-voice polyphonic AVX2 + FMA engine (`src/dsp.s`, `V_SIZE = 512 B` L1-resident
  voices, `40,128 B` code)** with click-free voice stealing (`1.5 ms` exponential
  tail), mult-of-8 sub-blocks (`<= 96` frames), Remez degree-5 `dsp_exp2`
  (`<= 0.0005 c` tuning error), Remez degree-9 `dsp_sin8` (`-136.1 dB` max error),
  quadratic 48 kHz phase ramps (`dsp_phase_ramp8_q`), chord micro-onset stagger,
  96 kHz live macro slew, 16-texture release damper, and `-96 dBFS` ramp-to-0 tails.
- **Dedicated physical & acoustic voice models across all 16 textures:**
  - *Felt Piano (`tex 0`) & Concert Harp (`tex 7`)*: 56-partial stereo stiff-wire
    Fletcher dispersion with Weinreich 2-stage trichord unison, velocity-nonlinear
    felt hammer / pluck-point comb, coupled keybed & click-free key-off wool damper
    thump, and 3-mode spruce soundboard EQ.
  - *Bowed Orchestral Strings (`tex 1`)*: 5-desk Concertmaster-anchored Hybrid
    Helmholtz (`PolyBLAMP4` + Chebyshev additive, pitch-normalized bridge-force
    sheen), 6 kHz quadrature vibrato, Guettler bow-catch + cyclostationary stereo
    rosin, symphonic seating pan, and an 8-lane AVX2 register-adaptive 4-mode
    wooden body (`A0 / B1- / B1+ / Bridge Hill`).
  - *Orchestral Brass Swell (`tex 5`)*: 3-horn Fay-Poisson Burgers shock-wave
    "Cuivré" wave-steepening core (`+ w2==7` reedy mode), swell-coupled filter,
    800–3,400 Hz lip-puff transient, and 3-stage bell-flare & bore formants.
  - *Cathedral Choir (`tex 6`)*: 4-singer quadrature SATB engine using dynamic-OQ
    C0 LF-Rosenberg glottal pulses + 2-corner `PolyBLAMP4`, separate vibrato,
    jitter and entry per singer, glottal-synced breath, a closed-lip hum, and a 5-formant vocal tract morphed smoothly at 48 kHz.
  - *Breathy Concert Flute (`tex 8`)*: Chebyshev `H1..H4` jet-deflection bore
    with velocity overblow, diaphragm AM/pitch vibrato, overblown H2 chiff, and
    2-mode SSE TPT-SVF embouchure resonators.
  - *Cathedral Pipe Organ (`tex 9`)*: 8' Principal + 5 micro-detuned Werkprinzip
    ranks, soft flute or full chorus with a mixture stop, speech chiff wind-puff, -4 c / 22 ms scoop,
    and slow bellows windchest breathing.
  - *Glass & FM Bells (`tex 2, 3`)*: 8 profiles × 6 radially-split beating modes,
    48 kHz Carson-capped stereo FM shimmer, and resonant mallet TPT-BP.
  - *Supersaw (`tex 10`), Evolving Drone (`tex 14`), Sub/Warm Bass (`tex 4, 13`),
    Arp (`tex 12`), Foley Noise (`tex 11`), & Hybrid Hit (`tex 15`)*: JP-8000
    7-strand drifting Supersaw with quadrature anchor & 145 Hz Side HPF; 6-partial
    C∞ evolving Drone with sweeping stereo formants; phase-locked mono
    Sub/Warm Bass with punch drop; zero-click 6 kHz 3.5 ms C2 smoothstep Arp;
    4-layer Foley Noise with post-filter 85 Hz mono sub-thunder; and Brass Slam +
    5-mode metallic Anvil + 140→42 Hz Taiko Hybrid Hit.
- **2× `HIIR-4c` oversampled nonlinear filter & ADAA1 saturation:**
  - Per-stage soft-saturated ZDF **4-pole OTA ladder** (`LP24`) with Zavalishin
    bass compensation (`alpha = 0.90`) or OTA-saturated, soft-damped **Oberheim-SEM Cytomic
    TPT SVF** (`LP12/BP/HP/Notch`), Hz-domain cutoff ramped at 96 kHz.
  - 8-wide AVX2 cancellation-free **conjugate 1st-order ADAA tube/tape waveshaper**
    (static + 96 kHz live Grit slew, zero DC) and 11.5 Hz DF2T DC blocker.
- **48/24 kHz float32 spatial FX & Abbey Road / Sterling mastering bus (`src/fx.s`, `14,116 B` code, `508,352 B` `.bss`):**
  - *Stage 1a — Native 48 kHz 6-tap bass-safe Solina / Dimension-D Chorus*: LR4
    160 Hz bass-bypass crossover, 6-lane AVX2 `vgatherdps` Hermite4, ADAA1 BBD
    compander, 240 Hz BW2 wet sub-guard, 16 kHz silky LP, Dimension-D crossfeed.
  - *Stage 1b — 24 kHz RE-201 Multi-Head Tape Echo*: Blackman half-band FIR
    (auto-gated), 90 Hz magnetic head-bump, 2× `HIIR-4c` ADAA1 magnetic hysteresis,
    golden-ratio stereo + RE-201 head-1 taps, capstan wow/flutter/azimuth, C1
    ducking, and 200 Hz Side HPF.
  - *Stage 1.5 — Native 48 kHz True-Stereo 4-Grain WSOLA Velvet Shimmer*: 240 Hz
    HPF, 6-pole Chebyshev-II 8.2 kHz pre-AA, Niemitalo `Opt-6p5o-2x`, `+12 st`
    octave + feel-aware `+7 st` cathedral fifth (a trace of octave and no fifth on
    acoustic instruments), and 4-stage prime velvet allpass.
  - *Stage 2 — 48 kHz Scoring-Stage Reverb*: 24-tap 3-zone AIR Lyndhurst / Abbey
    Road Early Reflections (`9.5 / 5.2 / 2.6 kHz` distance-progressive LP, LR4
    280 Hz ER Side monoizer), 85 Hz HPF + 4-stage mod-gain cross-coupled stereo
    diffuser, and a **16-line split-bank prime FDN** (`[1181..4019]`) with
    paraunitary velvet scattering, 3-band proportional TPT shelving, and LR4
    275 Hz Late Side HPF. Each cue gets its own room: reverb time and wall distance
    follow the instrument (close stage for piano, cathedral for organ and choir), so does distance, and
    chorus and echoes feed the room too.
  - *Stages 3–4 — Abbey Road / Sterling Mastering Console*: NaN/Inf guard, 25 Hz
    sub HPF, **LR4 185 Hz M/S bass rescue** + 2.8 kHz Side air, 4-band Pultec /
    Sterling EQ (`+0.9 dB` @ 80 Hz, `-1.4 dB` @ 320 Hz, `+1.4 dB` @ 3.8 kHz,
    `+2.6 dB` @ 9.5 kHz), singularity-free ADAA1 console + Thiran 0.5-samp AP +
    250 Hz iron-core LF transformer + 10 Hz DC servo, 19 kHz LP, **exact 48-tap ITU-R BS.1770-4 32-sample peak-hold
    lookahead limiter** (`-1.46 dBTP` target) + C2 ceiling, and **2nd-order
    psychoacoustic noise-shaped TPDF dither** with `-110/-116 dBFS` hysteresis
    auto-black gate → unbiased S16LE.

### Hyperrealism upgrades (BEFORE v3 → AFTER v4 Final measured)

| Metric | BEFORE (v3, `27,509 B`) | AFTER (v4 Final, `40,838 B`) | Improvement |
|---|---:|---:|---:|
| Global integrity (284 renders: clips / max 4× TP / max `\|DC\|`) | `0` / `−1.268 dBTP` / `0.00018` | **`0` / `−1.462 dBTP` / `0.000041`** | **4.4× lower DC, tighter ceiling** |
| Clicks & zipper (284 renders: `locZip>0` / `gateD>1.5` / `blk96>1.10`) | `0 / 0 / 0` (`max 1.097`) | **`0 / 0 / 0`** (`max b96 = 1.044`) | **Zero clicks or block-boundary zipper** |
| Low-end coherence (`p2192` C4 / A4 `<150 Hz` corr) | `+0.133` (`−2.56 dB` fold) / `+0.177` | **`+0.983` (`−0.04 dB` fold) / `+0.968`** | **`+0.850` phase rescue** |
| Low-end coherence (31-Preset Sweep min/med; C2 min/med) | `+0.133/+0.939`; `+0.919/+0.987` | **`+0.878/+0.983`; `+0.965/+1.000`** | **Rock-solid cinema sub-bass** |
| High-note aliasing (27 cues M84–108, med / M108 `alias_exp`) | `−41.93` / `−41.96 dBc` | **`−59.21` / `−64.70 dBc`** | **−17.3 to −22.7 dB cleaner** |
| Velocity dynamic bloom (`v45→120`, 16-Tex mean / 5-acoustic med) | `+0.061` / `+0.036 oct` | **`+0.348` / `+0.883 oct`** | **5.7×–6.1× expressive bloom** |
| Tuning accuracy (65 cues M36–84 max `\|c\|`; 31-Sweep `>8 c` fails) | `8.74 c`; `3` fails | **`5.36 c` (med `1.25 c`); `0` fails** | **100% concert-pitch lock** |
| Loudness parity (31-Preset Sweep RMS / LUFS spread) | `12.14 dB` / `13.32 LU` | **`4.80 dB` / `5.27 LU`** | **−7.34 dB / −8.05 LU tighter** |
| Loudness parity (16-Tex C4 / Chord / 16-Feels RMS spread) | `7.21` / `5.09` / `6.90 dB` | **`4.03` / `3.85` / `4.79 dB`** | **−2.11 to −3.18 dB tighter** |
| Strict Hyperrealism Suite (`quality_lab.py --hyperrealism-suite --strict`) | 13 target misses | **`41/41 PASS, 0 target misses (rc=0)`** | **100% green** |
| Reverb Probes (`--reverb-probe`, 3 probes) | — | **`3/3 PASS`** (`8k/500 0.78–0.83`, `mono 0.95–1.00`, `cepsZ 4.4–5.0`) | **Smooth AIR Lyndhurst hall** |
| Stripped static ELF (`build/celluloid86`) | `27,509 B` (v2.0: `444,064 B`) | **`40,838 B`** (`39.9 KiB`) | **10.87× vs v2.0** |
| Unpacked ELF (`build/celluloid86.raw`) | `70,960 B` | **`109,664 B`** (`107.1 KiB`) | **4.05× vs v2.0** |
| Single-voice speed (`--bench --seconds 4`) | `22.0–39.2× RT` | **`47.6–63.1× RT`** (`25.8–37.3×` 4-voice `.raw`) | **~1.6–2.1 % of 1 core live** |
| Steady-state `VmRSS` (`/proc`, CLI DSP) | `476 KB` / `480 KB` | **`644 KB` packed / `632 KB` raw** | **Fits inside L2 cache** |
| ELF security & ISA purity | W^X, zero libc, 0 EVEX | **W^X clean (`R E` + `GNU_STACK RW`), zero libc, 0 EVEX** | Preserved |

- **Binary breakdown (`40,838 B` total):** `ELF headers = 176 B`, `Stage-0 NRV-S5 + E8 = 178 B`,
  `Stage-1 StateMap-PAQ v5-256 = 2,494 B` (raw `2,955 B`), `Chunk 0 (Core DSP/FX/CLI) = 26,596 B`
  (raw `70,648 B`: `.text = 59,024 / 65,536 B`, `.rodata = 11,050 B`, `.rodata.str = 574 B`),
  `Chunk 1 (UI/Font/X11) = 3,633 B` (raw `7,544 B`), `Chunk 2 (Verbatim 672-string corpus) = 7,761 B`
  (raw `26,366 B`).
- **RAM note:** The packed binary temporarily maps a `23.6 MiB` scratch arena during
  one-time Stage-1 PAQ decoding (`VmHWM = 20,096 KB`) and immediately `munmap`s it before
  `main`, leaving **`644 KB` steady-state CLI `VmRSS`** (`520,437 B` Chunk 0 `.bss`, dominated
  by the `508,352 B` float32 FX/FDN/WSOLA pool). The unpacked `build/celluloid86.raw`
  (`109,664 B`) starts in `0.28 ms` with **`632 KB` live `VmRSS`**.

### Verification at a glance

- `make check` (`tests/run_checks.sh`): **45/45 checks pass** on `build/celluloid86` (`40,838 B`),
  including CLI basics, `verify_presets.py` (4,096/4,096 unique names/descriptions/em-dashes),
  `quality_lab.py` (`--selftest` **28/28**, 17-cue batch **17/17**, pitch guards `+1.42 c` / `+1.53 c`,
  render determinism), 3 distinct BMP screenshots, and the 27-step **Xvfb + xdotool** X11 smoke test
  (`13,824 B` mock `aplay` PCM streaming + clean `Escape` exit).
- `python3 tools/gen_presets.py --check`: **PASS** (`163,840 / 163,840` ASM↔Python byte parity,
  **116 guards**, verbatim text parity).
- `python3 tools/quality_lab.py --hyperrealism-suite --strict --bin build/celluloid86.raw --jobs 4`:
  **41/41 PASS, 0 target misses (`rc=0`)** + `--reverb-probe` **3/3 PASS**.
- Exhaustive fuzz battery: **428/428 pass** across 16×16 feel×texture matrix, chords/strums,
  ±100 macros, MIDI 12..120, 16-note poly CLI, 20-note white-box voice-stealing with direct float
  `mix_buf` NaN/Inf inspection, 12 s reverb tails (`<= −94.39 dBFS`), and packed spot-checks
  (`0` clips, `0` NaN/Inf, worst 4× TP `−1.462 dBTP`, `last_abs == 0` on `428/428`).

See [docs/TESTING.md](docs/TESTING.md) for the complete verification matrix and delta tables.

---

## Quick start

### Requirements

- Linux **x86-64** CPU with **AVX2 + FMA + F16C** (Intel Haswell 2013+ / AMD Excavator 2015+; **0 AVX-512 / EVEX instructions**).
- Build tools: GNU `as`, GNU `ld` (binutils), `gcc` (build-time compressor only), `make`,
  and Python 3 (standard library only, build-time ELF packer).
- **Runtime dependencies: none.** `build/celluloid86` and `build/celluloid86.raw` are
  self-contained static pure-assembly executables with zero libc or shared libraries.
- Any local X11 display for the UI (`DISPLAY=:0`, Xvfb, Xephyr, …), 24-bit TrueColor.
- For live sound: `aplay` (alsa-utils) or `pacat` (pulseaudio-utils, also for PipeWire).

### Build and launch

```bash
git clone https://github.com/shahroodazerov-stack/Assembly-Dsp.git
cd Assembly-Dsp
make install
```

This puts Celluloid 86 in your applications menu, the command in `~/.local/bin/celluloid86`
and the plugin in `~/.clap/`. `make uninstall` removes them. To try it without installing,
run `make run`. The packed `build/celluloid86` also works, but unpacks for about 5 seconds
before its window opens.

`make` builds both the 39.9 KiB packed binary (`build/celluloid86`) and the 107.1 KiB
unpacked binary (`build/celluloid86.raw`).

```bash
make check        # full QA harness (45 checks: CLI, audio, presets, UI, X11 smoke)
make raw          # build only the unpacked 107.1 KiB static ELF (instant startup)
make render       # render an 8 s preview cue to build/preview.wav
make docs-assets  # regenerate docs screenshots + demo audio (optional)
```

### Use it in a music program

`make` also builds `build/celluloid86.clap`, a CLAP instrument plugin for Linux music
programs that support CLAP, with the same window. `make install` copies it to `~/.clap/`. Then rescan plugins there.

### Live UI controls

| Input | Action |
|---|---|
| <kbd>←</kbd> / <kbd>→</kbd> | Previous / next cue inside the current feel |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous / next feel (wraps 16 feels) |
| <kbd>Space</kbd> / <kbd>Return</kbd> | Toggle audition of the selected cue |
| <kbd>Z</kbd> / <kbd>X</kbd> | Keyboard octave down / up (2–6) |
| <kbd>B</kbd> or a cue's star | Mark / unmark a favourite (`~/.celluloid86.fav`). The star button beside the search box lists all favourites |
| <kbd>M</kbd> or `Similar` | List the 64 cues whose sound settings are closest to the selected cue, nearest first |
| <kbd>L</kbd> or `+ Second sound` | Add a second sound, on all keys or below a split point |
| <kbd>Tab</kbd> or `Drums` | Play the drum kit instead of the cue |
| <kbd>V</kbd> | Cycle feel-matched chord voicing (`Note`, `5th`, `Triad`, `Open`) |
| <kbd>R</kbd> | Reset all live Timbre DNA macro tweaks |
| <kbd>Shift</kbd> (hold) | Sustain pedal: released notes keep ringing until you let go |
| <kbd>C</kbd> or click `Rec` | Start / stop recording what you play to `./celluloid86-take-NNN.wav` (never overwrites a take) |
| <kbd>I</kbd> or `Save idea` | Save the last phrase you played as `./celluloid86-idea-NNN.mid`, even if you were not recording |
| <kbd>,</kbd> or `+ Loop` | Loop the phrase you play next, then add up to seven layers over it. <kbd>.</kbd> stops or starts the loop, <kbd>Backspace</kbd> removes the last layer |
| <kbd>F2</kbd>..<kbd>F9</kbd>, with <kbd>Shift</kbd> | Recall one of eight sounds; with Shift, save the current cue, voicing and DNA tweaks there (`~/.celluloid86`) |
| MIDI keyboard | Plugged-in USB/ALSA keyboards work with velocity, sustain pedal and mod wheel, and pads on channel 10 play a drum kit (see the manual) |
| <kbd>O</kbd> or `MIDI song` | Turn a MIDI song into a WAV with one cue, one sound per instrument, or your own sounds |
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
./build/celluloid86 --render score.wav --midi score.mid --preset 741   # a whole MIDI song
./build/celluloid86 --render score.wav --midi score.mid --preset 741 --parts auto   # each instrument gets its own sound, with a drum kit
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
src/dsp.s          16-voice AVX2+FMA v4 physical-modeling synth, 2x HIIR OS, ZDF OTA/SEM, ADAA1 (Chunk 0)
src/fx.s           48/24 kHz f32 FX: Solina/Dim-D, RE-201, WSOLA shimmer, 16-line FDN, master bus (Chunk 0)
src/presets.s      procedural 4,096-cue synthesizer + bijective name mapper (Chunk 0)
src/audio.s        live PCM pipe backend (aplay) with CLOEXEC handshake (Chunk 0)
src/ui.s           1280×800 studio console renderer + input dispatcher (Chunk 1, lazy)
src/font.s         compact vector stroke typography (59 glyphs, 408 B) (Chunk 1, lazy)
src/perform.s      live notes, sustain, MIDI input, WAV takes, sound slots (Chunk 1, lazy)
src/clap.s         CLAP instrument plugin (build/celluloid86.clap only)
src/clap_ui.s      the plugin's window
src/drums.s        General MIDI drum kit for song renders and live play (Chunk 1, lazy)
src/layer.s        Second sound with the cue, layered or split (Chunk 1, lazy)
src/idea.s         What was played, as a MIDI file: takes and the last phrase (Chunk 1, lazy)
src/loop.s         Looper: a repeating phrase with up to eight layers (Chunk 1, lazy)
src/metronome.s    Metronome, heard but never recorded; the looper closes on its bars (Chunk 1, lazy)
src/arp.s          Arpeggiator: held notes one after another, on the metronome's grid (Chunk 1, lazy)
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
  over `/tmp/.X11-unix/X<N>`; `src/audio.s` streams raw S16 stereo PCM to `aplay`, or `pacat` without it.

Deep dive: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

### How "pure assembly" is kept honest

- All runtime code and data live in 12 `.s` files and `include/celluloid.inc`
  (**14,075 lines total**). Every byte that executes inside `build/celluloid86` (including
  Stage-0 and Stage-1 unpackers) is hand-written GNU x86-64 assembly.
- `tools/pack_cm.c` and `tools/pack.py` are **build-time** compressor/packer utilities
  only; neither is linked into or executed by `build/celluloid86`.
- `tools/verify_presets.py`, `tools/quality_lab.py`, `tools/make_screenshots.py`, and
  `tools/make_demo_reel.py` are offline QA and documentation helpers.
- The only external program the instrument itself can invoke is the optional `aplay` or `pacat`
  live-output player. Offline WAV rendering and BMP screenshots need nothing at all.

---

## Documentation

| Document | What it covers |
|---|---|
| [docs/MANUAL.md](docs/MANUAL.md) | Build, controls, CLI reference, output formats, live-audio and display troubleshooting |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 2-stage W^X lazy unpacker, v4 physical-modeling DSP, 16-line FDN/WSOLA/mastering bus, memory budget |
| [docs/PRESETS.md](docs/PRESETS.md) | The 16 feels, 256 scenes × 256 textures, procedural 40-byte record, archetypes |
| [docs/TESTING.md](docs/TESTING.md) | QA harness, WAV analyzer, fuzz/X11/hyperrealism verification, BEFORE (v3) → AFTER (v4) scorecard |
| [LICENSE](LICENSE) | MIT for code and rendered audio |

---

## Scope and known limits

- CELLULOID 86 is a **Linux x86-64 (AVX2 + FMA + F16C)** instrument (zero EVEX /
  AVX-512). It is not a macOS/Windows binary, a VST/AU plug-in, or a sample library.
- The packed `build/celluloid86` (`40,838 B`) performs a one-time Stage-1
  StateMap-PAQ decode of Chunk 0 on startup (using a `23.6 MiB` temporary scratch arena
  that is immediately `munmap`'d before `main`, leaving `644 KB` steady-state CLI `VmRSS`).
  For zero-latency CLI batching, use `build/celluloid86.raw` (`109,664 B`, `0.28 ms`
  startup, `632 KB` live `VmRSS`).
- The X11 client supports **local unix-socket displays** (`:N`, `unix:N`), with
  the desktop's `MIT-MAGIC-COOKIE-1` password when it asks for one.
- Live speaker output relies on **`aplay`** or `pacat` (or `CELLULOID_APLAY`).

---

<div align="center">
<sub>CELLULOID 86 (v4 Engine) — 4,096 ways to score a scene, in 39.9 KiB of pure x86-64 assembly.</sub>
</div>

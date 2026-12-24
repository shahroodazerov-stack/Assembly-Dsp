# Testing and Verification

CELLULOID 86 is checked at four levels: binary/CLI behavior, library integrity,
audio analysis, and live X11 interaction. The harness lives in `tests/` and
`tools/` and uses only bash and Python 3's standard library.

## One-command run

```bash
make check
# equivalent to: ./tests/run_checks.sh
```

In an environment with `Xvfb` and `xdotool` on `PATH`, the script builds the
binary, runs all checks, and exits 0 on success: **`SUMMARY  PASS=45  FAIL=0`**
(`RESULT ALL CHECKS PASSED`). On a headless machine without Xvfb, the X11 stage
prints `SKIP` and `./tests/run_checks.sh --no-x11` exits 0 with 44 passing
checks.

### Custom Xvfb / xdotool locations

`tests/x11_smoke.sh` accepts environment overrides:

| Variable | Default | Purpose |
|---|---|---|
| `BIN` | `build/celluloid86` | Binary under test |
| `XVFB_BIN` | `Xvfb` | Xvfb executable |
| `XDOTOOL_BIN` | `xdotool` | xdotool executable |
| `XVFB_LD_LIBRARY_PATH` | – | `LD_LIBRARY_PATH` for Xvfb/xdotool only |
| `XKB_DIR` | – | Optional `-xkbdir` passed to Xvfb |
| `XVFB_DISPLAY` | `:97` (or free display) | Display number |
| `CLICK_COORDS` | candidate list | Comma/space list of `x,y` click candidates |
| `KEEP` | – | Keep temporary artifacts/logs |

`run_checks.sh` also accepts `--no-build`, `--no-x11`, and `--keep`.

## What the suite checks

### 1. Build and CLI basics

- `make` builds `build/celluloid86` (`40,838 B` / `39.9 KiB`) and
  `build/celluloid86.raw` (`109,664 B` / `107.1 KiB`) with zero libc and zero
  dynamic dependencies.
- `--version` exits 0 and prints `CELLULOID 86 v3` (ABI/CLI version line, running
  the v4 Physical & Acoustic Hyperrealism Engine).
- `--help` exits 0 and documents `--render`, `--list`, and the other modes.
- `--show 0` and `--show 4095` exit 0, print preset details, and differ.
- An unknown option exits cleanly with status 2 and a message on stderr.

### 2. Preset library validation

`tools/verify_presets.py` consumes `celluloid86 --list` (or `--list-file`) and
checks 4,096 sequential indices `0000..4095`, 16 feels × 256 contiguous blocks,
4,096 unique names (exact and case-insensitive), 4,096 unique descriptions, and
4,096 em-dash scene/texture splits. `tools/gen_presets.py --check` separately
verifies exact `163,840 / 163,840` byte parity between `src/presets.s` and the
Python generator plus **116 parameter guards** (including `src/preset_text.s`
verbatim corpus parity).

```bash
python3 tools/gen_presets.py --check
python3 tools/verify_presets.py --bin build/celluloid86
```

### 3. Benchmark

`--bench --preset 173 --seconds 2` (and `--seconds 4`) exits 0 and prints preset,
frames, wall time, realtime factor, and `maxrss` (`VmHWM` from `/proc/self/status`,
`getrusage` fallback).

### 4. Audio renders across all 16 feels

The harness renders 17 cues spanning every feel plus a second low-note cue,
validating each with `tools/verify_wav.py` and confirming unique SHA-256 sums.

| Preset | Note | Duration |
|---:|---:|---:|
| 0 | 60 | 3.0 s |
| 298 | 60 | 3.0 s |
| 589 | 55 | 3.2 s |
| 888 | 64 | 3.0 s |
| 1029 | 60 | 3.0 s |
| 1479 | 67 | 3.0 s |
| 1599 | 60 | 3.0 s |
| 1880 | 60 | 3.0 s |
| 2192 | 69 | 3.0 s |
| 2335 | 60 | 3.0 s |
| 2770 | 48 | 3.4 s |
| 2917 | 55 | 3.2 s |
| 3089 | 72 | 3.0 s |
| 3508 | 60 | 3.0 s |
| 3659 | 60 | 3.0 s |
| 4062 | 60 | 6.5 s |
| 2851 | 36 | 3.5 s |

### 5. Audio-quality guards (`tools/quality_lab.py`)

`tools/quality_lab.py` (stdlib-only) measures format integrity, loudness
(RMS, active RMS, **ITU-R BS.1770-4 K-weighted LUFS**), crest factor, **4× ITU-R
BS.1770-4 true peak (`dBTP`)**, stereo width/correlation, `<150 Hz` and `<80 Hz`
low-band correlation, Side/Mid ratio, short-term envelope, gate/local-zipper/96-frame
control-rate block-boundary (`blk96`) clicks, release slope, 7-band spectral
balance, spectral tilt, sub-octave-aware HNR (`hnrXsub`), high-note aliasing
foldback (`alias_exp` & `sub_f0` in `dBc`), pitch, and reverb-tail metrics
(`rt60_s`, 4-band `125/500/2k/8k Hz` Schroeder RT60, `decay_monotonicity`,
`tail_ac_peak`, `tail_ac_peak_hp300`, `tail_spec_p99_med_db`, `tail_ceps_z`,
ISO 3382-1 stereo `IACC_E / IACC_L / IACC_Lm`, and Abel-Huang echo density `NED`).

- `--selftest`: **28/28 PASS** (covers true-peak, inverted-bass, local & 96-frame
  control-rate zipper, naive-vs-bandlimited saw, comb-vs-diffuse tail, decay
  monotonicity, BS.1770-4 LUFS calibration, 4-band RT60 & HF damping, ISO 3382-1
  IACC, cepstral metallic ringing, sub-octave-aware HNR, sub-f0 aliasing, and
  Abel-Huang echo density).
- `--reverb-probe`: **3/3 PASS** across pure-FDN and full scoring-stage impulse probes.
- `--hyperrealism-suite --strict`: **41/41 PASS, 0 target misses (`rc=0`)** across
  5 sections (reverb IR quality, 14 high-note aliasing stress cues, 5-instrument
  velocity dynamic bloom, 8 low-end coherence & phase guards, 6 Arp click/zipper
  stress cues).
- Render determinism: presets `741`, `0`, `11`, `173`, `2192`, `2937`, `4095`
  render byte-identically on repeated runs (and packed == raw).
- Pitch guards: preset `0` C4 (`261.84 Hz, +1.42 c, conf 1.00`) and preset `2192`
  A4 (`440.39 Hz, +1.53 c, conf 1.00`) pass well within ±15 cents.
- 17-cue quality batch: **17/17 PASS** (`−1.46..−9.32 dBTP`, 0 clips).

### 6. WAV analyzer (`tools/verify_wav.py`)

Pure standard library, sharing helpers in `tools/wav_common.py`. Parses raw RIFF
chunks, enforces PCM / 48 kHz / 2 ch / 16-bit, and reports peak dBFS, **4× true
peak dBTP**, RMS dBFS, L/R RMS, DC offset, stereo & `<150 Hz` correlation,
Side/Mid dB, clipping count, `max_delta` / `max_step_db`, silence ratio, ZCR,
spectral centroid, and final-50 ms tail RMS + `last_abs` / `end_jump`. Supports
optional `--max-true-peak-db` and `--min-low-corr` gates while staying backwards
compatible with all existing flags.

```bash
python3 tools/verify_wav.py docs/audio/celluloid86-16-feels-reel.wav --json
```

### 7. UI screenshots

Three frames rendered with `--shot` (default preset `0`, preset `901` playing
note 72, preset `3000` audio-live) are verified as distinct 1280×800 32-bit
top-down BMPs (`4,096,054 B`), byte-identical between packed and raw binaries.

### 8. X11 smoke test (`tests/x11_smoke.sh`)

Verified under **Xvfb + xdotool** with `CELLULOID_APLAY=tests/mock_aplay.sh`:
**41/41 PASS** (song panel against the command line, favourites, similar sounds, audio during an export and a stalled display, cue search, sound filter, wheel, shortcut sheet, 1280×800 window map, `WM_NAME` state updates on `Right`/`Down`/
`a`/`x`/`z`/`Space`/click at `(640, 760)`, `13,824 B` PCM streamed to mock
`aplay`, clean `Escape` exit).

---

## v4 Hyperrealism Verification (BEFORE v3 → AFTER v4 Final)

Measured on the exact same Linux x86-64 host comparing the signed-off v3
baseline (`27,509 B`) against the signed-off v4 Physical & Acoustic Hyperrealism
release (`40,838 B` packed / `109,664 B` raw).

### Binary, W^X, ISA, ABI & Dependencies

| Check | Result |
|---|---|
| Packed ELF (`build/celluloid86`) | **`40,838 B`** (`39.9 KiB`: `ELF=176 S0=178 LDR=2494 C0=26596 C1=3633 C2=7761`), byte-reproducible |
| Unpacked ELF (`build/celluloid86.raw`) | **`109,664 B`** (`107.1 KiB`: `.text=64923 .rodata=13244 .chunk2.rodata=26366 .bss=532224`) |
| W^X, zero-libc & ISA purity | Packed: single `PT_LOAD (R E)` + `PT_GNU_STACK (RW)`; no `DYNAMIC`/`INTERP`; **0** EVEX / AVX-512 ops across all 15 targets |
| Chunk window & `uint16` bounds | `c0_t=59,024 / 65,536 B` (`6,512 B` spare), `C0 raw=70,648, bss=520,437` (`146/192` pages); `C1 raw=7,544, bss=11,776` (`5/192` pages); `W_TMP=78,192 / 98,304 B`; `C2=26,366`; `LDR=2,955` |
| Steady-state `VmRSS` / `VmData` | CLI Packed: **`644 KB` / `696 KB`** (`VmHWM 20,096 KB` transient PAQ arena); CLI Raw: **`632 KB` / `520 KB`**; GUI Xvfb: **`4,184` / `4,128 KB`** |
| CLI edge tests (incl. `>16` notes, `>8` macros, invalid flags) | **28/28 PASS** on both packed & raw (clean `rc=2` on invalid input, zero overflow) |
| Determinism (7 presets + 3 BMP shots) | **7/7 WAVs** (`0, 11, 173, 741, 2192, 2937, 4095`) + **3/3 BMPs** byte-identical (`packed#1 == packed#2 == raw`) |
| Exhaustive fuzz battery (428 cues: 16×16 matrix, chords/strums, ±100 macros, MIDI 12..120, 16-note CLI, 20-note white-box voice-steal float check, 12 s tails, packed spot-checks) | **428/428 PASS**, **0** clips, **0** NaN/Inf (incl. ~3.84M float `mix_buf` samples), worst 4× TP **`−1.462 dBTP`**, max `\|DC\| 0.00149`, `last_abs == 0` on **428/428**, **9/9** 12 s tails `<= −94.39 dBFS` |

### CPU Throughput (`--bench --seconds 4` & 4-Voice 10 s WAV)

| Binary | p0 (Piano) | p173 (Warm Bass) | p741 (Brass) | p2937 (Organ) | p4095 (Hit) | 4-voice 10 s WAV (`.raw`) |
|---|---:|---:|---:|---:|---:|---:|
| `build/celluloid86` (`40,838 B` packed) | **`47.62× RT`** (`84.0 ms`) | **`63.08× RT`** (`63.4 ms`) | **`58.71× RT`** (`68.1 ms`) | **`54.17× RT`** (`73.8 ms`; 120 s: `62.01×`) | **`57.83× RT`** (`69.2 ms`) | — |
| `build/celluloid86.raw` (`109,664 B` raw) | **`55.29× RT`** (`72.3 ms`) | **`59.67× RT`** (`67.0 ms`) | **`62.90× RT`** (`63.6 ms`) | **`54.03× RT`** (`74.0 ms`) | **`55.13× RT`** (`72.5 ms`) | **`25.8–37.3× RT`** (`268.2–387.7 ms`) |

One live voice consumes ~1.6–2.1 % of a single CPU core at 48 kHz realtime
(`>= 35× RT` performance guard cleared with > +50% headroom).

### Executive BEFORE (v3) → AFTER (v4 Final) Scorecard (284-Render Matrix + Strict Suite)

| Domain | Metric | BEFORE (v3) | AFTER (v4 Final) | Verdict |
|---|---|---:|---:|---|
| **Global Integrity (284 renders)** | Clips / Max 4× TP / Max `\|DC\|` | `0` / `−1.268 dBTP` / `0.00018` | **`0` / `−1.462 dBTP` / `0.000041`** | **PASS** |
| **Clicks & Zipper (284 renders)** | `locZip>0` / `gateD>1.5` / `blk96>1.10` | `0 / 0 / 0` (`max 1.097`) | **`0 / 0 / 0`** (`max b96 = 1.044`, `gateD = 1.126`) | **PASS** |
| **Low-End Coherence (`p2192`)** | C4 `lo<150` (`mono-fold`) / A4 `lo<150` | `+0.133` (`−2.56 dB`) / `+0.177` | **`+0.983` (`−0.04 dB`) / `+0.968`** | **`+0.850` gain** |
| **Low-End Coherence (31-Sweep / C2)** | 31-Sweep min/med / C2 min/med | `+0.133/+0.939` / `+0.919/+0.987` | **`+0.878/+0.983` / `+0.965/+1.000`** | **PASS** |
| **High-Note Aliasing (27 cues M84–108)** | Med `alias_exp` / M108 `alias_exp` / M108 `sub_f0` | `−41.93` / `−41.96` / `−22.38 dBc` | **`−59.21` / `−64.70` / `−35.13 dBc`** | **−17.3 to −22.7 dB** |
| **Velocity Dynamic Bloom (`v45→120`)** | 16-Tex mean / med `dOct` (5-acoustic med) | `+0.061` / `+0.036 oct` | **`+0.348` / `+0.221 oct`** (suite **`+0.883 oct`**) | **5.7×–6.1× gain** |
| **Tuning Accuracy (65 cues M36–84 + 31-Sweep)** | 65-cue med / max `\|c\|`; Sweep `>15 c` / `>8 c` | `1.51 c` / `8.74 c`; `2` / `3` | **`1.25 c` / `5.36 c`; `0` / `0`** | **0 tuning fails** |
| **Loudness Parity — 16-Tex C4 / Chord** | RMS spread / LUFS spread | `7.21 / 5.09 dB` (`7.20 / 4.43 LU`) | **`4.03 / 3.85 dB` (`3.94 / 4.31 LU`)** | **−3.18 / −1.24 dB** |
| **Loudness Parity — 16-Feels / 31-Sweep** | RMS spread / LUFS spread | `6.90 / 12.14 dB` (`7.19 / 13.32 LU`) | **`4.79 / 4.80 dB` (`5.37 / 5.27 LU`)** | **−7.34 dB sweep cut** |
| **Strings (`tex 1`) Symphonic Sheen** | C4 Centroid / Width / Bloom `dOct` / `lo<150` | `921 Hz` / `0.40` / `+0.047` / `+0.659` | **`666 Hz` / `0.21` / `+1.151` / `+0.951`** | **Balanced & lush** |
| **Strict Hyperrealism Suite** | `quality_lab.py --hyperrealism-suite --strict` | 13 target misses | **`41/41 PASS, 0 target misses (rc=0)`** | **100% green** |

### Strict Hyperrealism Suite & Reverb Probes (`tools/quality_lab.py`)

Measured directly on `build/celluloid86.raw` (`--reverb-probe` and `--hyperrealism-suite --strict --jobs 4`):

- **1) Reverb IR Probes (`3/3 PASS`):**
  - `pure_fdn_hit_2975`: `rt500 = 0.64 s` (`125/500/2k/8k = 0.69/0.64/0.57/0.53 s`, `8k/500 = 0.83`), `mono = 0.95`, `cepsZ = 4.4`, `IACC_Lm = 0.11`, `NED500 = 1.26`.
  - `pure_fdn_noise_2891`: `rt500 = 0.71 s` (`0.70/0.71/0.66/0.56 s`, `8k/500 = 0.78`), `mono = 1.00`, `ac = 0.20`, `cepsZ = 5.0`, `IACC_L = 0.22`, `NED500 = 1.16`.
  - `stage_noise_2891`: `rt500 = 0.91 s` (`1.05/0.91/0.85/0.70 s`, `8k/500 = 0.78`), `mono = 1.00`, `ac = 0.23`, `cepsZ = 4.7`, `IACC_L = 0.24`, `NED500 = 0.93`.
- **2) High-Note Aliasing Stress (14/14 PASS):** `alias_exp` med/max **`−64.5 / −35.0 dBc`**, `sub_f0` med/max **`−55.4 / −33.3 dBc`**, `0/14` misses.
- **3) Expressive Velocity Bloom (`vel 45→120`, 5/5 PASS):** Piano `+12.78 dB / +0.344 oct`, Strings `+13.06 dB / +1.222 oct`, Brass `+14.66 dB / +1.034 oct`, Harp `+12.91 dB / +0.242 oct`, Flute `+13.17 dB / +0.883 oct`; median **`+0.883 oct`**.
- **4) Low-End Coherence & Phase Guard (8/8 PASS):** `p2192` C4 `lo<150 = +0.983`, A4 `+0.968`; Piano `+0.988`, Strings `+0.953`, SubPulse `+1.000`, Brass `+0.974`, Choir `+0.920`, WarmBass `+1.000`.
- **5) Arp Pulse Click & Zipper Stress (6/6 PASS):** `gateD = 0.53..0.87`, `locZip = 0`, `blk96 = 0.658..1.000`.

---

## Documentation assets

`docs/screenshots/*.png` are produced by `tools/make_screenshots.py` from
`build/celluloid86 --shot` BMPs (reflecting the live v4 oscilloscope, meters,
and DNA):

- `awe-amber-aperture.png` — AWE / 0000 Amber Aperture
- `grief-winter-requiem.png` — GRIEF / 0741 Winter Requiem (OPEN, live scope, modified DNA)
- `fury-broken-pulse.png` — FURY / 2937 Broken Pulse (TRI, live audio, octave 3)
- `triumph-muted-aurora.png` — TRIUMPH / 3882 First Postcard (OPEN, live audio, octave 5, C5)

`docs/audio/*.wav` are regenerated by `tools/make_demo_reel.py` from the
signed-off `build/celluloid86` (`40,838 B`) and pass both `tools/verify_wav.py`
(**0 failures, 0 warnings, 0 clipped samples, 4× TP `<= −1.0 dBTP`**) and
`tools/quality_lab.py`:

| File | Length | Bytes | Peak dBFS | 4× TP dBTP | RMS dBFS | Corr / `<150 Hz` | Final 50 ms | `last_abs` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `celluloid86-16-feels-reel.wav` | **98.25 s** | `18,864,044` | `−3.09` | `−3.00` | `−20.25` | `+0.850` / `+0.990` | `−92.40 dBFS` | `1`* |
| `01-amber-aperture.wav` | **8.50 s** | `1,632,044` | `−1.51` | `−1.47` | `−23.82` | `+0.967` / `+0.988` | `−65.49 dBFS` | **`0`** |
| `02-winter-requiem.wav` | **9.00 s** | `1,728,044` | `−4.87` | `−4.79` | `−21.52` | `+0.898` / `+0.987` | `−69.06 dBFS` | **`0`** |
| `03-gilded-symphony.wav` | **10.00 s** | `1,920,044` | `−2.09` | `−2.09` | `−24.22` | `+0.859` / `+0.987` | `−67.74 dBFS` | **`0`** |

*\*`celluloid86-16-feels-reel.wav` is stitched and TPDF-dithered (±1 LSB) by `tools/make_demo_reel.py`; all three raw `build/celluloid86` renders terminate at exact digital silence (`last_abs = 0`, `end_jump = 0`).*

## Known verification limits

- **No physical audio device** exists in the build VM; live playback was
  verified end-to-end through the real fork/pipe/exec path into
  `tests/mock_aplay.sh`, and audio quality was verified digitally.
- **X11** was verified under **Xvfb + xdotool** (`make check`: `PASS=45 FAIL=0`,
  X11 smoke `PASS=27 FAIL=0`). Auth-cookie desktops remain untested.
- **No MIDI hardware, DAW host, or other OS** is supported by this release.
- The `maxrss` figure in `--bench` reads `VmHWM` from `/proc/self/status`
  (`20,096 kB` transient Stage-1 PAQ scratch arena on `build/celluloid86`,
  `munmap`'d pre-`main`, leaving `644 kB` steady-state CLI `VmRSS`).

## Reproducing

```bash
make clean && make
python3 tools/gen_presets.py --check
python3 tools/quality_lab.py --selftest
python3 tools/quality_lab.py --reverb-probe --bin build/celluloid86.raw
python3 tools/quality_lab.py --hyperrealism-suite --strict --bin build/celluloid86.raw --jobs 4
make shots
make demo-reel
./tests/run_checks.sh            # add --no-x11 on a machine without Xvfb
```

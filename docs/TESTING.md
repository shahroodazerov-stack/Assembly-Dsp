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

- `make` builds `build/celluloid86` (`27,509 B`) and `build/celluloid86.raw`
  (`70,960 B`) with zero libc and zero dynamic dependencies.
- `--version` exits 0 and prints `CELLULOID 86 v3`.
- `--help` exits 0 and documents `--render`, `--list`, and the other modes.
- `--show 0` and `--show 4095` exit 0, print preset details, and differ.
- An unknown option exits cleanly with status 2 and a message on stderr.

### 2. Preset library validation

`tools/verify_presets.py` consumes `celluloid86 --list` (or `--list-file`) and
checks 4,096 sequential indices `0000..4095`, 16 feels × 256 contiguous blocks,
4,096 unique names (exact and case-insensitive), 4,096 unique descriptions, and
4,096 em-dash scene/texture splits. `tools/gen_presets.py --check` separately
verifies exact `163,840 / 163,840` byte parity between `src/presets.s` and the
Python generator plus 91 parameter guards.

```bash
python3 tools/gen_presets.py --check
python3 tools/verify_presets.py --bin build/celluloid86
```

### 3. Benchmark

`--bench --preset 173 --seconds 4` exits 0 and prints preset, frames, wall
time, realtime factor, and `maxrss` (`VmHWM` from `/proc/self/status`,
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

`tools/quality_lab.py` (stdlib-only) measures format integrity, loudness, crest
factor, 4× ITU-R BS.1770-4 true peak (`dBTP`), stereo width/correlation,
`<150 Hz` low-band correlation, Side/Mid ratio, short-term envelope, gate/zipper
clicks, release slope, 6-band spectral balance, spectral tilt, HNR, high-note
aliasing foldback (`dBc`), pitch, and reverb-tail metrics (`rt60_s`,
`decay_monotonicity`, `tail_ac_peak`, `tail_spec_p99_med_db`, `tail_ceps_z`).

- `--selftest`: **20/20 PASS** (expanded from 14 with true-peak, inverted-bass,
  zipper-click, naive-vs-bandlimited saw, comb-vs-diffuse tail, and decay
  monotonicity checks).
- Render determinism: presets `741`, `0`, and `11` render byte-identically on
  repeated runs.
- Pitch guards: preset `0` C4 (`+2.7 c`) and preset `2192` A4 (`−2.4 c`) pass
  well within ±15 cents.
- 17-cue quality batch: **17/17 PASS** (`−3.27..−11.56 dBTP`, 0 clips).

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
top-down BMPs (`4,096,054 B`).

### 8. X11 smoke test (`tests/x11_smoke.sh`)

Verified under **Xvfb + xdotool** with `CELLULOID_APLAY=tests/mock_aplay.sh`:
**13/13 PASS** (1280×800 window map, `WM_NAME` state updates on `Right`/`Down`/
`a`/`x`/`z`/`Space`/click at `(640, 760)`, `17,920 B` PCM streamed to mock
`aplay`, clean `Escape` exit).

---

## v3.x Hyperrealism Verification (BEFORE → AFTER3)

Measured on the exact same machine comparing the pre-upgrade v3.0 baseline
(`22,120 B`) against the signed-off v3.x hyperrealism build (`27,509 B`,
`+5,389 B`).

### Binary, W^X, ABI & Dependencies

| Check | Result |
|---|---|
| Packed ELF (`build/celluloid86`) | **`27,509 B`** (`ELF=176 S0=178 LDR=2494 C0=13292 C1=3608 C2=7761`), byte-reproducible |
| Unpacked ELF (`build/celluloid86.raw`) | **`70,960 B`** (`.text=31150 .rodata=7304 .chunk2.rodata=26366 .bss=420000`) |
| W^X & zero-libc | Single `PT_LOAD (R E)` + `PT_GNU_STACK (RW)`, no dynamic section, **0** EVEX / AVX-512 ops |
| Chunk window bounds | `C0`: `raw=30948, bss=408213` (108/192 pages in `0xC0000`); `C1`: `raw=7544, bss=11776`; `C2`: `raw=26366`; `loader=2955` |
| Steady-state `VmRSS` / `VmData` | Packed: **`476 KB` / `736 KB`** (`maxrss 19,968 KB` transient PAQ arena); Raw: **`480 KB` / `412 KB`** |
| CLI edge tests (incl. `>16` notes, `gate=0&strum=0`) | **19/19 PASS** (clean `rc=2` on invalid input, zero overflow) |
| Determinism (`741`, `0`, `11`) | **3/3 byte-identical** |
| Fuzz battery (16 feels, 16 tex ×2, 8 eng × M12..120, chords, strums, macros ±100, 12 s tails) | **176/176 PASS**, 0 clips (max peak `−1.38 dBFS`), 0 NaN/Inf, max `|DC| 0.00004`, `last=0`, 12 s tails `−79.9..−98.7 dBFS` |

### CPU Throughput (`--bench --seconds 4`, uncontended)

| Build | p0 | p173 | p741 | p2937 | p4095 | 4-voice 10 s WAV (`.raw`) |
|---|---:|---:|---:|---:|---:|---:|
| BEFORE (`22,120 B`, 12 kHz int16 / 1× linear) | — | `693.12× RT` (`5.771 ms`) | — | — | — | — |
| AFTER3 (`27,509 B`, 2× HIIR OS / f32 FDN + master) | **`31.13× RT`** | **`22.01× RT`** (2 s: `30.36×`; `.raw` 4 s: `29.53×`) | **`39.18× RT`** | **`26.76× RT`** | **`29.81× RT`** | **`15.20× RT`** (`657.9 ms`) |

One live voice consumes ~2.5–4.5 % of a single CPU core at 48 kHz realtime.

### QA Lab Benchmark (48 renders, `tools/quality_lab.py`)

| Metric | Single (16 feels) | Chord+Strum (16 feels) | Stress Hi n84/n96 (n=10) | Stress Lo n36/n48 (n=5) |
|---|---:|---:|---:|---:|
| Peak dBFS (med/max) | −10.04/−1.11 → **−6.80/−3.82** | −1.34/−0.19 → **−2.79/−1.44** | −8.44/−1.87 → **−6.64/−2.52** | −10.15/−5.61 → **−6.18/−2.88** |
| True Peak dBTP (med/max) | −9.82/−1.09 → **−6.76/−3.53** | −1.29/+0.43 → **−2.74/−1.34** | −8.18/−1.58 → **−6.36/−2.30** | −10.13/−5.20 → **−6.05/−2.81** |
| RMS spread dB | 10.09 → 10.72 | 6.72 → 7.76 | 8.32 → 8.59 | 5.94 → 7.41 |
| Max `\|Δx\|` (med/max) | 0.07/0.62 → **0.09/0.31** | 0.25/0.90 → **0.09/0.37** | 0.23/0.60 → **0.24/0.36** | 0.02/0.55 → 0.14/0.32 |
| Stereo corr (min/med/max) | 0.0/0.8/1.0 → **0.6/0.8/0.9** | 0.0/0.8/0.9 → **0.6/0.8/0.9** | 0.7/0.8/0.9 → 0.5/0.7/0.7 | 0.7/0.7/0.9 → 0.9/0.9/1.0 |
| Low corr `<150 Hz` (min/med) | 0.412/0.833 → **0.647/0.918** | 0.526/0.863 → **0.814/0.948** | 0.661/0.803 → 0.571/0.740 | 0.719/0.798 → **0.943/0.997** |
| `\|Pitch err\|` c (med/max) | 1.80/17.58 → **1.67**/20.30 | — | 7.63/18.54 → **2.50/8.32** | 5.27/17.19 → **1.72/9.06** |
| Alias dBc (med/max) | −62.6/−39.9 → **−94.0/−51.4** | — | −43.9/−21.0 → −43.9/−20.1 | — |
| RT60 s (med/max) | 2.69/14.52 → **3.39/5.25** | 2.79/5.76 → **3.29/6.06** | 2.58/3.17 → 2.47/3.11 | 2.65/3.39 → 2.53/3.14 |
| Decay monotonicity (min/med) | 0.815/0.913 → **0.831/0.968** | 0.834/0.977 → **0.891/0.988** | 0.608/0.755 → **0.697/0.784** | 1.000/1.000 → 0.964/1.000 |
| Tail cepstral z (med/max) | 23.09/34.73 → **13.09/24.7** | 14.34/30.40 → **10.28/24.6** | 16.03/24.47 → **8.20/11.7** | 19.82/38.17 → **6.03/17.6** |
| Tail p99/med dB (med/max) | 41.6/57.1 → **39.1/53.6** | 39.6/65.3 → **38.6/58.8** | 39.0/52.2 → **38.3/43.4** | 30.7/36.8 → **24.9/38.8** |

### Independent Spectral Verifier (115 renders + pure `T11` reverb IR)

- **High-note aliasing (22/22 `< −49 dBc`):** mean **`−114.88 → −133.43 dBc`** (`−18.55 dB`); worst of all 22 = **`−49.11 dBc`** (`A_chr_96`: `−14.36 → −49.11`, `A_brs_108`: `−16.76 → −55.56`, `A_str_108`: `−33.11 → −55.80`, `A_fmb_108`: `−23.05 → −63.7 dBc`).
- **True peak / clips (115/115 PASS):** max chord TP **`+0.24 → −1.42 dBTP`** (max all stress `−1.23 dBTP`), **`0` clips**, `last_samp = −300.0 dBFS`.
- **Low-band `<150 Hz` correlation (115/115 PASS):** chord mean **`0.84 → 0.97`** (all 16 chords `0.92..0.99`; `S_max_res_drv` `0.70 → 0.91`).
- **Loudness balance:** 16-texture LUFS spread **`11.32 → 6.35 LU`** (`−19.80..−13.45`, `std 1.50 LU`); 16-feel chords `−18.00..−9.71 LUFS` (`std 1.86 LU`).
- **Reverb IR (`T11`, pure wet):** `decay_mono` **`0.750 → 0.983`**, `p2m` **`21.35 → 17.15 dB`**, `RT60` **`15.5 s` flat → `4.34 / 5.58 / 5.38 / 3.94 s`** (125/500/2k/8k Hz), `End50` **`−88.69 dBFS`**.
- **Tuning:** mean `|cents_fft|` **`3.55 → 1.64 c`** (`U_sub ±0.17 c`, `U_pno +0.41..+2.23 c`, `U_org −0.72..+1.24 c`, `U_saw −0.95..+3.72 c`).
- **Clicks & motion:** note-off `d2` mean **`−20.74 → −36.62 dBFS`** (`−15.88 dB`); `SUSPENSE_2027` screech cured (`5635 → 1478 Hz`, `Air 1.9%`); sustain motion `Cstd%` `5.4%..42.9%`.

---

## Documentation assets

`docs/screenshots/*.png` are produced by `tools/make_screenshots.py` from
`celluloid86 --shot` BMPs:

- `awe-amber-aperture.png` — AWE / 0000 Amber Aperture
- `grief-winter-requiem.png` — GRIEF / 0741 Winter Requiem (OPEN, live scope, modified DNA)
- `fury-broken-pulse.png` — FURY / 2937 Broken Pulse (TRI, live audio, octave 3)
- `triumph-muted-aurora.png` — TRIUMPH / 3882 First Postcard (OPEN, live audio, octave 5, C5)

`docs/audio/*.wav` are regenerated by `tools/make_demo_reel.py` from the
signed-off `build/celluloid86` (`27,509 B`) and pass `tools/verify_wav.py` with
0 failures, 0 warnings, and 0 clipped samples:

| File | Length | Bytes | Peak dBFS | 4× TP dBTP | RMS dBFS | Corr / `<150 Hz` | Final 50 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| `celluloid86-16-feels-reel.wav` | **98.25 s** | `18,864,044` | `−3.86` | `−3.80` | `−20.21` | `+0.801` / `+0.944` | `−95.77 dBFS` |
| `01-amber-aperture.wav` | **8.50 s** | `1,632,044` | `−11.37` | `−11.35` | `−24.45` | `+0.824` / `+0.833` | `−60.94 dBFS` |
| `02-winter-requiem.wav` | **9.00 s** | `1,728,044` | `−11.07` | `−11.04` | `−23.47` | `+0.885` / `+0.974` | `−71.43 dBFS` |
| `03-gilded-symphony.wav` | **10.00 s** | `1,920,044` | `−6.70` | `−6.25` | `−23.68` | `+0.841` / `+0.946` | `−70.87 dBFS` |

## Known verification limits

- **No physical audio device** exists in the build VM; live playback was
  verified end-to-end through the real fork/pipe/exec path into
  `tests/mock_aplay.sh`, and audio quality was verified digitally.
- **X11** was verified under **Xvfb + xdotool** (`make check`: `PASS=45 FAIL=0`,
  X11 smoke `PASS=13 FAIL=0`). Auth-cookie desktops remain untested.
- **No MIDI hardware, DAW host, or other OS** is supported by this release.
- The `maxrss` figure in `--bench` reads `VmHWM` from `/proc/self/status`
  (`19,968 kB` transient Stage-1 PAQ scratch arena on `build/celluloid86`,
  `munmap`'d pre-`main`, leaving `476 kB` steady-state `VmRSS`).

## Reproducing

```bash
make clean && make
python3 tools/gen_presets.py --check
python3 tools/quality_lab.py --selftest
python3 tools/quality_lab.py --sweep --duration 3.0
make shots
make demo-reel
./tests/run_checks.sh            # add --no-x11 on a machine without Xvfb
```

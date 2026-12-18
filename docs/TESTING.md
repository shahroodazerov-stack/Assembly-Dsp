# Testing and Verification

CELLULOID 86 is checked at four levels: binary/CLI behavior, library integrity,
audio analysis, and live X11 interaction. The harness lives in `tests/` and
`tools/` and uses only bash and Python 3's standard library.

## One-command run

```bash
make check
# equivalent to: ./tests/run_checks.sh
```

In an environment with normal `Xvfb` and `xdotool` on `PATH`, the script builds
the binary, runs all checks, and exits 0 on success. On a headless machine
without Xvfb, the X11 stage prints `SKIP` and the suite still exits 0; that is
the case in the build sandbox, where `./tests/run_checks.sh --no-x11` reports
`SUMMARY  PASS=44  FAIL=0`. With Xvfb + xdotool the 13-step X11 smoke test
adds one more passing check.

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

Example for a self-contained tool root:

```bash
BIN=build/celluloid86 \
XVFB_BIN=/tmp/x/Xvfb \
XDOTOOL_BIN=/tmp/xroot/usr/bin/xdotool \
XVFB_LD_LIBRARY_PATH=/tmp/xroot/usr/lib/x86_64-linux-gnu:/tmp/xroot/lib/x86_64-linux-gnu \
XKB_DIR=/tmp/xroot/usr/share/X11/xkb \
tests/run_checks.sh
```

`run_checks.sh` also accepts `--no-build`, `--no-x11`, and `--keep`.

## What the suite checks

### 1. Build and CLI basics

- `make` builds `build/celluloid86` with only `as` and `ld`.
- `--version` exits 0 and prints version, preset count, and `CELLULOID 86`.
- `--help` exits 0 and documents `--render`, `--list`, and the other modes.
- `--show 0` and `--show 4095` exit 0, print preset details, and differ.
- An unknown option exits cleanly with status 2 and a message on stderr.

### 2. Preset library validation

`tools/verify_presets.py` consumes `celluloid86 --list` (or a saved list file
with `--list-file`) and checks:

- exactly 4,096 sequential cue indices `0000..4095`;
- 16 feels in order, 256 cues each, contiguous feel blocks;
- 4,096 unique preset names (exact and case-insensitive);
- 4,096 unique descriptions;
- every description contains the em-dash scene/texture split;
- line structure is well formed.

```bash
./build/celluloid86 --list > /tmp/list.txt
python3 tools/verify_presets.py --list-file /tmp/list.txt
# or directly:
python3 tools/verify_presets.py --bin build/celluloid86
```

Expected summary: `PASS presets: 4096 cues, 16 feels x 256, 4096 unique names,
4096 unique descriptions, 4096/4096 scene/texture splits`.

### 3. Benchmark

`--bench --preset 173 --seconds 2` must exit 0 and print title, preset, frames,
wall time, realtime factor, and `maxrss`. The memory figure is `VmHWM` from
`/proc/self/status` (getrusage fallback).

### 4. Audio renders across all 16 feels

The harness renders 17 cues spanning every feel and a second cue in one feel,
with different notes and durations:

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

Preset 4062 is the slowest bloomer (TRIUMPH drone); it gets 6.5 s so its tail
decays below the −24 dBFS final-50 ms guard. Each file is checked by
`tools/verify_wav.py` and all outputs must be unique by SHA-256.

### 5. Audio-quality guards (`tools/quality_lab.py`)

The harness also runs a quality stage built on `tools/quality_lab.py` (a
standard-library analyzer for format integrity, loudness, crest factor,
stereo width/correlation, mono fold, short-term envelope, gate clicks, release
slope, spectrum/centroid, harmonicity and pitch; `--sweep` defaults to a
gate-delta hard limit of 2.5):

- `--selftest`: 14 synthetic checks (pitch, click, gate-click, clipping,
  silence, format, etc.) must pass;
- render determinism: preset 741 is rendered twice and the WAVs must be
  byte-identical;
- pitch guards: preset 0 at C4 (note 60) and preset 2192 at A4 (note 69) must
  measure within ±15 cents of the note;
- 17-cue quality batch: the 17 rendered cues from section 4 are analyzed and
  must have no failures (silence, clipping, gate clicks, DC, loud tail, format
  issues, etc.).

Measured on the build sandbox: selftest `PASS=14 FAIL=0`, determinism PASS,
preset 0 C4 +1.07 cents, preset 2192 A4 +1.01 cents, batch `files=17 pass=17
fail=0`. The full suite summary with X11 skipped is `PASS=44 FAIL=0`.

### 6. WAV analyzer (`tools/verify_wav.py`)

Pure standard library. `tools/verify_wav.py` and `tools/quality_lab.py` import
shared WAV helpers from `tools/wav_common.py` (`read_raw_chunks`,
`read_wave_frames`, `decode_pcm16`, `wav_format_issues`, `load_wav`, `db`).
`verify_wav.py` validates raw RIFF chunks with `read_raw_chunks`;
`quality_lab.py` loads samples with `load_wav`. For each WAV, `verify_wav.py`:

- parses raw RIFF chunks to verify declared sizes against actual bytes;
- requires PCM, 48,000 Hz, 2 channels, 16-bit;
- checks duration ≥ `--min-seconds` (default 0.05);
- computes peak dBFS, RMS dBFS, L/R RMS, DC offset, stereo correlation,
  clipping count (`|s| ≥ 32767`), silence ratio, ZCR, spectral centroid (FFT
  subset), and final-50 ms RMS + last-sample jump;
- fails on wrong format, silence, clipping > 240 samples, peak above −0.05 dBFS,
  RMS below −50 dBFS, too-short files, or a loud truncated tail unless
  `--allow-loud-tail` is passed.

```bash
python3 tools/verify_wav.py build/preview.wav --min-seconds 6
python3 tools/verify_wav.py docs/audio/celluloid86-16-feels-reel.wav --json
```

### 7. UI screenshots

Three frames are rendered with `--shot`:

- default (preset 0),
- preset 901, playing, note 72,
- preset 3000, audio-live indicator.

The harness verifies each BMP is 1280×800, 32-bit, top-down
(`height == -800`), 4,096,054 bytes, non-blank, and that the three frames
differ. Screenshot rendering is checked independently of X11; band-order
determinism (0→49 vs 49→0) was also verified during UI development.

### 8. X11 smoke test (`tests/x11_smoke.sh`)

Starts Xvfb, launches the real binary with `CELLULOID_APLAY=tests/mock_aplay.sh`
and `MOCK_APLAY_OUT=<file>`, then uses xdotool to verify:

1. Xvfb is ready on the test display;
2. a window maps and its geometry is 1280×800;
3. initial `WM_NAME` contains `CELLULOID 86`, `cue=0`, `playing=0`, `note=60`,
   `octave=4`, `audio=0`;
4. `Right` moves to `cue=1`;
5. `Down` moves to the next feel `cue=256`;
6. pressing `a` sets `playing=1`, `note=60`, `audio=1` (mock backend attached);
7. `x` changes the octave/note to `octave=5`, `note=72`;
8. `z` returns to `octave=4`, `note=60`;
9. the mock aplay receives PCM bytes (observed 16,384+ bytes within the first
   second while audio flows);
10. `Space` toggles playing off and the release tail drains;
11. a mouse click at `(640, 760)` (a piano key) changes state
    (`playing=1`, `note=64`);
12. `Escape` makes the app exit cleanly;
13. summary reports 13 PASS, 0 FAIL.

The mock player (`tests/mock_aplay.sh`) consumes raw PCM on stdin in 4 KB chunks,
appends it to `$MOCK_APLAY_OUT`, and exits on EOF. It is used only because CI
and the build VM have no ALSA device.

## Deeper verification performed for this release

These checks complement the repeatable harness and were run in the build VM:

### Full-library DSP sweep

Every preset was rendered through the shipped CLI with
`--render --preset N --note 60 --velocity 110 --duration 1.5 --gate-ms 1050`
(four workers in parallel, 224.1 s total), then measured for peak, clipping and
RMS.

- **4,096 / 4,096** presets rendered; **0 silent, 0 samples at ±32767**.
- RMS: min −28.76, p5 −22.68, median −18.24, p95 −13.82, max −10.86 dBFS.
- Peak: min −19.51, median −6.17, max −0.54 dBFS (hottest: preset 1059 at
  −0.54 dBFS; quietest: preset 2680 at −19.51 dBFS peak / −28.76 dBFS RMS).
- Feel medians: −19.69 to −17.16 dBFS across the 16 feels.
- Texture medians: −22.37 to −14.85 dBFS across the 16 archetypes.

"Silent" means peak amplitude below 3 LSB; "clipped" means any sample at
±32767.

### Quality-lab sweep, chords and edge cases

`python3 tools/quality_lab.py --sweep` (31 cues, all 16 feels): **31/31 pass**
(0 failures). Aggregate:

| Metric | Min | Median | Max |
|---|---:|---:|---:|
| Peak | −14.20 dBFS | −7.04 dBFS | −1.01 dBFS |
| RMS | −22.94 dBFS | −19.88 dBFS | −14.80 dBFS |
| Crest | 7.18 dB | 12.28 dB | 18.15 dB |
| Spectral centroid | 137.7 Hz | 412.2 Hz | 1902.8 Hz |
| Stereo width | 0.02 | 0.38 | 1.07 |
| L/R correlation | −0.07 | +0.62 | +0.98 |
| Gate delta ratio | 0.54 | 0.97 | 2.30 |
| Release slope | −58.37 dB/s | −22.55 dB/s | −0.56 dB/s |
| Inharmonic content | −43.69 dB | −19.45 dB | −8.04 dB |

Preset 3308 (`Velvet Reverie`, Arp Pulse) has gate-delta 2.30 from its rhythmic
gate pulse (still below the 2.5 hard limit). 16-note chords (4 s, `--notes`,
notes 36..83) on presets 0, 2937, 4095, and 1578 all pass cleanly with 0
samples at ±32767: peaks −0.39, −0.46, −0.34, −0.42 dBFS; RMS −11.16, −12.26,
−12.59, −11.86 dBFS. Voicing and live-macro renders on preset 0 also pass with
0 clips (single −2.60 dBFS, open −0.71 dBFS, macros −1.45 dBFS).

### Polyphony and speed

Uncontended `--bench --preset N --seconds 3` (single voice) and 5 s 16-note
chord renders (notes 36..83, wall time including WAV write):

| Voices | Presets tested | Speed | Max RSS |
|---:|---|---:|---:|
| 1 | 0, 173, 741, 2937, 4062 | **30.16–33.79× realtime** | 548–616 kB |
| 16 | 0, 2937, 4095 | **7.50–8.90× realtime** | — |

At realtime, one voice uses roughly **3 %** of one CPU core and 16 voices use
roughly **11–13 %**. The v2.0 stereo shimmer, stereo air shelf, doubled dynamic
ping-pong delay, dynamic pre-delay, moving stereo vowel formants, breath-jet
chiff, and live scope telemetry explain the increased CPU cost relative to v1.0.

### Memory

- `size -A`: `.text` 51,429 B; `.rodata` 385,968 B; `.data` 328 B; `.bss`
  668,728 B.
- ELF file: **444,064 bytes**.
- `--bench` (VmHWM, uncontended): **548–616 KB**.

### Documentation assets

`docs/screenshots/*.png` are produced by `tools/make_screenshots.py` from
`celluloid86 --shot` BMPs (with real DSP pre-render for live dual-trace scope
and calibrated L/R peak LEDs):

- `awe-amber-aperture.png` (255,023 B) — AWE / 0000 Amber Aperture
- `grief-winter-requiem.png` (259,550 B) — GRIEF / 0741 Winter Requiem (OPEN, live scope, modified DNA)
- `fury-broken-pulse.png` (258,064 B) — FURY / 2937 Broken Pulse (TRI, live audio, octave 3)
- `triumph-muted-aurora.png` (261,251 B) — TRIUMPH / 3882 Muted Aurora (OPEN, live audio, octave 5, C5)

All four screenshots were opened and visually inspected.

`docs/audio/*.wav` are produced by `tools/make_demo_reel.py` and pass
`tools/verify_wav.py`:

- `celluloid86-16-feels-reel.wav`: 86.75 s, 16,656,044 B, peak −6.27 dBFS,
  RMS −20.84 dBFS, correlation +0.634, 0 clipped, tail −999.0 dBFS.
- `01-amber-aperture.wav`: 8.00 s, 1,536,044 B, peak −2.60 dBFS, RMS −17.91 dBFS, corr +0.843, tail −61.5 dBFS.
- `02-winter-requiem.wav`: 8.50 s, 1,632,044 B, peak −9.68 dBFS, RMS −22.65 dBFS, corr +0.735, tail −75.9 dBFS.
- `03-gilded-symphony.wav`: 9.00 s, 1,728,044 B, peak −2.38 dBFS, RMS −21.64 dBFS, corr +0.403, tail −56.7 dBFS.

## Known verification limits

- **No physical audio device** exists in the build VM. Live playback was
  verified end-to-end through the real fork/pipe/exec path into a mock `aplay`
  process (`tests/mock_aplay.sh`), and audio quality was verified digitally.
- **X11** was verified under **Xvfb + xdotool** (`make check`: `PASS=45 FAIL=0`,
  X11 smoke `PASS=13 FAIL=0`), plus a separate Xvfb check covering knob drag,
  voicing pill click, texture filter key `]`, macro reset key `r`, and
  `EXPORT WAV` (`celluloid86-0000.wav`, 48 kHz stereo 6.00 s). Auth-cookie
  desktops and non-Xvfb compositors remain untested.
- **No MIDI hardware, DAW host, or other OS** was tested; none is supported by
  this release.
- The `maxrss` figure in `--bench` comes from `/proc/self/status` `VmHWM`
  because the build VM's kernel inflates `getrusage(ru_maxrss)` for tiny static
  processes (a 16 KB-RSS test binary reported 1.9 MB). Fallback behavior uses
  `ru_maxrss` on systems without `/proc`.
- `make docs-assets` uses only Python 3's standard library (the BMP→PNG
  encoder is built in); it is documentation tooling, not a runtime or build
  dependency.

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

Expected final lines: quality sweep `SWEEP  presets=31 analyzed=31 failures=0`;
suite `RESULT   ALL CHECKS PASSED`.

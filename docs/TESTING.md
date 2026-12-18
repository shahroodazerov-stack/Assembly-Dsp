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
(two workers in parallel, 39 s total), then measured for peak, clipping and
RMS.

- **4,096 / 4,096** presets rendered; **0 silent, 0 samples at ±32767**.
- RMS: min −23.94, p5 −22.09, median −18.09, p95 −12.83, max −10.62 dBFS.
  No preset falls below −48 dBFS; the old quiet outliers (down to −44.4 dBFS)
  are gone.
- Peak: min −14.87, median −5.94, max −0.50 dBFS (hottest: preset 1059 at
  −0.50 dBFS, still 0.50 dB below full scale).
- Feel medians: −18.9 to −17.4 dBFS across the 16 feels.
- Texture medians: −21.8 dBFS (warm bass) to −13.5 dBFS (glass bells).

"Silent" means peak amplitude below 3 LSB; "clipped" means any sample at
±32767. The limiter and soft-knee clipper keep even the hottest hybrid hits
and 16-voice chords below full scale.

### Quality-lab sweep, chords and edge cases

`python3 tools/quality_lab.py --sweep --duration 3.0` renders 31 cues (one
or two per feel, all 16 feels covered, including DREAD 0373 and MIRTH 3328)
and analyzes each with the full metric set. The sweep hard-fails analyzer
failures plus a gate-delta ratio above 2.5 by default: **31/31 pass**
(0 failures). Aggregate:

| Metric | Min | Median | Max |
|---|---:|---:|---:|
| Peak | −14.06 dBFS | −6.36 dBFS | −0.75 dBFS |
| RMS | −23.87 dBFS | −18.56 dBFS | −14.49 dBFS |
| Crest | 9.11 dB | 11.94 dB | 18.05 dB |
| Spectral centroid | 152.6 Hz | 418.0 Hz | 1535.0 Hz |
| Stereo width | 0.03 | 0.50 | 0.85 |
| L/R correlation | 0.15 | 0.50 | 0.97 |
| Gate delta ratio | 0.54 | 0.93 | 1.21 |
| Release slope | −38.42 dB/s | −19.12 dB/s | +2.63 dB/s |
| Inharmonic content | −42.91 dB | −17.73 dB | −5.47 dB |

The widest cue (preset 1290) has correlation 0.15 but folds to mono with only
−2.42 dB loss, so mono compatibility is preserved. Chord renders (8 s,
`--notes`, velocity 110, 70 % gate) on presets 0, 2937 and 4095 (16 notes
each) and 1578 (9 notes) all pass `verify_wav.py`: peaks −0.38, −0.44, −0.39
and −0.48 dBFS, 0 samples at ±32767. The CLI rejects with status 2: invalid
chord syntax (`--notes 60,abc`), duplicate pitches (`--notes 60,60`),
out-of-range `--strum-ms 1001`, `--strum-ms` without `--notes`, and any chord
whose final onset + `--gate-ms` would not finish inside `--duration`. Valid
strummed chords (`--notes 60,64,67 --strum-ms 200 --gate-ms 1000 --duration 3`
and `--strum-ms 1000 --gate-ms 1000 --duration 5`) render and pass
`verify_wav.py` (peaks −0.74 and −0.90 dBFS, tails −44.2 and −52.3 dBFS).
Single-note edge renders (note 0 velocity 1, note 127 velocity 127, 0.05 s
duration) exit 0 with valid RIFF headers (their extreme quietness or short
truncated tails fall outside the default `verify_wav.py` thresholds).

### Polyphony and speed

`--bench --preset N --seconds 3` (single voice) and full CLI 16-note chord
renders (10 s, notes 36..84, wall time including WAV writing):

| Voices | Presets tested | Speed | Result |
|---:|---|---:|---|
| 1 | 0, 173, 741, 2937, 4062 | ≈ 75–110× realtime | clean, no clipping |
| 16 | 0, 777, 1413, 3072, 3880 | ≈ 16–24× realtime | clean, soft-limited |

Example bench (`--preset 173 --seconds 5`): wall 52.651 ms, 94.96× realtime,
maxrss 384 kB. At realtime, one voice uses roughly 1 % of one CPU core and
16 voices use about 4–6 % on the shared 2-vCPU test VM; speeds vary with VM
load. UI redraw CPU is not included in this figure. Cutoff modulation targets
are computed at control rate and linearly interpolated every sample; the added
voice features and stereo FX reduce single-voice speed by roughly 40 % (old
engine: 143–180× single, 20–28× 16-voice) in exchange for the realism upgrades.

### Memory

- `size -A`: `.text` 40,722 B; `.rodata` 340,572 B; `.data` 328 B; `.bss`
  496,680 B.
- ELF file: 386,384 bytes.
- `--bench` (VmHWM, presets 0, 173, 741, 2937, 4062): 384–456 KB.
- Live X11 UI RSS was not re-measured for this build because the sandbox has
  no Xvfb/xdotool (previous build: 468 KB idle, ≈670 KB auditioning).

### Documentation assets

`docs/screenshots/*.png` are produced by `tools/make_screenshots.py` from
`celluloid86 --shot` BMPs using its own standard-library BMP→PNG encoder (no
Pillow). `docs/audio/*.wav` are produced by `tools/make_demo_reel.py`: the
three feature cues are raw `--render` output (01: 8.00 s, peak −2.01 dBFS,
RMS −18.38 dBFS; 02: 8.50 s, peak −8.54 dBFS, RMS −22.58 dBFS; 03: 9.00 s,
peak −1.92 dBFS, RMS −19.77 dBFS); the 16-feel reel voices each cue as a chord
via `--notes` + `--strum-ms`, mixes in float with 0.55 s equal-power
crossfades, RMS-trims and safety-trims the final mix to −1 dBFS. Verified
result: 86.75 s, 16,656,044 bytes, peak −6.38 dBFS, RMS −20.82 dBFS,
correlation +0.50, 0 clipped samples, final 50 ms digital silence (−999 dBFS).
All four WAVs pass `tools/verify_wav.py` and `tools/quality_lab.py`. The four
README screenshots were regenerated from the final build (hero 166,465 B,
grief 164,124 B, fury 161,635 B, triumph 174,441 B); hero and grief were
opened and visually reviewed, fury and triumph were checked for size and
structure only.

## Known verification limits

- **No physical audio device** exists in the build VM. Live playback was
  verified end-to-end through the real fork/pipe/exec path into a mock `aplay`
  process, and all audio quality checks were done on offline WAVs with digital
  signal analysis. The realism changes in this revision were evaluated with
  offline digital analysis only; no listening test was possible here. On a
  real machine, install `alsa-utils` (`aplay`) and audition.
- **X11** could not be re-run for this build: the sandbox has no Xvfb or
  xdotool, so `tests/run_checks.sh --no-x11` skips the 13-step smoke test.
  `src/x11.s` is unchanged from the previous release, which was verified under
  Xvfb with xdotool. Auth-cookie desktops and non-Xvfb compositors remain
  untested; the client supports only unauthenticated local unix-socket
  displays.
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

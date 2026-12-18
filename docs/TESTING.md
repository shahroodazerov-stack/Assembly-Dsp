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
without Xvfb, the X11 stage prints `SKIP` and the suite still exits 0.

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

### 5. WAV analyzer (`tools/verify_wav.py`)

Pure standard library. For each WAV it:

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

### 6. UI screenshots

Three frames are rendered with `--shot`:

- default (preset 0),
- preset 901, playing, note 72,
- preset 3000, audio-live indicator.

The harness verifies each BMP is 1280×800, 32-bit, top-down
(`height == -800`), 4,096,054 bytes, non-blank, and that the three frames
differ. Screenshot rendering is checked independently of X11; band-order
determinism (0→49 vs 49→0) was also verified during UI development.

### 7. X11 smoke test (`tests/x11_smoke.sh`)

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
(in parallel), then measured for peak, clipping and RMS.

| Range | Presets | Silent | Clipped | Avg RMS | Quiet (< −48 dBFS RMS) |
|---|---:|---:|---:|---:|---:|
| 0–1023 | 1024 | 0 | 0 | −20.5 dBFS | 0 |
| 1024–2047 | 1024 | 0 | 0 | −19.7 dBFS | 0 |
| 2048–3071 | 1024 | 0 | 0 | −19.9 dBFS | 0 |
| 3072–4095 | 1024 | 0 | 0 | −19.9 dBFS | 0 |
| **All** | **4096** | **0** | **0** | **≈ −20.0 dBFS** | **0** |

"Silent" means peak amplitude below 3 LSB; "clipped" means any sample at
±32767. The added filter envelope, velocity brightness and generator tuning
remove the previous quiet outliers: RMS spans −44.4 to −8.4 dBFS with median
−18.3 dBFS and no preset below −48 dBFS.

### 80-cue audio-analysis sweep

Five cue positions per feel (80 files, 3.5 s each, varied notes) were rendered
through the CLI and analyzed with `verify_wav.py --json --allow-loud-tail`:
**80/80 passed**. Spreads:

| Metric | Min | Median | Max |
|---|---:|---:|---:|
| Peak | −18.30 dBFS | −7.30 dBFS | −2.58 dBFS |
| RMS | −41.42 dBFS | −17.86 dBFS | −10.09 dBFS |
| Tail RMS (50 ms) | −69.13 dBFS | −42.16 dBFS | −23.12 dBFS |

### Polyphony and speed

A temporary harness triggered chords (notes 48..78 step 2) against the
assembly engine and rendered 10 s per run:

| Voices | Presets tested | Speed | Result |
|---:|---|---:|---|
| 1 | 0, 173 (plus CLI `--bench` sweep) | ≈ 143–180× realtime | clean, no clipping |
| 16 | 0, 777, 1413, 3072, 3880 | ≈ 20–28× realtime | clean, soft-limited |

At realtime, one voice uses roughly 0.6–0.7 % of one CPU core and 16 voices use
about 4–5 % (up to ~5.0 % at 20×) on the test VM. UI redraw CPU is not included
in this figure. The filter/pitch modulation factors are refreshed every 16
samples (control rate), which keeps a single voice near the previous speed.

### Memory

- `size -A`: `.text` 35,792 B; `.rodata` 339,180 B; `.data` 344 B; `.bss`
  465,640 B.
- ELF file: 381,696 bytes.
- `--bench` (VmHWM): 352–420 KB.
- X11 UI under Xvfb, mock audio backend: 468 KB idle, ≈670 KB while auditioning
  (VmHWM via `/proc/<pid>/status`).

### Documentation assets

`docs/screenshots/*.png` are produced by `tools/make_screenshots.py` from
`celluloid86 --shot` BMPs. `docs/audio/*.wav` are produced by
`tools/make_demo_reel.py`: the three feature cues are raw `--render` output;
the 16-feel reel is RMS-trimmed (target −21 dBFS, peak ceiling 0.86) and
equal-power crossfaded at 0.55 s. Verified result: 77.25 s, 14,832,044 bytes,
peak −6.24 dBFS, RMS −21.02 dBFS, 0 clipped samples, final 50 ms RMS −106.2 dBFS.
The four README screenshots were regenerated from the same build after the
preset table changed (macro knobs and visualizer seed follow the new values).

## Known verification limits

- **No physical audio device** exists in the build VM. Live playback was
  verified end-to-end through the real fork/pipe/exec path into a mock `aplay`
  process, and all audio quality checks were done on offline WAVs with digital
  signal analysis. The author has not listened to the output on speakers in this
  environment. On a real machine, install `alsa-utils` (`aplay`) and audition.
- **X11** was verified under Xvfb with xdotool (pointer, keyboard, focus, window
  mapping, PutImage output via GetImage during development). Auth-cookie desktops
  and non-Xvfb compositors were not tested; the client intentionally supports
  only unauthenticated local unix-socket displays.
- **No MIDI hardware, DAW host, or other OS** was tested; none is supported by
  this release.
- The `maxrss` figure in `--bench` comes from `/proc/self/status` `VmHWM`
  because the build VM's kernel inflates `getrusage(ru_maxrss)` for tiny static
  processes (a 16 KB-RSS test binary reported 1.9 MB). Fallback behavior uses
  `ru_maxrss` on systems without `/proc`.
- `make docs-assets` needs Pillow for PNG conversion; this is documentation
  tooling, not a runtime or build dependency.

## Reproducing

```bash
make clean && make
python3 tools/gen_presets.py --check
make shots
make demo-reel
BIN=build/celluloid86 \
XVFB_BIN=/tmp/x/Xvfb \
XDOTOOL_BIN=/tmp/xroot/usr/bin/xdotool \
XVFB_LD_LIBRARY_PATH=/tmp/xroot/usr/lib/x86_64-linux-gnu:/tmp/xroot/lib/x86_64-linux-gnu \
XKB_DIR=/tmp/xroot/usr/share/X11/xkb \
tests/run_checks.sh
```

Expected final line: `RESULT   ALL CHECKS PASSED`.

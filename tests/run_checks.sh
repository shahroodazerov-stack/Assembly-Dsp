#!/usr/bin/env bash
# run_checks.sh — end-to-end check suite for CELLULOID 86.
#
# Usage:
#   tests/run_checks.sh [--no-build] [--no-x11] [--keep]
#
# Env:
#   BIN=build/celluloid86   binary under test
#   SKIP_X11=1              skip the X11 smoke stage
#   KEEP=1                  keep the temporary output directory
#
# The suite builds the binary, checks CLI commands, validates all 4096 preset
# listings, renders 17 WAVs across all 16 feels and inspects them, runs
# audio-quality guards (tools/quality_lab.py: analyzer selftest, render
# determinism, tuning/pitch accuracy, click-free note-off, tonal purity), renders
# 3 UI screenshots and checks their BMP headers, runs a benchmark, and runs the
# X11 smoke test when Xvfb/xdotool are available.  Exit 0 only if every stage
# passes.
#
# Quality thresholds can be overridden from the environment:
#   QLAB_MAX_GATE_CLICK=2.5  QLAB_MIN_RMS=-50  QLAB_PITCH_CENTS=15
#   QLAB_MIN_HARMONIC=0.80   QLAB_JOBS=4

set -u -o pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

DO_BUILD=1
DO_X11=1
KEEP="${KEEP:-0}"
BIN="${BIN:-build/celluloid86}"
[ "${SKIP_X11:-0}" = "1" ] && DO_X11=0

for arg in "$@"; do
    case "$arg" in
        --no-build) DO_BUILD=0 ;;
        --no-x11) DO_X11=0 ;;
        --keep) KEEP=1 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
    esac
done

OUT="$(mktemp -d "${TMPDIR:-/tmp}/celluloid_checks.XXXXXX")" || exit 1
cleanup() {
    if [ "$KEEP" = "1" ]; then
        echo "kept output: $OUT"
    else
        rm -rf "$OUT"
    fi
}
trap cleanup EXIT INT TERM

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$1"; }
section() { printf '\n== %s ==\n' "$1"; }
summary() {
    printf '\nSUMMARY  PASS=%d  FAIL=%d\n' "$PASS" "$FAIL"
    if [ "$FAIL" -eq 0 ]; then
        printf 'RESULT   ALL CHECKS PASSED\n'
    else
        printf 'RESULT   %d CHECK(S) FAILED\n' "$FAIL"
    fi
}

# ---------------------------------------------------------------------------
section "build"
if [ "$DO_BUILD" -eq 1 ]; then
    if make >"$OUT/build.log" 2>&1; then
        pass "make builds $BIN"
        tail -n 2 "$OUT/build.log" | sed 's/^/      /'
    else
        fail "make failed"
        sed -n '1,50p' "$OUT/build.log" | sed 's/^/      /'
        summary
        exit 1
    fi
fi
if [ ! -x "$BIN" ]; then
    fail "binary missing or not executable: $BIN"
    summary
    exit 1
fi
pass "binary present: $BIN ($(wc -c < "$BIN" | tr -d ' ') bytes)"

# ---------------------------------------------------------------------------
section "CLI basics"
run_capture() { # name, outfile, expected_rc, cmd...
    local name="$1" out="$2" want="$3"; shift 3
    "$@" >"$out" 2>"$out.err"
    local rc=$?
    if [ "$rc" -eq "$want" ]; then
        pass "$name (exit $rc)"
        return 0
    fi
    fail "$name (exit $rc, wanted $want)"
    sed -n '1,8p' "$out.err" | sed 's/^/      /'
    return 1
}

if run_capture "--version" "$OUT/version.txt" 0 "$BIN" --version; then
    if [ -s "$OUT/version.txt" ]; then pass "--version prints text: $(head -n1 "$OUT/version.txt" | cut -c1-90)"; else fail "--version printed nothing"; fi
fi
if run_capture "--help" "$OUT/help.txt" 0 "$BIN" --help; then
    if grep -q -- "--render" "$OUT/help.txt" && grep -q -- "--list" "$OUT/help.txt"; then
        pass "--help documents --render and --list"
    else
        fail "--help does not mention --render and --list"
    fi
fi

if run_capture "--show 0" "$OUT/show0.txt" 0 "$BIN" --show 0; then
    if [ "$(wc -l < "$OUT/show0.txt" | tr -d ' ')" -ge 2 ]; then pass "--show 0 prints preset details"; else fail "--show 0 output too short"; fi
fi
if run_capture "--show 4095" "$OUT/show4095.txt" 0 "$BIN" --show 4095; then
    if [ "$(wc -l < "$OUT/show4095.txt" | tr -d ' ')" -ge 2 ]; then pass "--show 4095 prints preset details"; else fail "--show 4095 output too short"; fi
    if ! cmp -s "$OUT/show0.txt" "$OUT/show4095.txt"; then pass "--show 0 and --show 4095 differ"; else fail "--show 0 and --show 4095 are identical"; fi
fi

# Invalid option should fail cleanly (non-zero, no crash signal).
"$BIN" --definitely-not-an-option >"$OUT/badarg.out" 2>"$OUT/badarg.err"
rc=$?
if [ "$rc" -ne 0 ] && [ "$rc" -lt 128 ]; then
    pass "invalid option exits cleanly with code $rc"
else
    fail "invalid option exit code $rc (expected 1..127; >=128 means signal/crash)"
fi

# ---------------------------------------------------------------------------
section "preset library (4096 cues, 16 feels)"
if run_capture "--list" "$OUT/list.txt" 0 "$BIN" --list; then
    if python3 tools/verify_presets.py --list-file "$OUT/list.txt" >"$OUT/presets_check.txt" 2>&1; then
        pass "verify_presets.py accepts --list output"
        sed 's/^/      /' "$OUT/presets_check.txt"
    else
        fail "verify_presets.py rejected --list output"
        sed -n '1,20p' "$OUT/presets_check.txt" | sed 's/^/      /'
    fi
else
    fail "could not generate --list"
fi

if python3 tests/preset_parity.py >"$OUT/parity.txt" 2>&1; then
    pass "assembled preset records match tools/gen_presets.py"
else
    fail "preset parity"; tail -n 3 "$OUT/parity.txt" | sed 's/^/      /'
fi

if python3 tests/ui_meter_test.py >"$OUT/ui_meter.txt" 2>&1; then
    pass "level meter follows, holds and drops peaks"
else
    fail "level meter"; tail -n 3 "$OUT/ui_meter.txt" | sed 's/^/      /'
fi

if [ "$DO_X11" -ne 1 ] || ! command -v Xvfb >/dev/null; then
    printf 'SKIP  desktop password file (needs Xvfb; disabled with --no-x11 / SKIP_X11=1)\n'
elif python3 tests/x11_auth_test.py >"$OUT/x11_auth.txt" 2>&1; then
    pass "window opens with the desktop's password file and explains a failure"
else
    fail "desktop password file"; grep -v '^ok' "$OUT/x11_auth.txt" | sed 's/^/      /'
fi

inst="$OUT/in st"                                # a folder with a space in its name
if make -s install PREFIX="$inst" CLAPDIR="$inst/clap" >"$OUT/install.txt" 2>&1 &&
   "$(sed -n 's/^Exec="\(.*\)" --ui$/\1/p' "$inst/share/applications/celluloid86.desktop")" --version >/dev/null &&
   [ -f "$(sed -n 's/^Icon=//p' "$inst/share/applications/celluloid86.desktop")" ] && [ -f "$inst/clap/celluloid86.clap" ] &&
   make -s uninstall PREFIX="$inst" CLAPDIR="$inst/clap" >>"$OUT/install.txt" 2>&1 && [ -z "$(find "$inst" -type f)" ]; then
    pass "make install adds a working menu entry, make uninstall removes every file"
else
    fail "make install"; sed 's/^/      /' "$OUT/install.txt"
fi

# ---------------------------------------------------------------------------
section "benchmark"
if run_capture "--bench --preset 173 --seconds 2" "$OUT/bench.txt" 0 "$BIN" --bench --preset 173 --seconds 2; then
    if [ -s "$OUT/bench.txt" ]; then
        pass "--bench completed"
        sed -n '1,10p' "$OUT/bench.txt" | sed 's/^/      /'
    else
        fail "--bench printed no output"
    fi
fi

# ---------------------------------------------------------------------------
section "reverb rooms (tests/room_check.c)"
if objcopy --globalize-symbol=fx_render_reverb_stage2 --globalize-symbol=fx_p_cur build/fx.o "$OUT/fx.o" \
   && gcc -no-pie -z noexecstack -o "$OUT/room_check" tests/room_check.c "$OUT/fx.o" \
        build/dsp.o build/presets.o build/preset_text.o build/io.o -lm \
   && "$OUT/room_check" >"$OUT/rooms.txt"; then
    pass "all 16 textures decay at their own room's T60, echoes reach the reverb, and sections are wide but mono-safe"
else
    fail "reverb room check"
    grep FAIL "$OUT/rooms.txt" 2>/dev/null | sed 's/^/      /'
fi

# ---------------------------------------------------------------------------
section "audio renders (17 cues across all 16 feels)"
# index:note:duration_seconds  (category*256 + offset; offsets vary inside each feel)
RENDERS=(
    "0:60:3.0"
    "298:60:3.0"
    "589:55:3.2"
    "888:64:3.0"
    "1029:60:3.0"
    "1479:67:3.0"
    "1599:60:3.0"
    "1880:60:3.0"
    "2192:69:3.0"
    "2335:60:3.0"
    "2770:48:3.4"
    "2917:55:3.2"
    "3089:72:3.0"
    "3508:60:3.0"
    "3659:60:3.0"
    "4062:60:6.5"
    "2851:36:3.5"
)
WAVS=()
render_start=$(date +%s)
for spec in "${RENDERS[@]}"; do
    IFS=: read -r idx note dur <<< "$spec"
    wav="$OUT/cue_${idx}.wav"
    if "$BIN" --render "$wav" --preset "$idx" --note "$note" --duration "$dur" >"$OUT/render_${idx}.log" 2>&1; then
        if [ -s "$wav" ]; then
            if python3 tools/verify_wav.py "$wav" --min-seconds "$(awk -v d="$dur" 'BEGIN{printf "%.2f", d*0.95}')" >"$OUT/verify_${idx}.txt" 2>&1; then
                pass "render preset $idx (note $note, ${dur}s) -> $(grep -m1 '^PASS' "$OUT/verify_${idx}.txt" | cut -c7-)"
                WAVS+=("$wav")
            else
                fail "WAV verification failed for preset $idx"
                sed -n '1,12p' "$OUT/verify_${idx}.txt" | sed 's/^/      /'
            fi
        else
            fail "render preset $idx produced no file"
        fi
    else
        fail "render preset $idx failed (exit $?)"
        sed -n '1,6p' "$OUT/render_${idx}.log" | sed 's/^/      /'
    fi
done
render_end=$(date +%s)
pass "render stage wall time: $((render_end - render_start)) s for 17 cues"

# Audio content must differ between presets (guards against a stub engine).
if [ "${#WAVS[@]}" -gt 0 ]; then
    unique_hashes=$(sha256sum "${WAVS[@]}" 2>/dev/null | awk '{print $1}' | sort -u | wc -l | tr -d ' ')
    if [ "$unique_hashes" -ge 15 ]; then
        pass "audio diversity: $unique_hashes unique WAVs out of ${#WAVS[@]} rendered"
    else
        fail "audio diversity too low: only $unique_hashes unique WAVs out of ${#WAVS[@]}"
    fi
fi

# ---------------------------------------------------------------------------
section "audio quality guards (tools/quality_lab.py)"
QLAB_MAX_GATE_CLICK="${QLAB_MAX_GATE_CLICK:-2.5}"
QLAB_MIN_RMS="${QLAB_MIN_RMS:--50}"
QLAB_PITCH_CENTS="${QLAB_PITCH_CENTS:-15}"
QLAB_MIN_HARMONIC="${QLAB_MIN_HARMONIC:-0.80}"
QLAB_JOBS="${QLAB_JOBS:-4}"

# The analyzer itself is checked against synthetic known-good / known-bad WAVs.
if python3 tools/quality_lab.py --selftest >"$OUT/qlab_selftest.txt" 2>&1; then
    pass "quality_lab analyzer selftest ($(grep -m1 '^SELFTEST' "$OUT/qlab_selftest.txt" | tr -s ' '))"
else
    fail "quality_lab analyzer selftest failed"
    sed -n '1,30p' "$OUT/qlab_selftest.txt" | sed 's/^/      /'
fi

# Low piano/harp notes keep their upper partials.
if python3 tests/check_partials.py "$BIN" >"$OUT/partials.txt" 2>&1; then
    pass "piano/harp upper partials"
else
    fail "piano/harp upper partials"
fi
sed 's/^/      /' "$OUT/partials.txt"

# No note of any instrument and feel may drop out or jump out against its neighbours.
if python3 tests/note_levels.py build/celluloid86.raw >"$OUT/levels.txt" 2>&1; then
    pass "even note levels across the keyboard"
else
    fail "even note levels across the keyboard"
fi
sed 's/^/      /' "$OUT/levels.txt"

# Rendering must be deterministic: two identical invocations -> identical bytes.
if "$BIN" --render "$OUT/determinism_a.wav" --preset 741 --note 55 --duration 2.0 >"$OUT/det_a.log" 2>&1 \
   && "$BIN" --render "$OUT/determinism_b.wav" --preset 741 --note 55 --duration 2.0 >"$OUT/det_b.log" 2>&1 \
   && [ -s "$OUT/determinism_a.wav" ] && [ -s "$OUT/determinism_b.wav" ]; then
    if cmp -s "$OUT/determinism_a.wav" "$OUT/determinism_b.wav"; then
        pass "render determinism: two renders of preset 741 are byte-identical"
    else
        fail "render determinism: two renders of preset 741 differ"
    fi
else
    fail "render determinism: could not render preset 741 twice"
    sed -n '1,6p' "$OUT/det_a.log" | sed 's/^/      /'
fi

# Live playing: repeats overlap and differ, one key holds one voice.
if gcc -O2 -nostdlib -static -ffreestanding -fno-stack-protector -Wl,-e,playing_test_start \
        -o "$OUT/playing_test" tests/playing_test.c build/[!c]*.o \
        >"$OUT/playing.log" 2>&1; then
    "$OUT/playing_test"; rc=$?
    if [ "$rc" -eq 0 ]; then pass "live playing: repeats ring on, vary in touch and start, never stack a key; tremolo, tremulant, legato without jumps in level, quick brass/choir starts, slow filling of soft string and trumpet notes, moving low strings, small brass vibrato, touch range, note endings, trumpet release, expression, half pedal, wheel vibrato, short bow strokes and horn notes, short trumpet ring, piano and plucked-string ringing, slides into pitch, swells and live drums in the cue's room work"; else fail "live playing check $rc (see tests/playing_test.c)"; fi
else
    fail "live playing test did not build"; sed -n '1,6p' "$OUT/playing.log" | sed 's/^/      /'
fi

# Tuning guard on two clear tonal cues already rendered above (C4 and A4).
pitch_guard() { # name, wav, note
    local name="$1" wav="$2" note="$3"
    if [ ! -s "$wav" ]; then
        fail "$name: WAV missing"
        return
    fi
    if python3 tools/quality_lab.py "$wav" --note "$note" --max-pitch-cents "$QLAB_PITCH_CENTS" \
            --max-gate-click "$QLAB_MAX_GATE_CLICK" --min-harmonic-ratio "$QLAB_MIN_HARMONIC" \
            --min-rms -45 >"$OUT/qlab_${note}.txt" 2>&1; then
        pass "$name -> $(grep -m1 'pitch:' "$OUT/qlab_${note}.txt" | sed 's/^ *//')  $(grep -m1 'spectrum:' "$OUT/qlab_${note}.txt" | sed 's/^ *spectrum: //;s/  .*//')"
    else
        fail "$name"
        sed -n '1,14p' "$OUT/qlab_${note}.txt" | sed 's/^/      /'
    fi
}
pitch_guard "pitch/tuning guard C4 (preset 0, felt piano)" "$OUT/cue_0.wav" 60
pitch_guard "pitch/tuning guard A4 (preset 2192, note 69)" "$OUT/cue_2192.wav" 69

# Click / loudness / clip sanity across every rendered cue (parallel batch).
if [ "${#WAVS[@]}" -gt 0 ]; then
    if python3 tools/quality_lab.py --batch "${WAVS[@]}" --jobs "$QLAB_JOBS" \
            --max-gate-click "$QLAB_MAX_GATE_CLICK" --min-rms "$QLAB_MIN_RMS" \
            >"$OUT/qlab_batch.txt" 2>&1; then
        pass "cue quality batch: $(grep -m1 '^BATCH' "$OUT/qlab_batch.txt" | tr -s ' ')"
    else
        fail "cue quality batch reported failures"
        grep -E '^FAIL|FAIL  ' "$OUT/qlab_batch.txt" | head -20 | sed 's/^/      /'
        tail -n 3 "$OUT/qlab_batch.txt" | sed 's/^/      /'
    fi
else
    fail "cue quality batch: no rendered WAVs available"
fi

# ---------------------------------------------------------------------------
section "voice filter analog behavior (tests/filter_check.c)"
if objcopy --globalize-symbol=dsp_fe_filter_nl_block --globalize-symbol=dsp_fe_apply_params_filt_drv \
        --globalize-symbol=lad_ctx --globalize-symbol=lad_n \
        build/dsp.o "$OUT/dsp.o" 2>"$OUT/filter.txt" \
   && gcc -O2 -no-pie -Wl,--unresolved-symbols=ignore-all -o "$OUT/filter_check" \
        tests/filter_check.c "$OUT/dsp.o" build/fx.o build/io.o -lm 2>>"$OUT/filter.txt" \
   && "$OUT/filter_check" >>"$OUT/filter.txt" 2>&1; then
    pass "voice filter: clean ladder bass, oversampling foldback rejected"
else
    fail "voice filter check"
fi
sed 's/^/      /' "$OUT/filter.txt"

# ---------------------------------------------------------------------------
section "CLAP plugin (tests/clap_test.py)"
if python3 tests/clap_test.py >"$OUT/clap.txt" 2>&1; then
    pass "plugin loads, plays, saves and runs in parallel"
else
    fail "CLAP plugin"
fi
sed 's/^/      /' "$OUT/clap.txt"
if [ "$DO_X11" -ne 1 ]; then
    printf 'SKIP  plugin window (disabled with --no-x11 / SKIP_X11=1)\n'
else
    python3 tests/clap_gui_test.py >"$OUT/clap_gui.txt" 2>&1; rc=$?
    if [ $rc = 0 ]; then
        pass "plugin window opens, plays and stays in step with the host"
    elif grep -q '^SKIP' "$OUT/clap_gui.txt"; then
        printf 'SKIP  plugin window (needs Xvfb and xdotool)\n'
    else
        fail "plugin window"
    fi
    sed 's/^/      /' "$OUT/clap_gui.txt"
fi

section "MIDI file rendering (tests/midi_file_test.py)"
if python3 tests/midi_file_test.py "$BIN" >"$OUT/midi_file.txt" 2>&1; then
    pass "MIDI songs render with correct timing, tracks and pedal"
else
    fail "MIDI file rendering"
fi
sed 's/^/      /' "$OUT/midi_file.txt"

# ---------------------------------------------------------------------------
section "UI screenshots (BMP from the assembly renderer)"
SHOTS=(
    "default:screenshot_default.bmp:"
    "playing:screenshot_playing.bmp:--preset 901 --playing --note 72"
    "live:screenshot_live.bmp:--preset 3000 --audio-live"
)
SHOT_FILES=()
for spec in "${SHOTS[@]}"; do
    name="${spec%%:*}"; rest="${spec#*:}"; file="${rest%%:*}"; extra="${rest#*:}"
    bmp="$OUT/$file"
    # shellcheck disable=SC2086
    if "$BIN" --shot "$bmp" $extra >"$OUT/shot_${name}.log" 2>&1 && [ -s "$bmp" ]; then
        SHOT_FILES+=("$bmp")
        if python3 - "$bmp" >"$OUT/shot_${name}.txt" 2>&1 <<'PY'
import os, struct, sys
p = sys.argv[1]
d = open(p, 'rb').read()
errs = []
if len(d) < 54: errs.append('file shorter than 54-byte BMP header')
if d[:2] != b'BM': errs.append('not a BM file')
fsize = struct.unpack_from('<I', d, 2)[0]
off = struct.unpack_from('<I', d, 10)[0]
dib = struct.unpack_from('<I', d, 14)[0]
w, h = struct.unpack_from('<ii', d, 18)
planes, bpp = struct.unpack_from('<HH', d, 26)
comp = struct.unpack_from('<I', d, 30)[0]
if fsize != len(d): errs.append(f'file size field {fsize} != actual {len(d)}')
if dib < 40: errs.append(f'DIB header {dib} < 40')
if w != 1280: errs.append(f'width {w} != 1280')
if abs(h) != 800: errs.append(f'height {h} not +/-800')
if planes != 1: errs.append(f'planes {planes} != 1')
if bpp != 32: errs.append(f'bpp {bpp} != 32')
if comp != 0: errs.append(f'compression {comp} != 0 (BI_RGB)')
px = w * abs(h) * 4
if len(d) < off + px: errs.append(f'pixel data truncated ({len(d)} < {off + px})')
if off < 54: errs.append(f'pixel offset {off} < 54')
# Reject blank output: count distinct colors across evenly spaced pixel samples.
colors = set()
if len(d) >= off + px:
    body = d[off:off + px]
    for y in range(0, abs(h), 50):
        row = body[y * w * 4:(y + 1) * w * 4]
        colors.update(row[i:i + 4] for i in range(0, len(row), 64))
    if len(colors) < 12: errs.append(f'image looks blank/uniform ({len(colors)} sampled colors)')
if errs:
    print('FAIL  ' + '; '.join(errs)); sys.exit(1)
print(f'PASS  1280x800 32-bit BMP top-down={h < 0} file={len(d)} bytes sampled_colors={len(colors)}')
PY
        then
            pass "shot $name -> $(cat "$OUT/shot_${name}.txt")"
        else
            fail "BMP header check failed for shot $name"
            sed -n '1,6p' "$OUT/shot_${name}.txt" | sed 's/^/      /'
        fi
    else
        fail "--shot $name failed"
        sed -n '1,8p' "$OUT/shot_${name}.log" | sed 's/^/      /'
    fi
done
if [ "${#SHOT_FILES[@]}" -eq 3 ]; then
    unique_shots=$(sha256sum "${SHOT_FILES[@]}" | awk '{print $1}' | sort -u | wc -l | tr -d ' ')
    if [ "$unique_shots" -eq 3 ]; then
        pass "three screenshots differ from each other"
    else
        fail "screenshots are not distinct (only $unique_shots unique)"
    fi
fi

# ---------------------------------------------------------------------------
section "X11 smoke (Xvfb + xdotool)"
if [ "$DO_X11" -eq 1 ]; then
    if [ -x tests/x11_smoke.sh ] || [ -f tests/x11_smoke.sh ]; then
        chmod +x tests/x11_smoke.sh tests/mock_aplay.sh 2>/dev/null || true
        BIN="$BIN" bash tests/x11_smoke.sh >"$OUT/x11.txt" 2>&1
        xrc=$?
        if [ "$xrc" -eq 0 ]; then
            sed 's/^/      /' "$OUT/x11.txt"
            if grep -q '^SKIP' "$OUT/x11.txt"; then
                pass "x11 smoke skipped (Xvfb/xdotool not available)"
            else
                pass "x11 smoke passed"
            fi
        else
            fail "x11 smoke failed (exit $xrc)"
            sed -n '1,40p' "$OUT/x11.txt" | sed 's/^/      /'
        fi
    else
        fail "tests/x11_smoke.sh missing"
    fi
    if python3 tests/perform_smoke.py "$BIN" >"$OUT/perform.txt" 2>&1; then
        sed 's/^/      /' "$OUT/perform.txt"
        pass "live performance smoke passed or skipped"
    else
        sed 's/^/      /' "$OUT/perform.txt"
        fail "live performance smoke failed"
    fi
    if python3 tests/loop_test.py "$BIN" >"$OUT/loop.txt" 2>&1; then
        sed 's/^/      /' "$OUT/loop.txt"
        pass "looper passed or skipped"
    else
        sed 's/^/      /' "$OUT/loop.txt"
        fail "looper failed"
    fi
    if python3 tests/arp_test.py "$BIN" >"$OUT/arp.txt" 2>&1; then
        sed 's/^/      /' "$OUT/arp.txt"
        pass "arpeggiator passed or skipped"
    else
        sed 's/^/      /' "$OUT/arp.txt"
        fail "arpeggiator failed"
    fi
else
    echo "SKIP  x11 smoke (disabled with --no-x11 / SKIP_X11=1)"
fi

# ---------------------------------------------------------------------------
summary
[ "$FAIL" -eq 0 ]

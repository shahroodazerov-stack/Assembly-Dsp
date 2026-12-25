#!/usr/bin/env bash
# x11_smoke.sh — drive the real CELLULOID 86 X11 UI under Xvfb with xdotool.
#
# Environment overrides:
#   BIN=build/celluloid86
#   XVFB_BIN=Xvfb            XDOTOOL_BIN=xdotool
#   XVFB_DISPLAY=:97         (a free display is chosen automatically)
#   XKB_DIR=/path/to/xkb     (passed as -xkbdir when set)
#   XVFB_LD_LIBRARY_PATH=... (used for Xvfb and xdotool only)
#   CLICK_COORDS="x,y x,y"   (optional override for the mouse-click check)
#   KEEP=1                   (keep the temporary directory for inspection)
#
# Exits 0 with "SKIP" when Xvfb or xdotool is unavailable; exits 1 on failure.

set -u -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

BIN="${BIN:-build/celluloid86}"
XVFB_BIN="${XVFB_BIN:-Xvfb}"
XDOTOOL_BIN="${XDOTOOL_BIN:-xdotool}"
XVFB_DISPLAY="${XVFB_DISPLAY:-:97}"
XKB_DIR="${XKB_DIR:-}"
XVFB_LD_LIBRARY_PATH="${XVFB_LD_LIBRARY_PATH:-}"
MOCK_APLAY="$ROOT/tests/mock_aplay.sh"
KEEP="${KEEP:-0}"

find_tool() {
    local t="$1"
    if [[ "$t" == */* ]]; then
        [ -x "$t" ] && printf '%s' "$t"
    else
        command -v "$t" 2>/dev/null
    fi
}

XVFB_REAL="$(find_tool "$XVFB_BIN")"
XDO_REAL="$(find_tool "$XDOTOOL_BIN")"

if [ -z "$XVFB_REAL" ] || [ -z "$XDO_REAL" ]; then
    echo "SKIP  x11 smoke: Xvfb or xdotool not found (set XVFB_BIN / XDOTOOL_BIN to enable)"
    exit 0
fi
if [ ! -x "$BIN" ]; then
    echo "FAIL  x11 smoke: binary not found or not executable: $BIN"
    exit 1
fi
if [ ! -x "$MOCK_APLAY" ]; then
    chmod +x "$MOCK_APLAY" 2>/dev/null || true
    if [ ! -x "$MOCK_APLAY" ]; then
        echo "FAIL  x11 smoke: mock aplay not executable: $MOCK_APLAY"
        exit 1
    fi
fi

OUT="$(mktemp -d "${TMPDIR:-/tmp}/celluloid_x11.XXXXXX")" || exit 1
XVFB_PID=""
APP_PID=""
PASS=0
FAIL=0
DISP=""

pass() { PASS=$((PASS + 1)); echo "PASS  $1"; }
fail() { FAIL=$((FAIL + 1)); echo "FAIL  $1"; }

cleanup() {
    if [ -n "$APP_PID" ] && kill -0 "$APP_PID" 2>/dev/null; then
        kill -TERM "$APP_PID" 2>/dev/null || true
        sleep 0.2
        kill -KILL "$APP_PID" 2>/dev/null || true
        wait "$APP_PID" 2>/dev/null || true
    fi
    if [ -n "$XVFB_PID" ] && kill -0 "$XVFB_PID" 2>/dev/null; then
        kill -TERM "$XVFB_PID" 2>/dev/null || true
        sleep 0.2
        kill -KILL "$XVFB_PID" 2>/dev/null || true
        wait "$XVFB_PID" 2>/dev/null || true
    fi
    if [ "$KEEP" = "1" ]; then
        echo "      kept: $OUT"
    else
        rm -rf "$OUT"
    fi
}
trap cleanup EXIT INT TERM

# Choose a free display number starting at XVFB_DISPLAY.
num="${XVFB_DISPLAY#:}"
num="${num%%.*}"
case "$num" in ''|*[!0-9]*) num=97 ;; esac
tries=0
while [ -e "/tmp/.X11-unix/X$num" ] && [ "$tries" -lt 20 ]; do
    num=$((num + 1))
    tries=$((tries + 1))
done
DISP=":$num"

xdo() {
    if [ -n "$XVFB_LD_LIBRARY_PATH" ]; then
        env LD_LIBRARY_PATH="$XVFB_LD_LIBRARY_PATH" DISPLAY="$DISP" "$XDO_REAL" "$@"
    else
        DISPLAY="$DISP" "$XDO_REAL" "$@"
    fi
}

# --- start Xvfb -----------------------------------------------------------
XVFB_ARGS=("$DISP" -screen 0 1280x800x24 -nolisten tcp -noreset)
[ -n "$XKB_DIR" ] && XVFB_ARGS+=(-xkbdir "$XKB_DIR")
if [ -n "$XVFB_LD_LIBRARY_PATH" ]; then
    env LD_LIBRARY_PATH="$XVFB_LD_LIBRARY_PATH" "$XVFB_REAL" "${XVFB_ARGS[@]}" >"$OUT/xvfb.log" 2>&1 &
else
    "$XVFB_REAL" "${XVFB_ARGS[@]}" >"$OUT/xvfb.log" 2>&1 &
fi
XVFB_PID=$!

ready=0
for _ in $(seq 1 60); do
    if ! kill -0 "$XVFB_PID" 2>/dev/null; then
        break
    fi
    if xdo getdisplaygeometry >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 0.1
done
if [ "$ready" -ne 1 ]; then
    fail "Xvfb did not start on $DISP"
    echo "      --- xvfb.log ---"
    sed -n '1,20p' "$OUT/xvfb.log" 2>/dev/null | sed 's/^/      /'
    echo "SUMMARY  x11 smoke: PASS=$PASS FAIL=$FAIL"
    exit 1
fi
pass "Xvfb ready on $DISP"

# --- launch app with mock aplay ------------------------------------------
APLAY_OUT="$OUT/aplay.raw"
[[ "$BIN" == /* ]] || BIN="$ROOT/$BIN"
mkdir -p "$OUT/songs/b-long"                  # the song panel starts in the folder the app runs in
python3 - "$OUT/songs" <<'PY' || fail "could not write the test songs"
import struct, sys
def song(name, bars):
    a = b"\0\xc0\x30" + b"".join(bytes([0, 0x90, n, 90, 0x83, 0x60, 0x80, n, 0]) for n in (60, 64, 67, 72) * bars)
    b = b"\0\xc1\x2a" + b"".join(bytes([0, 0x91, n, 90, 0x83, 0x60, 0x81, n, 0]) for n in (36, 43, 36, 43) * bars)
    tracks = b"".join(b"MTrk" + struct.pack(">I", len(e) + 4) + e + b"\0\xff\x2f\0" for e in (a, b))
    open(f"{sys.argv[1]}/{name}", "wb").write(b"MThd" + struct.pack(">IHHH", 6, 1, 2, 480) + tracks)
song("B two.MID", 1)
song("b-long/long.mid", 900)
open(sys.argv[1] + "/a broken.mid", "wb").write(b"nope" * 20)
open(sys.argv[1] + "/notes.txt", "wb").write(b"x")
PY
( cd "$OUT/songs" && HOME="$OUT" CELLULOID_APLAY="$MOCK_APLAY" MOCK_APLAY_OUT="$APLAY_OUT" DISPLAY="$DISP" \
    exec "$BIN" --ui ) >"$OUT/app.log" 2>&1 &
APP_PID=$!

WID=""
for _ in $(seq 1 80); do
    WID="$(xdo search --onlyvisible --class Celluloid86 2>/dev/null | head -n 1 | tr -d '\r')"
    [ -z "$WID" ] && WID="$(xdo search --onlyvisible --name "CELLULOID 86" 2>/dev/null | head -n 1 | tr -d '\r')"
    [ -n "$WID" ] && break
    if ! kill -0 "$APP_PID" 2>/dev/null; then
        break
    fi
    sleep 0.1
done
if [ -z "$WID" ]; then
    fail "window 'CELLULOID 86' did not appear"
    echo "      --- app.log ---"
    sed -n '1,25p' "$OUT/app.log" 2>/dev/null | sed 's/^/      /'
    echo "      --- xvfb.log (tail) ---"
    tail -n 8 "$OUT/xvfb.log" 2>/dev/null | sed 's/^/      /'
    echo "SUMMARY  x11 smoke: PASS=$PASS FAIL=$FAIL"
    exit 1
fi
pass "window mapped (id $WID)"

# Give the first frame a moment to finish, then focus the window for XTEST keys.
sleep 0.35
xdo windowfocus "$WID" >/dev/null 2>&1 || true
sleep 0.1

get_title() { xdo getwindowname "$WID" 2>/dev/null | tr -d '\r'; }
wait_title_change() {
    local old="$1" steps="${2:-25}" i t
    for ((i = 0; i < steps; i++)); do
        t="$(get_title)"
        if [ -n "$t" ] && [ "$t" != "$old" ]; then
            printf '%s' "$t"
            return 0
        fi
        sleep 0.1
    done
    printf '%s' "$old"
    return 1
}
send_key() { xdo key --clearmodifiers "$1" >/dev/null 2>&1 || true; }
show_title() { printf '%s' "$1" | cut -c1-120; }

# --- geometry + initial title ---------------------------------------------
GEO="$(xdo getwindowgeometry --shell "$WID" 2>/dev/null)"
GW="$(printf '%s\n' "$GEO" | sed -n 's/^WIDTH=//p' | head -n1)"
GH="$(printf '%s\n' "$GEO" | sed -n 's/^HEIGHT=//p' | head -n1)"
if [ "$GW" = "1280" ] && [ "$GH" = "800" ]; then
    pass "window geometry ${GW}x${GH}"
else
    fail "window geometry ${GW:-?}x${GH:-?} (expected 1280x800)"
fi

T0="$(get_title)"
if [ -n "$T0" ] && printf '%s' "$T0" | grep -qi "CELLULOID 86"; then
    pass "WM_NAME initial: $(show_title "$T0")"
else
    fail "WM_NAME initial missing or lacks 'CELLULOID 86': '$(show_title "$T0")'"
fi

# --- keyboard: cue, feel, octave/note, playing, audio ----------------------
CUR="$T0"
send_key Right
T1="$(wait_title_change "$CUR" 25)" && pass "Right arrow changes cue: $(show_title "$T1")" || fail "Right arrow did not change WM_NAME"
CUR="$T1"

send_key Down
T2="$(wait_title_change "$CUR" 25)" && pass "Down arrow changes feel/cue: $(show_title "$T2")" || fail "Down arrow did not change WM_NAME"
CUR="$T2"

send_key a
T3="$(wait_title_change "$CUR" 25)" && pass "note key 'a' triggers cue (note/playing): $(show_title "$T3")" || fail "note key 'a' did not change WM_NAME"
CUR="$T3"

# Octave up/down while a note is selected.  If WM_NAME shows octave, the title
# changes immediately.  If it only shows the note, re-trigger 'a' (C): the note
# value must move to the new octave, which also proves the octave key worked.
octave_check() { # key, direction-word
    local key="$1" word="$2" t
    send_key "$key"
    t="$(wait_title_change "$CUR" 15)"
    if [ "$t" != "$CUR" ]; then
        CUR="$t"
        pass "$key $word octave (WM_NAME changed): $(show_title "$CUR")"
        return 0
    fi
    send_key a
    t="$(wait_title_change "$CUR" 25)"
    if [ "$t" != "$CUR" ]; then
        CUR="$t"
        pass "$key $word octave reflected by note 'a': $(show_title "$CUR")"
        return 0
    fi
    fail "$key $word octave had no observable effect on WM_NAME"
    return 1
}
octave_check x up
octave_check z down

# Wait for the mock aplay backend to receive PCM.
api=0
for _ in $(seq 1 40); do
    if [ -f "$APLAY_OUT" ]; then
        sz="$(wc -c < "$APLAY_OUT" | tr -d ' ')"
        if [ "${sz:-0}" -gt 0 ]; then
            api=1
            break
        fi
    fi
    sleep 0.1
done
if [ "$api" -eq 1 ]; then
    pass "mock aplay received $(wc -c < "$APLAY_OUT" | tr -d ' ') bytes of PCM"
else
    fail "mock aplay received no PCM while playing (is CELLULOID_APLAY wired?)"
fi

# Space toggles audition off.
send_key space
T6="$(wait_title_change "$CUR" 30)" && pass "Space toggles playing state: $(show_title "$T6")" || fail "Space did not change WM_NAME"
CUR="$T6"

# --- mouse click: try likely interactive regions until WM_NAME changes ------
if [ -n "${CLICK_COORDS:-}" ]; then
    read -r -a CANDIDATES <<< "$CLICK_COORDS"
else
    CANDIDATES=("640,760" "560,760" "740,760" "980,736" "940,170" "1190,170" "1110,610" "1100,560" "140,300" "140,380")
fi
clicked=0
click_msg=""
for c in "${CANDIDATES[@]}"; do
    cx="${c%,*}"
    cy="${c#*,}"
    case "$cx$cy" in ''|*[!0-9]*) continue ;; esac
    xdo mousemove --window "$WID" "$cx" "$cy" >/dev/null 2>&1 || true
    sleep 0.05
    xdo mousedown 1 >/dev/null 2>&1 || true
    sleep 0.06
    xdo mouseup 1 >/dev/null 2>&1 || true
    T7="$(wait_title_change "$CUR" 10)"
    if [ "$T7" != "$CUR" ]; then
        clicked=1
        click_msg="click at ($cx,$cy) changed state: $(show_title "$T7")"
        CUR="$T7"
        break
    fi
done
if [ "$clicked" -eq 1 ]; then
    pass "$click_msg"
else
    fail "mouse click at candidate positions did not change WM_NAME"
fi

# Ensure playback is stopped (Space toggles; if click started it, this stops it).
send_key space
T8="$(wait_title_change "$CUR" 15)" || true
CUR="$T8"

# --- search, sound filter, wheel, random, macros, shortcut sheet --------------
cue_of() { printf '%s' "$1" | sed 's/^[^|]*| *//;s/ .*//'; }
at() { xdo mousemove --window "$WID" "$1" "$2" >/dev/null 2>&1; }
expect_cue() { # label, wanted cue id
    local t
    for _ in $(seq 1 25); do
        t="$(cue_of "$(get_title)")"
        [ "$t" = "$2" ] && { pass "$1 (cue $t)"; return; }
        sleep 0.1
    done
    fail "$1: cue $t, wanted $2"
}
alive() { sleep 0.2; if kill -0 "$APP_PID" 2>/dev/null; then pass "$1"; else fail "$1: app exited"; fi; }

START="$(cue_of "$(get_title)")"
send_key slash
xdo type --delay 30 "requiem winter" >/dev/null 2>&1
sleep 0.4; send_key Escape
expect_cue "Escape while searching returns to the cue it started from" "$START"
send_key slash
xdo type --delay 30 "requiem winter" >/dev/null 2>&1
expect_cue "search finds Winter Requiem from any feel, any word order" 741
send_key Return
send_key Escape
alive "Escape clears a search without quitting"
send_key Home
expect_cue "Home goes to the feel's first cue" 512
send_key Next
expect_cue "Page Down jumps 8 cues" 520
send_key bracketright
expect_cue "sound filter keeps only matching cues" 512
send_key Right
expect_cue "next cue follows the filter" 528
send_key bracketleft
send_key Home
at 1090 300; for _ in 1 2 3 4; do xdo click 5 >/dev/null 2>&1; done
at 1090 160; xdo click 1 >/dev/null 2>&1
expect_cue "wheel scrolls the cue list 12 rows" 524
send_key slash
xdo type --delay 30 "zzzz" >/dev/null 2>&1
sleep 0.3; KEPT="$(cue_of "$(get_title)")"
send_key Return; send_key Right; send_key n
alive "empty search result is handled"
send_key Escape
send_key F1; send_key Escape
alive "Escape closes the shortcut sheet without quitting"
expect_cue "an empty result keeps the last selected cue" "$KEPT"
CUR="$(get_title)"

# --- sound slots, resized window, keyboard layout --------------------------
click() { at "$1" "$2"; xdo click "${3:-1}" >/dev/null 2>&1; sleep 0.15; }
send_key Home
sleep 0.3; HOME_CUE="$(cue_of "$(get_title)")"
click 37 708                                  # empty F2 slot: save
send_key End
click 37 708                                  # filled F2 slot: recall
expect_cue "clicking a sound slot saves, then recalls" "$HOME_CUE"
send_key End
sleep 0.3; END_CUE="$(cue_of "$(get_title)")"
click 37 708 3
send_key Home
click 37 708
expect_cue "right-click replaces a sound slot" "$END_CUE"
xdo windowsize "$WID" 1000 700 >/dev/null 2>&1; sleep 0.4
click 109 170                                 # DREAD row: (140,170) on the canvas, 37 px top border
expect_cue "clicks land on the right control in a smaller window" 256
xdo windowsize "$WID" 1280 800 >/dev/null 2>&1; sleep 0.4
CUR="$(get_title)"

# --- favourites, similar sounds ---------------------------------------------
send_key Home                                 # DREAD: 256
send_key b
click 1216 280                                # star on the third row: 258
click 1163 85                                 # favourites list
send_key End
expect_cue "favourites list ends with the starred cue" 258
send_key Right
expect_cue "favourites list holds only the two marked cues" 256
if [ "$(od -An -tu1 -j32 -N1 "$OUT/.celluloid86.fav" 2>/dev/null | tr -d ' ')" = "5" ]; then
    pass "favourites are saved"
else
    fail "favourites file is missing or wrong"
fi
send_key m
send_key Home
expect_cue "similar sounds start with the cue itself" 256
send_key Right
sleep 0.3; SIM="$(cue_of "$(get_title)")"
if [ "$SIM" != 256 ] && [ $((10#$SIM % 16)) -eq 0 ]; then
    pass "the next similar sound is the same instrument (cue $SIM)"
else
    fail "similar sounds: cue $SIM is not another cue of the same instrument"
fi
send_key Escape
alive "Escape leaves the list without quitting"

# --- MIDI song panel ----------------------------------------------------------
S="$OUT/songs"
song_kid() { pgrep -P "$APP_PID" -f -- --ui; }  # the forked render; the player has another command line
song_done() { for _ in $(seq 1 80); do [ -s "$1" ] && [ -z "$(song_kid)" ] && return 0; sleep 0.1; done; return 1; }
same_as_cli() { # label, window WAV, options...
    local l="$1" w="$2"; shift 2
    "$BIN" --render "$OUT/cli.wav" --midi "$S/B two.MID" "$@" >/dev/null 2>&1
    if song_done "$w" && cmp -s "$w" "$OUT/cli.wav"; then pass "$l"; else fail "$l"; fi
}
send_key Home; sleep 0.3; CUE="$((10#$(cue_of "$(get_title)")))"
xdo keydown Shift_L >/dev/null; xdo key a        # a pedalled note must not leak into the song
xdo key o; xdo key End; xdo key Return; xdo keyup Shift_L >/dev/null
same_as_cli "song panel, this cue: same WAV as the command line" "$S/B two-001.wav" --preset "$CUE"
click 640 548                                 # One per instrument
click 400 680                                 # Make WAV
same_as_cli "song panel, one sound per instrument: a second, new file" "$S/B two-002.wav" --preset "$CUE" --parts auto
click 830 548                                 # My sounds: F2 holds a cue, the other slots are empty
click 400 680
same_as_cli "song panel, my sounds: the slots become the part list" "$S/B two-003.wav" --preset "$CUE" --parts "$((10#$END_CUE))"
send_key Up; send_key Return; sleep 0.5
if [ "$(ls "$S"/*.wav | wc -l)" = 3 ]; then pass "a broken song leaves no file"; else fail "a broken song left a file"; fi
send_key Home; send_key Down; send_key Return; sleep 0.3   # into b-long, whose only song gets selected
send_key Return
for _ in $(seq 1 30); do [ -n "$(song_kid)" ] && break; sleep 0.1; done
RUN="$(song_kid)"; send_key Escape; send_key o; click 400 680; sleep 0.5
if [ -n "$RUN" ] && ! kill -0 "$RUN" 2>/dev/null && ! ls "$S"/b-long/*.wav >/dev/null 2>&1; then
    pass "Cancel stops a song and removes its file"
else
    fail "Cancel did not stop the song (pid '$RUN')"
fi
send_key Escape
alive "Escape closes the song panel without quitting"

# --- playing survives an export and a stalled display -----------------------
pcm() { wc -c < "$APLAY_OUT" | tr -d ' '; }
send_key space; sleep 0.3
WAV="$S/celluloid86-$(printf %04d "$((10#$(cue_of "$(get_title)")))").wav"
send_key p
for _ in $(seq 1 30); do [ -s "$WAV" ] && break; sleep 0.1; done
sleep 0.5
if [ "$(stat -c %s "$WAV" 2>/dev/null)" = 1152044 ]; then pass "export while playing writes ${WAV##*/}"; else fail "export while playing did not write a full $WAV"; fi
kill -STOP "$XVFB_PID"; sleep 1; P0="$(pcm)"; sleep 1; P1="$(pcm)"; kill -CONT "$XVFB_PID"
if [ $((P1 - P0)) -gt 60000 ]; then
    pass "audio keeps flowing while the display is stalled ($((P1 - P0)) bytes)"
else
    fail "audio stopped while the display was stalled ($((P1 - P0)) bytes in 1 s)"
fi
CUR="$(get_title)"

# --- exit via Escape --------------------------------------------------------
send_key Escape
exited=0
for _ in $(seq 1 40); do
    if ! kill -0 "$APP_PID" 2>/dev/null; then
        exited=1
        break
    fi
    sleep 0.1
done
if [ "$exited" -ne 1 ]; then
    send_key q
    for _ in $(seq 1 20); do
        if ! kill -0 "$APP_PID" 2>/dev/null; then
            exited=1
            break
        fi
        sleep 0.1
    done
    if [ "$exited" -eq 1 ]; then
        pass "app exited after q (Escape did not exit within 4 s)"
    else
        fail "app did not exit after Escape/q"
    fi
else
    pass "app exited cleanly after Escape"
fi
if [ "$exited" -eq 1 ]; then
    wait "$APP_PID" 2>/dev/null
    APP_PID=""
fi

# --- a non-QWERTY layout: search follows the keyboard's own letters ---------
if command -v setxkbmap >/dev/null 2>&1 && DISPLAY="$DISP" setxkbmap fr 2>/dev/null; then
    HOME="$OUT" DISPLAY="$DISP" "$BIN" --ui >>"$OUT/app.log" 2>&1 &
    APP_PID=$!
    WID=""
    for _ in $(seq 1 100); do
        WID="$(xdo search --onlyvisible --class Celluloid86 2>/dev/null | head -n 1)"
        [ -n "$WID" ] && break
        sleep 0.1
    done
    sleep 0.3
    xdo windowfocus "$WID" >/dev/null 2>&1; sleep 0.1
    click 1090 85
    xdo type --delay 30 "requiem winter" >/dev/null 2>&1
    expect_cue "search follows an AZERTY layout" 741
else
    echo "SKIP  AZERTY search: setxkbmap not available"
fi

# Show app diagnostics when something failed.
if [ "$FAIL" -ne 0 ]; then
    echo "      --- app.log (tail) ---"
    tail -n 12 "$OUT/app.log" 2>/dev/null | sed 's/^/      /'
    echo "      --- xvfb.log (tail) ---"
    tail -n 12 "$OUT/xvfb.log" 2>/dev/null | sed 's/^/      /'
fi

echo "SUMMARY  x11 smoke: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]

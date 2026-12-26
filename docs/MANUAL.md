# CELLULOID 86 Manual

## 1. Build

```bash
make            # produces build/celluloid86 (packed) and build/celluloid86.raw (unpacked)
make raw        # produces only build/celluloid86.raw (instant startup)
make clean      # removes build/
make check      # full QA harness (see docs/TESTING.md)
make render     # 8 s preview -> build/preview.wav (preset 173, C4)
make demo-reel  # regenerate docs/audio/*.wav
```

Build requirements: GNU `as`, GNU `ld`, `gcc` (build-time Stage-1 PAQ compressor
`tools/pack_cm.c` only), `make`, and Python 3 (standard library only, build-time
ELF packer `tools/pack.py`).

**Runtime dependencies: none.** `build/celluloid86` (**`27,509` bytes**, 26.9 KiB
packed) and `build/celluloid86.raw` (**`70,960` bytes**, 69.3 KiB unpacked) are
self-contained static stripped x86-64 ELF executables with no libc and no dynamic
section. Requires a Linux x86-64 CPU with **AVX2 + FMA + F16C**.

To install for your user:

```bash
make install       # menu entry, ~/.local/bin/celluloid86 and ~/.clap/celluloid86.clap
make uninstall     # removes those files; your favourites, sounds and recordings stay
```

`PREFIX` and `CLAPDIR` change the folders, for example
`make && sudo make install PREFIX=/usr/local CLAPDIR=/usr/lib/clap`. The installed program is
the unpacked one, which opens at once; the packed file unpacks for about 5 seconds first.
Started from the menu, the program saves recordings and exports in your home folder.

## 2. Running the instrument

```bash
./build/celluloid86            # same as --ui
./build/celluloid86 --ui
```

The app opens a 1280×800 X11 window (smaller if the screen is shorter) named `CELLULOID 86` (class
`Celluloid86`) on the local display from `DISPLAY`.

Resize or maximize it freely: the console keeps its 8:5 shape, stays centred and
scales up to 2560×1600.

### Display requirements and troubleshooting

- The client connects directly to `/tmp/.X11-unix/X<N>` for display `:N`. Formats
  accepted: `:0`, `:99`, `:0.0`, `unix:99`.
- 24-bit TrueColor is required (the default on Xorg/Xvfb 24-bit screens).
- If your desktop asks programs for a password (an Xauthority cookie), the synth
  and the plugin read it from the file in `XAUTHORITY`, or else `~/.Xauthority`.
- If the window cannot open, the synth prints the reason:
  - `no display`: `DISPLAY` is empty or is not a local screen.
  - `cannot reach the X server`: no X server runs on that display.
  - `the X server refused the connection`: the password file is missing or old.
    Start the synth from the same user and login as the desktop.
  - `the screen must use 24-bit color`: change the color depth of the screen.
  - Launching on a headless machine: `Xvfb :99 -screen 0 1280x800x24 &` then
    `DISPLAY=:99 ./build/celluloid86 --ui`.
- TCP/remote displays are not supported.

### Controls

| Input | Result |
|---|---|
| <kbd>F1</kbd> | Show or hide the shortcut sheet |
| <kbd>←</kbd> / <kbd>→</kbd> | Previous / next cue in the visible list (wraps) |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous / next feel (wraps 16, clears the search) |
| <kbd>PgUp</kbd> / <kbd>PgDn</kbd>, <kbd>Home</kbd> / <kbd>End</kbd> | Jump 8 cues, first / last cue |
| <kbd>/</kbd> | Search all 4,096 cues by feel, name, scene, texture or sound. Every word must match, in any order. <kbd>Return</kbd> keeps the results, <kbd>Esc</kbd> goes back to the cue you came from |
| <kbd>B</kbd> or a cue's star | Mark / unmark a favourite (`~/.celluloid86.fav`). The star button beside the search box lists all favourites |
| <kbd>M</kbd> or `Similar` | List the 64 cues whose sound settings are closest to the selected cue, nearest first |
| <kbd>[</kbd> / <kbd>]</kbd> | Cycle the sound filter (`All sounds` or one of the 16 archetypes) |
| <kbd>N</kbd> | Random cue from the visible list |
| <kbd>Space</kbd>, <kbd>Return</kbd> | Toggle audition of the selected cue |
| <kbd>Z</kbd> / <kbd>X</kbd> | Keyboard octave down / up (2..6); a running audition moves with it |
| <kbd>L</kbd> or the arrows beside `+ Second sound` | Add or change a second sound. Click `All keys` to give it only the keys below a note, which the arrows or the wheel move; a line above those keys marks them. The small slider sets its level |
| <kbd>Tab</kbd> or `Drums` | Switch the computer keys, the on-screen piano and MIDI between the cue and the drum kit. The piano keys then show the drum names |
| <kbd>V</kbd> | Cycle chord voicing (`Note`, `5th`, `Triad`, `Open`) |
| <kbd>1</kbd>..<kbd>8</kbd>, then <kbd>-</kbd> / <kbd>=</kbd> / <kbd>0</kbd> | Select a slider, then lower / raise / reset it |
| <kbd>R</kbd> | Reset all live Timbre DNA macro tweaks to 0 |
| <kbd>Left Ctrl</kbd> (hold) | Soft pedal: notes you play are softer. A MIDI soft pedal (CC67) does the same |
| <kbd>Shift</kbd> (hold) | Sustain pedal: released notes keep ringing until you let go. While a pedal is down the window says `Sustain`, `Soft` or `Sus+Soft` above the piano |
| <kbd>C</kbd> or click `Rec` | Start / stop recording what you play to `./celluloid86-take-NNN.wav` (never overwrites a take), with the notes in a `.mid` file beside it |
| <kbd>I</kbd> or `Save idea` | Save the last phrase you played as `./celluloid86-idea-NNN.mid`, even if you were not recording |
| <kbd>,</kbd> or `+ Loop` | Looper: wait for your first phrase, close it so that it repeats, then start and end each new layer (see below) |
| <kbd>.</kbd> | Stop the loop, or start it again from the top; with an empty loop, open the last saved one |
| <kbd>;</kbd> or `Save` | Save the loop, one WAV per layer |
| <kbd>Backspace</kbd> | Remove the last layer; removing the only one empties the loop |
| <kbd>'</kbd> or `Metronome` | Metronome on / off. You hear it, but takes and loops do not hold it |
| <kbd>\</kbd> | Tap the tempo: press in time, twice or more |
| <kbd>`</kbd> or `Arp off` | Arpeggiator: off, up, down, up and down |
| <kbd>Ctrl</kbd>+<kbd>`</kbd> or `1 oct` | Arpeggiator range: 1, 2 or 3 octaves |
| <kbd>Shift</kbd>+<kbd>`</kbd> or `2/beat` | Arpeggiator speed: 1, 2, 3 or 4 notes per beat |
| <kbd>Shift</kbd>+<kbd>1</kbd>..<kbd>8</kbd> | Mute / unmute that loop layer; the numbered buttons on the scope do the same |
| <kbd>Shift</kbd>+<kbd>Backspace</kbd> | Bring back the layer you removed last |
| <kbd>F2</kbd>..<kbd>F9</kbd>, with <kbd>Shift</kbd> | Recall one of eight sounds; with Shift, save the current cue, voicing and DNA tweaks there (`~/.celluloid86`) |
| `My sounds` buttons | Click an empty slot to save the current sound, a filled one to recall it. Right-click or Shift-click replaces it. Hover shows what is stored. The one you are hearing is filled in, until you change something |
| <kbd>O</kbd> or `MIDI song` | Open the song panel: turn a MIDI file into a WAV (see below) |
| <kbd>P</kbd> | Export the active cue to `./celluloid86-XXXX.wav` (6 s, 48 kHz stereo) |
| <kbd>A</kbd> <kbd>W</kbd> <kbd>S</kbd> <kbd>E</kbd> <kbd>D</kbd> <kbd>F</kbd> <kbd>T</kbd> <kbd>G</kbd> <kbd>Y</kbd> <kbd>H</kbd> <kbd>U</kbd> <kbd>J</kbd> <kbd>K</kbd> | Notes C, C♯, D, D♯, E, F, F♯, G, G♯, A, A♯, B, C relative to the current octave. Hold several for chords; notes stop on release |
| Click or slide on the piano | Play that key; sliding plays each key on the way. The lower on a key you click, the louder |
| Drag / wheel / double-click a slider | Adjust its live offset (−100..+100) / step it by 5 / reset it. The small tick marks the preset's own value |
| Wheel or scrollbar on the cue list | Scroll without changing the selected cue |
| <kbd>Esc</kbd> / <kbd>Q</kbd> | Close the sheet, search or list first, then quit; stops audio and closes the display |

Point at any control and the line at the top left says what it does. The eight sliders
under `Shape the sound` are the Timbre DNA macros of the command line (`--macros`).

Search follows your keyboard layout. Other shortcuts keep their US QWERTY
position so the note keys stay in piano order; the piano and the <kbd>F1</kbd> sheet
print the letter your own layout has there. The layout is read when the app starts.

Live Timbre DNA macro tweaks slew smoothly (`tau = 20 ms`, zero zipper clicks)
without cutting active voices or reverb tails, and persist across cue browsing
until cleared with <kbd>R</kbd>, double-click, or the `Reset all` button.

The keyboard's C labels reflect the selected octave (for example C4/C5 at
octave 4, C5/C6 at octave 5). Note numbers are MIDI: `note = (octave+1)*12 +
semitone`, so octave 4 starts at MIDI 60 (C4).

The level meter beside the scope measures exactly what is sent to your sound card,
drums included. The white line and the number hold the highest peak for 1.5 seconds.
Lines mark -12, -24 and -36 dB. Red means louder than about -1 dB, `Clip` means full scale, and
`Silent` means a note is on but nothing comes out.

The top-right status field shows `Live audio` while PCM is flowing, `Ready` when
idle, `No sound: install alsa-utils` when no audio player was found (export still works),
`Sound stopped. Press Play` when the player ended, for example because a speaker was
unplugged, and the
result of the last WAV export, recording or sound slot until the next action. `Rec`
counts the running time of a take, and the keyboard panel shows whether a MIDI
port is connected.

### Finding your way

Rest the pointer on a button or slider for half a second to see what it does.
<kbd>F1</kbd> lists every key.

### Your sound is kept

The synth opens with the sound you closed it with: the cue, voicing, sliders and second
sound. It is stored in `~/.celluloid86.last`; delete that file to start with the first cue.

### Turning a MIDI song into a WAV

Press <kbd>O</kbd> or click `MIDI song`. The panel lists the folders and `.mid` / `.midi`
files of the folder the app was started in. Pick a song and what plays it, then click
`Make WAV`:

| Sounds | Result | Same as |
|---|---|---|
| `This cue` | Every instrument plays the selected cue | `--midi` alone |
| `One per instrument` | Each channel gets a fitting sound from the cue's feel and scene | `--parts auto` |
| `My sounds` | The <kbd>F2</kbd> cue plays the first channel, <kbd>F3</kbd> the next, and so on. Empty slots and channels past the eighth are chosen for you | `--parts LIST` |

- The current voicing and DNA tweaks apply to every part. A sound slot only lends its cue.
- The result is saved beside the song as `SONG-001.wav`, `SONG-002.wav` and so on. It
  never replaces a file.
- You can close the panel and keep playing; the status field shows the progress. `Cancel`
  stops the render and removes the unfinished file. Closing the app lets it finish.
- Keys: <kbd>↑</kbd> <kbd>↓</kbd> select, <kbd>Return</kbd> opens a folder or starts the
  song, <kbd>Backspace</kbd> goes up a folder, <kbd>←</kbd> <kbd>→</kbd> change the sounds,
  <kbd>Esc</kbd> closes the panel.

What a song file can contain is described under `--render FILE.wav --midi SONG.mid`.

### Playing live

- Keys, piano clicks and MIDI notes are polyphonic (16 voices) and play over a
  latched audition, so <kbd>Space</kbd> can hold a drone under a melody. The
  selected voicing turns every key into its chord.
- **MIDI keyboard:** the first readable `/dev/snd/midiC*D*` port is used, on all
  channels, and is picked up within a few seconds when plugged in later. Set
  `CELLULOID_MIDI=/dev/snd/midiC2D0` to choose a port. Your user needs read access
  to it (usually the `audio` group). Handled: note on/off with velocity, soft pedal (CC67), sustain
  pedal (CC64), mod wheel (CC1, moves the Motion macro) and all notes off
  (CC120/123). Program change 1 to 8 recalls the sounds saved in `My sounds`
  (<kbd>F2</kbd>..<kbd>F9</kbd>), on any channel but 10. On strings, brass, choir and flute, the mod wheel and key pressure
  (aftertouch) also swell held notes: up to about 5 dB louder (8 dB on brass) and brighter. Pitch bend moves
  every sounding note by up to ±2 semitones. ALSA sequencer-only software ports are not seen.
- **Drums:** MIDI channel 10 plays the drum kit over the current cue, which is the
  channel most pad controllers use. Notes 35 to 81 follow General MIDI (36 kick,
  38 snare, 42 closed hat, 46 open hat). Drums need no note end, are part of a
  recording, ring in the cue's room, and share the output with the cue without
  clipping.
- **Second sound:** a second sound can play with the cue, for example strings under a
  piano. It is one of the 16 sounds in the cue's own feel and scene, so it follows
  when you change cues. It either sounds on every key (layer) or takes the keys below
  a split point, where chords are off. It has its own level and its own 16 voices.
  Pedal, wheel, pitch bend and the eight faders move both. Sound slots remember it.
  `Play`, recordings and WAV export include it; song files do not.
- **Legato:** with a string, brass, choir or flute cue, press the next key before
  letting go of the last one and the notes connect. Chords are unaffected.
- **Recording** needs a running live audio player. Silence between phrases is kept.
- **Looper:** press <kbd>,</kbd> and play. The loop starts with your first note. Press
  <kbd>,</kbd> again on the beat where it should repeat. To add a layer, press <kbd>,</kbd>,
  play over the loop for as many rounds as you like, and press <kbd>,</kbd> to end it. Between
  layers you can change the cue, the second sound or switch to the drums; what is
  already in the loop keeps its sound. Notes that still ring when you end a phrase carry on across
  the seam until your next note. The loop holds up to two minutes and eight layers
  (more go into the eighth). <kbd>Shift</kbd>+<kbd>1</kbd> to <kbd>8</kbd> mutes or brings back a single layer, so you can
  arrange the loop while it plays; saving still writes every layer. <kbd>Shift</kbd>+<kbd>Backspace</kbd> brings removed layers back,
  even the only one, until you record a new layer or start a new loop. Press <kbd>;</kbd> to save it:
  every layer becomes its own WAV of the same length, `./celluloid86-loop-NNN-1.wav` and so on, ready to
  line up as tracks in a music program. With an empty loop, <kbd>.</kbd> opens the saved loop with the highest
  number, so you can go on building it. It opens only files the app wrote. A take
  with <kbd>C</kbd> holds the finished mix. The `.mid` file holds only what you play, not the loop.
- **Metronome:** <kbd>'</kbd> starts it, and tapping <kbd>\</kbd> sets 40 to 240 beats per minute. While it runs, the
  looper works in whole bars: start your phrase on the first beat, and press <kbd>,</kbd> during
  the last bar. The loop closes at the end of that bar by itself. A press up to half a beat late
  still counts, but the first repeat then starts a moment late. The loop keeps its tempo until you empty it.
  If you switch the metronome on over a loop played without it, it takes the tempo that fits that loop.
- **Arpeggiator:** press <kbd>`</kbd> and hold some keys: their notes play one after another. It
  starts at two notes per beat; <kbd>Shift</kbd>+<kbd>`</kbd> changes that, and <kbd>Ctrl</kbd>+<kbd>`</kbd> lets the pattern climb over 1, 2 or 3 octaves. With the metronome on, the notes sit
  on its beat, so loops stay in time; use it whenever you loop an arpeggio. The sustain pedal holds
  notes in the pattern. Drums and the second sound are not arpeggiated, so a split gives you a bass under it.
  Keys already held when you switch it on must be pressed again. Saved MIDI files hold the notes as played out.
- **Your notes as MIDI:** open the `.mid` files in any music program, or turn them into
  sound again with `--render OUT.wav --midi FILE.mid --preset N --parts auto`, where N is the
  cue number stored as the track name. The cue is on channel 1, the second sound on 2
  and drums on 10. Pedal, pitch bend, mod wheel and key pressure are included, and
  chords are written out as notes. With the metronome on, the file has
  its tempo, and a saved phrase begins on a bar line; otherwise the tempo is a fixed 120.
  A phrase starts with the first note after everything has died away.

### Inside a music program (CLAP plugin)

`make` builds `build/celluloid86.clap`. `make install` copies it to `~/.clap/`. Rescan plugins in your
music program and add "Celluloid 86" as an instrument.

- **Choosing a sound:** *Feel*, *Scene* and *Sound* together pick one of the 4,096
  cues. A new cue starts with the next note. *Each key plays* turns keys into chords.
- **Shaping it:** the eight faders (Warmth to Bloom) work while notes sound. Every
  control can be automated and is saved with your project.
- **Second sound:** *Second sound* adds one of the 16 sounds in the same feel and scene.
  *Split below* gives it the keys under that note (*All keys* layers both), and
  *Second level* sets how loud it is; at the same number, held sounds such as strings
  sit a little lower, and sub and bass a little higher. Projects saved before this existed still load.
- **Playing:** velocity, sustain pedal, pitch bend and mod wheel work as in the window.
  Channel 10 plays the drum kit; *Drum kit* makes every channel play it (note 36 is
  the kick).
- **Several copies** run side by side, each with its own engine (about 1.5 MB, twice that
  with a second sound).
- **Checked in** REAPER 7.86 for Linux: notes, automation, undo, saving and reopening,
  duplicate tracks, and projects at 44.1, 48 and 96 kHz. To repeat the check, run
  `xvfb-run -a tests/host_reaper.py /path/to/REAPER`.
- **The window** is the same as the program's, without the parts your music program has
  itself (recording, export, songs, key shortcuts). Click the piano or `Play` to try a
  sound. What you change there is recorded as automation, one undo step per drag, and it
  follows your program's automation. Only the search box takes the keyboard, until you
  press Return or Esc. It can be resized. It needs X11 or XWayland.
- It needs Linux on a CPU with AVX2 and FMA. Hosts that forbid new executable memory cannot
  load it. The engine runs at 48 kHz; other project rates are converted, with a delay
  under 1 ms.

### Live audio backend

`--ui` needs `aplay` from `alsa-utils` for speakers. Without it, the synth uses `pacat` from
`pulseaudio-utils`, which also works with PipeWire:

```bash
# normal path: aplay found in /usr/bin, /bin, or /usr/local/bin
./build/celluloid86 --ui

# explicit player (any executable that reads raw S16_LE 48 kHz stereo from stdin)
CELLULOID_APLAY=/path/to/player ./build/celluloid86 --ui
```

The child command line is:

```
aplay -q -t raw -f S16_LE -r 48000 -c 2 -B 40000
```

If no player exists or `execve` fails, the UI stays responsive and shows the
WAV export badge. Use the CLI to render audio in that case. When playing stops,
the release/reverb tail is allowed to drain before the backend is closed.

## 3. CLI reference

```
celluloid86 [--ui]
celluloid86 --shot FILE.bmp [--preset N | --category C --track T]
            [--note N] [--octave O] [--tick N] [--voicing V]
            [--macros M1..M8] [--playing] [--audio-live]
celluloid86 --list [--category C] [--limit N]
celluloid86 --show N
celluloid86 --render FILE.wav [--preset N | --category C --track T]
            [--note N | --notes LIST] [--voicing V] [--macros M1..M8]
            [--strum-ms MS] [--velocity V] [--duration SEC] [--gate-ms MS]
celluloid86 --render FILE.wav --midi SONG.mid [--preset N | --category C --track T]
            [--parts auto|LIST] [--voicing V] [--macros M1..M8]
celluloid86 --bench [--preset N] [--seconds S]
celluloid86 --version | --help
```

Options can be given in any order after the mode flag. With no arguments the
program launches `--ui`. Invalid options, missing values, or out-of-range
numbers print an error to stderr and exit with status **2**.

### Common options

| Option | Range | Default | Notes |
|---|---|---|---|
| `--preset N` | 0..4095 | 0 | Absolute cue index = `feel*256 + cue_in_feel` |
| `--category C` | 0..15 | – | Selects a feel; with `--track`, sets cue `C*256 + T` |
| `--track T` | 0..255 | – | Requires `--category`; overrides `--preset` |
| `--note N` | 0..127 | 60 (C4) | MIDI note for render/bench/shot; default bench note is 60 |
| `--notes LIST` | 1..16 notes, each 0..127 | – | Comma-separated chord notes for `--render`; overrides `--note`; pitches must be distinct; >16 notes exit with status 2 |
| `--voicing V` | 0..3 | 0 | Chord voicing: `0` single, `1` 5th, `2` triad (feel-matched major/minor), `3` open chord (expanded from `--note` when `--notes` is omitted) |
| `--macros LIST` | 8 ints, −100..100 | 0..0 | Comma-separated signed offsets for Warmth, Air, Grit, Width, Motion, Tension, Space, Bloom (snapped before frame 0 in CLI renders) |
| `--strum-ms MS` | 0..1000 | 0 | Delay between note onsets in ms; requires `--notes` or `--voicing`; each note releases `gate-ms` after its own onset, and the final onset + gate must finish inside `--duration` |
| `--velocity V` | 1..127 | 110 | Render velocity |
| `--duration SEC` | 0.05..60 s | 6.0 | Render length; decimals accepted (`8`, `8.5`, `0.250`) |
| `--gate-ms MS` | 0..duration | 70 % of duration | Note-off time within the render (`gate == 0 && strum == 0` orders note-on before note-off) |
| `--octave O` | 2..6 | 4 | Shot keyboard base octave |
| `--tick N` | 0..1,000,000 | 0 | Shot visualizer animation phase |
| `--seconds S` | 1..60 | 5 | Benchmark duration |
| `--limit N` | 1..4096 | all | With `--list`; defaults to 256 when `--category` is set |

### `--list`

```bash
./build/celluloid86 --list                 # 4096 lines
./build/celluloid86 --list --category 2    # 256 lines for GRIEF
./build/celluloid86 --list --limit 8       # first 8 cues
```

Line format:

```
INDEX | FEEL | NAME | SCENE — SONIC TEXTURE.
```

`--list` is the input consumed by `tools/verify_presets.py`.

### `--show N`

Prints cue index, name, feel + subtitle, and full scene/texture description:

```
Cue 0000: Amber Aperture
Feel: AWE - scale, wonder, the sublime
Scene: First sunrise spilling over a frozen mountain ridge — wide felt piano with slow-rising upper harmonics.
```

### `--render FILE.wav`

Renders a note or chord through the full synthesis, float32 spatial FX, and
mastering pipeline to a 48 kHz, stereo, 16-bit PCM WAV with a standard 44-byte
RIFF/WAVE header. Notes hold until `gate_ms` (default 70 % of duration), then
release into the 48 kHz FDN reverb tail; the end of the file applies a smooth
anti-click EOF fade-out so `last_sample` reaches `0`. `--notes LIST` takes 1–16
comma-separated distinct MIDI notes (0..127) and renders them as a chord,
overriding `--note`. `--strum-ms MS` delays each note onset by `index × MS`
(sub-block aligned in multiples of 8 frames).

```bash
# AWE felt piano in C4 for 8 seconds
./build/celluloid86 --render awe.wav --preset 0 --note 60 --duration 8

# GRIEF cue 17 in A3 for 6.5 seconds, velocity 100
./build/celluloid86 --render grief.wav --category 2 --track 17 --note 57 \
  --velocity 100 --duration 6.5

# Short 1.2 s hit with gate at 0.4 s
./build/celluloid86 --render hit.wav --preset 4095 --note 48 \
  --duration 1.2 --gate-ms 400

# 16-note chord and a strummed triad
./build/celluloid86 --render chord.wav --preset 4095 --duration 8 \
  --notes 36,40,43,45,48,52,55,57,60,64,67,69,72,76,79,84
./build/celluloid86 --render strum.wav --preset 0 --duration 8 \
  --notes 60,64,67 --strum-ms 90
```

A confirmation line with frames and path is printed to stdout. Output passes
through Cytomic TPT-SVF mastering EQ + M/S imaging (LR4 @ 165 Hz), transformer
saturation, a 32-sample Kaiser true-peak lookahead limiter
(C2 ceiling at −1.21 dBFS), and deterministic AVX2 TPDF dither before unbiased
round-to-nearest-even 16-bit conversion.

### `--render FILE.wav --midi SONG.mid`

Plays a whole Standard MIDI File (type 0 or 1) through one cue and writes the
result, so a piece written in any notation program or DAW can be heard with any
sound.

```bash
./build/celluloid86 --render score.wav --midi score.mid --preset 741
```

- Follows tempo changes, velocity, the sustain pedal (CC64) and the mod wheel
  (CC1, Motion). Channels keep separate notes and pedals. The mod wheel and key
  pressure swell held strings, brass, choir and flute, on all sounding notes.
- Pitch bend moves every sounding note, so a bend is ignored while another
  channel holds notes.
- Without `--parts`, all tracks use the one cue, with at most 16 voices sounding at
  once. Channel 10 (drums) is skipped.
- The file ends after the last note and its reverb have faded.
- `--note`, `--notes`, `--duration`, `--gate-ms`, `--strum-ms` and `--velocity`
  do not apply. Unreadable files, or a silence over 10 minutes, exit with status 2.

#### `--parts auto|LIST`: a full ensemble

Gives every channel of the song its own cue and mixes them:

```bash
./build/celluloid86 --render score.wav --midi score.mid --preset 741 --parts auto
# Channel 1: 0736 Late Pendulum
# Channel 2: 0737 Forgotten Nocturne
./build/celluloid86 --render score.wav --midi score.mid --preset 741 --parts auto,2937
```

- `auto` picks the texture that fits the General MIDI instrument at the channel's
  first note (piano, strings, brass, bass and so on). The feel and scene come from
  `--preset`, so the parts belong together. The chosen cues are printed.
- A list names cues for the channels that play notes, in rising channel order.
  `auto`, an empty entry or a missing one is chosen automatically.
- Channel 10 plays a drum kit with all 47 General MIDI drums (notes 35 to 81):
  kicks, snares, toms, hats, cymbals and hand percussion. Harder hits are brighter,
  repeated hits vary, and a closed or pedal hat silences the open one. The kit has
  fixed drum positions, so CC10 does not move it, and sounds in the same hall as
  the other parts. It needs
  no cue and is not counted in the list.
- Each part has its own 16 voices and pitch bend, and follows the song's channel
  volume (CC7), expression (CC11) and pan (CC10). These three have no effect
  without `--parts`.
- All parts play in one hall, the one of the string cue in the feel and scene of
  `--preset`. Pan moves the player, not the hall: the reverb still answers from
  both sides.
- A channel without CC10 gets a seat that fits its instrument (violins left,
  cellos and basses right, horns left, trombones right). Automatic parts are also
  levelled for their register, so low strings and brass are not buried.
- The whole mix is turned down only if its peak would pass -1 dBFS.
- Songs over two hours are refused in this mode, because the mix is kept in memory
  (about 23 MB per minute).

### `--shot FILE.bmp`

Renders a deterministic 1280×800 UI frame directly from the assembly renderer
to a top-down 32-bit BMP (4,096,054 bytes). Useful for docs, CI pixel checks,
and previewing states without X11.

```bash
./build/celluloid86 --shot cover.bmp
./build/celluloid86 --shot fury.bmp --preset 2937 --playing --audio-live \
  --note 57 --octave 3 --tick 17
```

State mapping: `--preset` (or `--category` + `--track`) selects the cue and
focuses its feel; `--playing` sets the audition state; `--audio-live` shows the
live-audio pill; `--note` highlights a key on the current octave; `--tick` sets
the visualizer phase. `UI_LIST_SCROLL` scrolls so the active cue sits roughly in
the middle of the 8-row cue shelf.

### `--bench`

```bash
./build/celluloid86 --bench --preset 173 --seconds 4
```

Measured output (`build/celluloid86`, 27,509 B):

```
preset: 173
frames: 192000
wall: 136.644 ms
speed: 29.27x RT
maxrss: 19968 kB
```

`maxrss` is the process's `VmHWM` peak resident set from `/proc/self/status`
(falling back to `getrusage` where `/proc` is unavailable). On the packed
binary, `19,968 kB` reflects the transient Stage-1 PAQ scratch arena that is
`munmap`'d before entering `main` (steady-state `VmRSS` is **`476 kB`** packed,
**`480 kB`** on `build/celluloid86.raw`). See `docs/TESTING.md` for full
benchmark and audio measurements.

### `--version` and `--help`

`--version` prints `CELLULOID 86 v3`. `--help` prints the complete usage
summary shown in section 3.

## 4. Output formats

### WAV

| Field | Value |
|---|---|
| Container | RIFF/WAVE |
| Format tag | 1 (PCM) |
| Channels | 2 (stereo) |
| Sample rate | 48,000 Hz |
| Bit depth | 16-bit signed LE |
| Byte rate | 192,000 B/s |
| Block align | 4 bytes |
| Data size | `frames × 4` |
| Total frames | `duration_ms × 48` |

The generated WAV always has exact sizes. The master bus runs a 32-sample
Kaiser true-peak lookahead limiter, C2 soft-ceiling (−1.21 dBFS), and
deterministic AVX2 TPDF dither before unbiased signed 16-bit conversion.
`tools/verify_wav.py` checks RIFF chunk lengths, format, peak, 4× true peak
(dBTP), RMS, DC, stereo and `<150 Hz` correlation, clipping, silence, centroid,
and tail decay.

### BMP

| Field | Value |
|---|---|
| Size | 1280 × 800 |
| Pixel format | 32 bpp BI_RGB |
| Height field | −800 (top-down rows) |
| File size | 4,096,054 bytes |
| Pixel order in memory | B, G, R, 0 (matches X11 `PutImage`) |

## 5. Environment variables

| Variable | Used by | Purpose |
|---|---|---|
| `DISPLAY` | `x11.s` | Local X display (`:N`, `:N.S`, `unix:N`) |
| `XAUTHORITY` | `x11.s` | Password file of the desktop (default `~/.Xauthority`) |
| `CELLULOID_APLAY` | `audio.s` | Override path to live audio player |
| `CELLULOID_MIDI` | `perform.s` | Raw MIDI port to read instead of the first one found |
| `HOME` | `perform.s` | Folder of the sound slot file `.celluloid86` and the favourites file `.celluloid86.fav` |
| `MOCK_APLAY_OUT` | `tests/mock_aplay.sh` | Output file for the QA mock player (test only) |

## 6. Exit codes

| Code | Meaning |
|---:|---|
| 0 | Success / normal UI exit |
| 2 | Usage error, out-of-range option, >16 notes, or file I/O failure |
| non-zero | Fatal X11 connection/setup failure (reported on stderr) |

## 7. Quick recipes

```bash
# Find every FURY cue mentioning "organ"
./build/celluloid86 --list --category 11 | grep -i organ

# Render one cue per feel for a quick personal tour (use .raw for instant batch startup)
for c in $(seq 0 15); do
  ./build/celluloid86.raw --render "feel_${c}.wav" --category "$c" --track 0 --duration 5
done

# Check that the 16-feel tour differs in content
sha256sum feel_*.wav | awk '{print $1}' | sort -u | wc -l

# Regenerate the docs reel and screenshots (Python 3 standard library only)
make docs-assets
```

# Architecture (v4 Physical & Acoustic Hyperrealism Engine)

CELLULOID 86 is a single statically linked, W^X-clean Linux x86-64 ELF
(**`40,838` bytes / `39.9 KiB`** packed; **`109,664` bytes / `107.1 KiB`**
unpacked). It has no dynamic section, no libc, no interpreter, and no runtime
libraries. Every byte of runtime code — including the two-stage self-unpacker —
is written in GNU `as` (Intel syntax) across twelve `.s` files plus one shared
include file (`14,075` lines total).

```
src/stage0.s       178 B Stage-0 NRV-S5 + inverse E8 call-target unpacker (0x4000B0)
src/loader.s       Stage-1 StateMap-PAQ v5-256 W^X lazy chunk unpacker (0x480000)
src/main.s         CLI parser, WAV/BMP writers, voicings, benchmark, lazy chunk calls (Chunk 0)
src/io.s           raw-syscall I/O, printf-like formatter, parsing, env, clock (Chunk 0)
src/dsp.s          16-voice AVX2+FMA v4 physical-modeling synth, 2x HIIR OS, ZDF OTA/SEM, ADAA1 (Chunk 0)
src/fx.s           48/24 kHz f32 FX: Solina/Dim-D, RE-201, WSOLA shimmer, 16-line FDN, master bus (Chunk 0)
src/presets.s      procedural 4,096-cue synthesizer + bijective name mapper (Chunk 0)
src/audio.s        live audio pipe backend (aplay) with CLOEXEC exec handshake (Chunk 0)
src/ui.s           1280×800 studio console renderer + unified input dispatcher (Chunk 1, lazy)
src/font.s         compact vector stroke typography (59 glyphs, 408 B) (Chunk 1, lazy)
src/perform.s      live notes, sustain, raw MIDI input, WAV takes, sound slots (Chunk 1, lazy)
src/clap.s         CLAP plugin: private engine image per instance, 64-tap resampler (build/celluloid86.clap only)
src/clap_ui.s      the plugin's window: own image copy, thread and X connection, one ring to the plugin (.clap only)
src/drums.s        General MIDI drum kit: modal skins, plates and bars + noise + room (Chunk 1, lazy)
src/layer.s        Second sound, layered or split: a private copy of the running image (Chunk 1, lazy)
src/idea.s         What was played, as a MIDI file: takes and the last phrase (Chunk 1, lazy)
src/loop.s         Looper: a repeating phrase with up to eight layers (Chunk 1, lazy)
src/metronome.s    Metronome, heard but never recorded; the looper closes on its bars (Chunk 1, lazy)
src/arp.s          Arpeggiator: held notes one after another, on the metronome's grid (Chunk 1, lazy)
src/x11.s          raw X11 wire-protocol client, event loop, 1-scanline PutImage (Chunk 1, lazy)
src/preset_text.s  verbatim 672-string scene/texture/name corpus (26,366 B) (Chunk 2, lazy)
include/celluloid.inc  the single shared ABI contract
```

---

## Two-stage W^X lazy self-unpacking ELF (`40,838 B`)

To keep a full float32, 2× oversampled, 16-texture physical-modeling synthesizer
and 16-line scoring-stage mastering pipeline **10.87× smaller** than v2.0
(`444,064 B` → `40,838 B`) in pure x86-64 assembly (strictly W^X clean),
`tools/pack.py` links the ten application objects into three fixed-address chunks
and wraps them in a minimal 176-byte ELF64 container (`PT_LOAD R E` at `0x400000`
+ `PT_GNU_STACK RW`):

| Region | Virtual address | Packed bytes | Unpacked bytes | Static `.bss` | Loaded when |
|---|---|---:|---:|---:|---|
| ELF64 header + 2 Phdrs | `0x400000` | 176 | — | 0 | Kernel load |
| Stage-0 (`src/stage0.s`) | `0x4000B0` | 178 | — | 0 | Kernel load |
| Stage-1 (`src/loader.s`) | `0x480000` | 2,494 | 2,955 | 0 | Startup (unpacked by Stage-0) |
| Chunk 0 (Core DSP/FX/CLI) | `0x500000` | 26,596 | 70,648 | 520,437 | Startup (unpacked by Stage-1) |
| Chunk 1 (UI/Font/X11) | `0x600000` | 5,930 | 12,777 | 22,080 | Lazy (`--shot` or GUI only) |
| Chunk 2 (Verbatim text corpus) | `0x700000` | 7,761 | 26,366 | 0 | Lazy (`--list`, `--show`, UI) |
| **Total packed ELF** | — | **`40,838`** | `107,513` | `520,437` (C0) | — |

### Stage-0 (`src/stage0.s`, `178 B`)
1. Preserves kernel `rsp` (`argc`/`argv`/`envp`) untouched on the stack.
2. Maps a `4,096 B` `PROT_READ|PROT_WRITE` page at `0x480000` (`MAP_FIXED|MAP_PRIVATE|MAP_ANONYMOUS`).
3. Decompresses `loader.s` using an optimal DP-encoded **NRV-S5** bitstream (`K = 5` low offset bits) and applies a bijective inverse `0xE8` call-target filter (`repne scasb`).
4. Writes the exact virtual address of the compressed chunk payload directly after `loader_hdr`.
5. Calls `mprotect(0x480000, 4096, PROT_READ|PROT_EXEC)` and jumps to `0x480000` (`loader.s _start`).

### Stage-1 (`src/loader.s`, `2,955 B` raw / `2,494 B` packed)
A pure x86-64 assembly **StateMap-PAQ v5-256** arithmetic context-mixing decoder
with bit-exact parity to the build-time host encoder (`tools/pack_cm.c`):

- **W^X guarantee & budget guards:** `loader_load_chunk(edi = 0|1|2)` probes via `mprotect(addr, 1, prot)` if already loaded; otherwise maps a `768 KiB` (`0xC0000`) anonymous `RW` window for Chunk 0 (`146/192` pages used; `c0_t = 63 KB`; `loader_hdr` keeps bits 16+ of `c0_t` in its last word, so code may pass 64 KiB) or `64 KiB` for Chunks 1/2 (`5/16` pages for C1; `C0+C1 raw` up to `256 KiB` in `W_TMP`) at `0x500000 + (id << 20)` plus a transient `23.6 MiB` work arena, decodes, applies inverse x86-64 BCJ (`E8`/`E9`/`0F 8x`/RIP-relative `modrm == 0x05`) for executable chunks 0 and 1, flips only the code/rodata pages to `PROT_READ|PROT_EXEC` (Chunks 0/1) or `PROT_READ` (Chunk 2) leaving `.bss` strictly `RW`, and immediately `munmap`s the entire work arena. `tools/pack.py` asserts every section cap, page-window cap, and `W_TMP` bound at build time.
- **Compression model:**
  - Three specialized modes: Mode 0 (x86-64 `.text` with stateful instruction parser, `sr`/`rv` state keys, and 24 3-byte feature packs), Mode 1 (`.rodata` with byte-parity context), and Mode 2 (7-bit ASCII text with section/column/word-hash contexts).
  - Chunk 1 warms its model states on BCJ-filtered Chunk 0 so Chunk 1 `.text` benefits from cross-chunk instruction statistics.
  - 64-feature bit-history hash table (`2^21` 4-way associative buckets) + uncapped floating-point StateMap + 8 indirect byte-prediction contexts (`ictab`).
  - 6 base + 6 cascaded residual meta-mixers (`256` rows each) updated online with scalar IEEE-754 float32 Adagrad (`lr = 0.11`, meta `lr2 = 0.007`, `eps = 3.0`) and exact x87-computed `stretch[4096]` / `squash[4096]` lookup tables.

### Unpacked build (`build/celluloid86.raw`, `109,664 B`)
`make` also emits `build/celluloid86.raw` directly via `ld -z noexecstack --build-id=none -s`:
- `.text = 64,923 B`, `.rodata = 13,244 B`, `.chunk2.rodata = 26,366 B`, `.data = 0 B`, `.bss = 532,224 B` (ELF file `109,664 B` / `107.1 KiB`).
- Instant startup (`0.28 ms` cold `--version`) and **`632 kB`** live CLI `VmRSS` (`520 kB VmData`, `632 kB VmHWM`) for zero-latency CLI batching.

---

## ABI contract

`include/celluloid.inc` is the single source of truth shared across all modules:

| Symbol | Calling convention | Purpose |
|---|---|---|
| `dsp_init` | `rdi = preset*` → `eax=0` | Set MXCSR FTZ/DAZ, unpack constants, select patch, clear voices/FX |
| `dsp_set_macros` | `rdi = s8[8]` | Slew live Timbre DNA macro offsets (`tau = 20 ms`, snapped pre-frame 0) |
| `dsp_fx_update_live` | `rdi = preset*`, `rsi = s8[8]` | Smoothly update FX send/T60/filter parameters without clearing delay/reverb rings |
| `dsp_voicing_notes` | `edi=root, esi=voicing, edx=cat, rcx=u8[8]` → `eax=count` | Expand `1`/`5TH`/`TRI`/`OPEN` feel-matched chord notes |
| `main_export_cue_wav` | `edi=preset, esi=note, edx=voicing, rcx=s8[8]` → `eax=ok` | Write `./celluloid86-XXXX.wav` (6 s, 48 kHz stereo) |
| `dsp_note_on` | `esi = midi note`, `edx = velocity` → `eax=0` | Trigger a voice (click-free stealing via `dsp_steal_lr` decay) |
| `dsp_note_off` | `edi = midi note` (`0` = all) | Enter exponential release with harmonic damping |
| `dsp_render_block` | `rdi = s16 stereo out`, `esi = frames` → `eax` | Render 48 kHz S16 stereo in mult-of-8 sub-blocks (`<= 96` frames) |
| `dsp_fx_init` / `dsp_render_fx` | see include | 24/48 kHz float32 FX bus + mastering + TPDF S16 conversion (`src/fx.s`) |
| `dsp_is_active` | → `eax=1/0` | Gate, release, or FX tail (`dsp_tail = 432,000` / 9.0 s) still audible |
| `preset_get` | `edi = index` → `rax = record*` | Procedurally synthesize 40-byte preset record on demand |
| `preset_build_*` | `rdi = record*`, `rsi = buffer` → `eax = len` | Build name/scene/texture/description (lazy-loads Chunk 2) |
| `ui_init` / `ui_render_band` | `rdi = ctx*`, `esi = row`, `rdx = 1280 px buf` | Render 1280×800 console & stream scanlines (Chunk 1) |
| `ui_click` / `ui_drag` / `ui_release` / `ui_key` | `rdi = ctx*`, `esi`/`edx` → `eax=changed` | Unified 12-action UI input dispatcher (Chunk 1) |
| `x11_run` | → `eax` | Interactive X11 session (Chunk 1) |
| `audio_live_start/write/stop` | see include | Optional `aplay` pipe (`src/audio.s`) |

---

## DSP engine — v4 Physical & Acoustic Hyperrealism (`src/dsp.s`, `src/fx.s`)

Requires **x86-64 + AVX2 + FMA + F16C** (strictly **0 AVX-512 / EVEX
instructions** across all 15 object/ELF targets). FTZ/DAZ (`0x8040` in MXCSR,
preserving round-to-nearest-even `RC=00`) are enabled at `dsp_init` to eliminate
denormal stalls.

### Voice architecture (`src/dsp.s`, `40,128 B` code, `5,680 B` `.rodata`, `9,876 B` `.bss`)

- **16 voices × `512`-byte L1-resident records** (`8,192 B` voice pool, `V_SIZE=512,
  V_BIAS=128, VF_BIAS=384`, zero-overlap exclusive per-texture union across bytes
  `384..447`), addressed via disp8-biased base registers (`rbp = dsp_fc + 128`,
  `rbx = p_base + 128`, `r15 = voice + 128`, `vf = voice + 384`).
- **Mult-of-8 sub-blocks (`<= 96` frames, 500 Hz control rate) with 6 kHz / 48 kHz /
  96 kHz inner ramps** and 8-wide AVX2 loops:
  - **High-precision math & phase ramps:** Remez degree-5 `dsp_exp2` with exact
    f32 `1/12` (`<= 0.0005 c` tuning error across MIDI 12..108), Remez degree-9
    `dsp_sin8` (`-136.1 dB` max error, `-163.2 dBc` max spur), fixed `dsp_tan_x`
    Padé denominator (`45.0f`), and quadratic 48 kHz phase ramp (`dsp_phase_ramp8_q`)
    eliminating control-rate frequency stepping.
  - **Branchless 4th-order antialiasing:** cubic B-spline `PolyBLEP4` and
    `PolyBLAMP4` residuals for saw, square, 25% pulse, triangle, and Wave 7
    (`0.5 * (saw + square)`), plus quadrature phase initialization and pitch-centered
    detune locking fundamentals across all 5 octaves (`max |cents| = 5.36 c`,
    median `1.25 c`).
  - **Dedicated physical & acoustic modeling across all 16 textures:**
    - *Felt Piano (`tex 0`) & Concert Harp (`tex 7`)*: 56-partial stereo stiff-wire
      Fletcher dispersion (`B`), Weinreich 2-stage trichord unison beating,
      velocity-nonlinear felt hammer (`tex 0`) and pluck-point comb (`tex 7`) with
      high-velocity upper-partial sheen, coupled keybed resonance, click-free
      key-off wool damper thump, 3× release damping, and a 3-mode spruce soundboard
      body EQ.
    - *Bowed Orchestral Strings (`tex 1`)*: 5-desk Concertmaster-anchored Hybrid
      Helmholtz (`PolyBLAMP4` + Chebyshev additive) with pitch-normalized `1/n`
      bridge-force sheen & constant-RMS normalization, 6 kHz quadrature vibrato,
      Guettler bow-catch transient + cyclostationary stereo rosin noise, symphonic
      seating pan (`[0, ±0.60, ±0.95]`), and an 8-lane AVX2 register-adaptive
      4-mode wooden body (`A0 / B1- / B1+ / Bridge Hill`).
    - *Orchestral Brass Swell (`tex 5`)*: 3-horn Fay-Poisson Burgers shock-wave
      "Cuivré" wave-steepening core (`+ w2==7` reedy mode), swell-coupled cutoff,
      800–3,400 Hz lip-puff attack transient, and 3-stage bell-flare & bore formants.
    - *Cathedral Choir (`tex 6`)*: 4-singer quadrature SATB engine driven by
      dynamic-OQ C0 LF-Rosenberg differentiated glottal pulses + 2-corner
      `PolyBLAMP4`. Each singer has their own vibrato speed and phase, 5–24 Hz pitch
      jitter and entry (0–48 ms late); breath follows the left singer's glottis on
      the left and the right singer's on the right. Soprano register trim, and a
      5-formant vocal tract that glides once per note between the cue's two vowels
      (0.8 s); 'ah', 'oo' and the closed-lip hum are fitted to recorded notes.
      Hums below A#3 blend into a brighter chest voice, full at C3.
    - *Glass & Bronze/Celesta FM Bells (`tex 2, 3`)*: 8 acoustic profiles × 6
      radially-split beating modes, 48 kHz Carson-capped stereo FM shimmer, and
      resonant mallet TPT-BP excitation.
    - *Breathy Concert Flute (`tex 8`)*: Chebyshev `H1..H4` jet-deflection bore
      with velocity breath-pressure overblow (`vel > 64`), coupled diaphragm
      AM/pitch vibrato, constructive overblown H2 chiff, and 2-mode SSE TPT-SVF
      embouchure resonators.
    - *Cathedral Pipe Organ (`tex 9`)*: 8' Principal + 5 micro-detuned Werkprinzip
      ranks. Soft cues are one stopped 8' flute; big ones (osc2 mix above ~120) draw
      the principal chorus and a 4-pipe mixture that breaks back every octave, with
      levels set from recorded pipes. Speech chiff wind-puff, -4 c / 22 ms
      wind-chest scoop, and slow bellows breathing.
    - *Evolving Overtone Drone (`tex 14`)*: 6-partial C∞ crossfading
      choir partials + sweeping stereo formant filter (disjoint union layout,
      safe across `w1 == 5` presets).
    - *Sub Pulse & Warm Bass (`tex 4, 13`)*: constructive phase-locked mono core
      (`lo<150 = +1.000`) + punch pitch drop + H2–H4 analog warmth.
    - *JP-8000 Supersaw (`tex 10` / `w1 == 5`)*: 7-strand drifting stack with
      quadrature O2 lock (`V_PH2 = frac(V_AUX[0] + 0.25)`), anchored center strand,
      145 Hz Side HPF, and `>M86` sub taper.
    - *Arp Pulse (`tex 12`)*: zero-click 6 kHz 3.5 ms C2 smoothstep gating +
      8-step velocity accent + muted-pluck resonance.
    - *Noise Foley (`tex 11`) & Hybrid Hit (`tex 15`)*: 4-layer foley wind/grain
      engine with post-filter 85 Hz mono sub-thunder (`tex 11`), and Brass Slam +
      5-mode metallic anvil + 140→42 Hz Taiko sub-boom + crack/dust (`tex 15`).
  - **Single-pass 2× `HIIR-4c` oversampling + nonlinear filters & ADAA1:**
    - Equiripple 4-coeff polyphase allpass halfband (flat to 20 kHz, `-64.9 dB`
      from 28 kHz, so audible-band folds are rejected) wraps both the filter and waveshaper at 96 kHz.
    - `LP24`: transistor-style ZDF **4-pole nonlinear ladder**: each stage
      integrates `g*(sat(in) - sat(out))`, so bass below cutoff stays clean and
      distortion gathers around cutoff. Zavalishin bass compensation
      (`alpha = 0.90`), `k` capped `4.02`. Up to 4 voices share one 8-lane pass
      (`.Lfn_quad`), bit-identical to the solo loop. `LP12/BP/HP/Notch`: OTA-saturated, soft-damped **Oberheim-SEM Cytomic
      TPT SVF** (`k_min = 0.14` on BP/HP/Notch), with Hz-domain cutoff ramped at
      96 kHz.
    - **Conjugate 1st-order ADAA tube/tape waveshaper** (8-wide AVX2
      cancellation-free antiderivative form, static + 96 kHz live Grit macro slew,
      zero DC) and 11.5 Hz DF2T DC blocker.
  - **Expression & articulation:**
    - Exact `r32` exponential key-tracked decays/releases, 16-texture harmonic
      release damper, **`-96 dBFS` ramp-to-0 release tail**, RC (< 30 ms) & C1
      smoothstep (>= 30 ms) attacks, chord micro-onset stagger, click-free
      voice-steal exponential tail (`dsp_steal_lr`, `tau = 1.5 ms`), delayed-onset
      vibrato with per-voice rate jitter, 2-pole orthogonal Brownian micro-drift
      (`PR_GLIDE`), analog component tolerances, wired `PR_VEL_SENS` / `PR_PENV`,
      zero-zipper 96 kHz live macro slew (`tau = 20 ms`), and `dsp_tail = 432,000`
      (9.0 s).
- **Playing response (`dsp_fe_note_on`, `dsp_trigger_voicing`):** every note draws its
  own touch (±6 % velocity, ±9 % for strings, brass, choir and flute, moving level, brightness and attack together), envelope
  timing (±6 %; those players' attack times also vary by ±0.5 octaves, and by less beyond 0.15 s), intonation (up to ±3 cents for strings, brass, choir and flute;
  ±0.5 cent for fixed-pitch instruments), scoop depth (±35 %, ±100 % for bowed, blown and sung notes) and LFO start phase.
  Vibrato depth and speed wander during a note, vibrato sets in sooner or later per
  note, and held brass and flute drift by about a cent. Replaying a loaded cue live keeps the reverb, release
  tails and random state; loading another cue fades the old one over 8 ms. A key
  restruck while held releases its previous voice. `--render` stays deterministic.
  **Legato:** on strings, brass, choir and flute, a note played while exactly one other
  within an octave has been held for 0.1 s takes over from it: no bow, tongue or breath burst, a 30–90 ms
  attack, a short slide (up to 1 semitone) and a 60 ms fade of the note being left.
  Chords and pedalled notes keep full attacks. The new note goes straight to its held level, and both start
  3 dB down (`V_DUCK`), so the melody does not swell at each change. If the old key is still down after 0.3 s that note comes
  back, so chords built one note at a time stay whole; a drone under a melody gives way only to the first note.
  **Soft bowing:** below velocity 95 a string note still sounds at once but fills out over 0.6 s or more (up to 0.77 s around C4)
  (`V_FILL`, up to 6 dB lower at velocity 30 at the start). Not on pizzicato, slurred notes or cues that swell slowly.
  Above C3 they start as loud as before but swell to a higher level (`st_swell`), up to 5 dB more at velocity 30 from C4 up.
  **Trumpet bloom:** the same fill, over about 0.3 s: held notes end 2 dB above their start, 1 dB when loud. Short notes keep their level.
  **Trumpet release:** never faster than recorded trumpets, about 130 ms to -20 dB (`br_rel_min`), so back-to-back notes dip less.
  A tongued note shorter than 0.35 s rings longer, up to 0.6x the release rate under 0.15 s (`br_stac_max`).
  Once the key is up the fill stops where it is, for trumpets and soft strings, so a very short note does not swell as it ends.
  **Held notes:** below C4 a string section's level wanders more, by about 1.9 dB at C3 and below as in recorded
  sections, growing over the first second so short notes stay even. Brass vibrato follows the square of the
  depth: about 1 cent at preset depths, as in recordings, and unchanged at full depth. Horns use about twice that rule, up to the same maximum.
  **Touch range:** velocity 20 to 127 spans about 30 dB on piano and 3 dB on organ, 20 dB
  or more elsewhere. Low brass keeps its overtones when soft, so C2 spans about 15 dB.
  Soft trumpet and flute keep theirs too: breath pressure alone thins them, as in recordings.
  **Note endings:** `fe_tex_rel` scales each preset's release: flute, choir, organ and brass stop 1.7–2.5
  times sooner, harp rings 1.8 times longer. Piano keys from F♯6 up have no damper, as on a real
  piano, so they ring on after release.
  Flute and trumpet slurs dip a little: the new note starts lower (`leg_dk_wind`). Strings below C4 let the old note go sooner (`fc_leg_rel_lo`).
  **Short strokes:** a bowed string note let go within 0.15 s releases up to 3.5 times faster, as usual from 0.35 s (`st_stac_k`). Horns too, up to 1.8 times faster (`hn_stac_max`).
  **Expression:** MIDI CC11 turns the dry mix down on the General MIDI curve (`dsp_set_expr`), before the effects so tails ring on; CC121 resets it.
  **Half pedal:** CC64 from 32 to 95 lets a released piano note ring about four times longer; below 32 the dampers close fully, from 96 up notes are held (`dsp_set_half`).
  **Swell:** `dsp_set_swell` (mod wheel or key pressure, whichever is stronger) leans into held
  strings, brass, choir and flute: louder, with more bow, lip or breath effort and a deeper vibrato (`swell_vib`), over about 40 ms.
  **Piano ringing:** a held note falls fast at first, then its aftersound fades at about half
  the preset's decay rate (85 % from F5 up), about 35 dB down after 4 s at C4.
  **Plucked strings:** harp and plucked bass lose their first energy fast and their last slowly:
  the decay rate falls with the level, to 30 % (harp) or 11 % (bass) of its start.
  **Finding the pitch:** strings, brass, choir and flute start most notes a few cents flat and settle
  within 50–130 ms, by a different amount per note (0 to twice the average); less above C4, and not
  in legato or pizzicato.
  **Speaking time:** low organ pipes, horns, flutes (below C5) and voices speak more slowly than high ones. Around C4, brass
  and choir reach level in about 150 ms dry, as real players do; cues with an attack
  slower than 0.3–0.9 s fade out of this and keep their swell. Low brass speaks at most 1.4 times slower
  than the cue's attack, so no key seems silent. The three horns start
  almost in phase, so the section is at level from the start.
- **Throughput:** **`47.6–63.1× realtime`** single-voice packed (`54.0–62.9× RT`
  raw; `--bench --seconds 4`; 120 s sustained `p2937: 62.01× RT` packed), and
  **`25.8–37.3× RT`** 4-voice 10 s chord WAV render on `.raw` (`268.2–387.7 ms`
  incl. WAV I/O).

### Spatial FX & mastering bus (`src/fx.s`, `14,116 B` code, `3,764 B` `.rodata`, `508,352 B` `.bss`)

```
mix_buf (<= 96 frames × stereo float32 @ 48 kHz)
   │
   ├── Stage 1a: Native 48 kHz Bass-Safe 6-Tap Solina / Dimension-D Chorus
   │     └─ LR4 160 Hz bass-bypass → 6-lane AVX2 vgatherdps Hermite4 (CH_LEN=1440)
   │        → cancellation-free ADAA1 BBD → 240 Hz BW2 wet HPF → 16 kHz LP → Dim-D crossfeed
   │
   ├── Stage 1b: 24 kHz RE-201 Multi-Head Tape Echo (19-tap Blackman HB FIR, auto-gated)
   │     └─ DLY_LEN=24000, 90 Hz head-bump, 2x HIIR-4c ADAA1 magnetic hysteresis,
   │        golden-ratio stereo + RE-201 head-1, wow/flutter/azimuth, C1 ducking, 200 Hz Side HPF
   │
   ├── Stage 1.5: Native 48 kHz True-Stereo 4-Grain WSOLA Velvet Shimmer
   │     └─ 240 Hz BW2 HPF → 6-pole Chebyshev-II 8.2 kHz pre-AA → Niemitalo Opt-6p5o-2x
   │        (SHIM_GRAIN=3584, +12 st octave scaled per texture [20..100%], +7 st fifth on synthetic textures only) → 4-stage velvet AP → 11.5 kHz LP
   │
   ├── Stage 2: 48 kHz Scoring-Stage ER + Diffuser + 16-Line Split-Bank Prime FDN
   │     ├─ Per-cue room (`fx_rev_set_room`): T60 × texture scale (75% piano .. 180% organ),
   │     │  size = clamp(T60 / 2.8 s, 0.55, 1) scales all ER and FDN lengths; fixed until the next cue
   │     │  brass, choir, flute and organ: late tail 9 dB back while a note is held (it would cancel or double pure high notes), full on release
   │     ├─ Per-texture distance: reverb send × 100% (bass) .. 130% (piano) .. 240% (organ)
   │     ├─ Input = dry + chorus + tape echo, so repeats sit in the same room as the note
   │     ├─ 24-tap 3-zone AIR Lyndhurst / Abbey Road ER (6.52..74.40 ms at full size; 9.5/5.2/2.6 kHz LP;
   │     │  LR4 280 Hz ER Side monoizer) + shared 12–38 ms pre-delay
   │     ├─ 85 Hz HPF + 4-stage mod-gain cross-coupled stereo diffuser
   │     └─ 16-line split-bank prime FDN (Bank A [1181..2003], Bank B [2153..4019], 192 KiB),
   │        Hermite4 sine mod, paraunitary velvet scattering ([19..241]), 3-band proportional
   │        TPT shelving (290 Hz / 6.5 kHz + 14.5 Hz DC), LR4 275 Hz Late Side HPF + 330 Hz Mid shelf
   │
   ▼ Stages 3–4: 48 kHz Abbey Road / Sterling Mastering Console & Noise-Shaped Output
   NaN/Inf (±8.0) guard → 25 Hz BW2 sub HPF → M/S (LR4 185 Hz bass rescue + 2.8 kHz Side air)
   → 4-band Pultec/Sterling EQ (+0.9 dB @ 80 Hz, -1.4 dB @ 320 Hz, +1.4 dB @ 3.8 kHz, +2.6 dB @ 9.5 kHz)
   → singularity-free ADAA1 console + Thiran 0.5-samp AP + 250 Hz iron-core transformer + 10 Hz DC servo
   → 19 kHz BW2 LP → +1.5 dB
   → exact 48-tap ITU-R BS.1770-4 32-sample peak-hold lookahead limiter (-1.46 dBTP) + C2 ceiling
   → 2nd-order psychoacoustic noise-shaped TPDF dither w/ -110/-116 dBFS hysteresis auto-black gate
   → unbiased S16LE 48 kHz + scope/peak telemetry
```

All internal chorus, tape delay, WSOLA shimmer, diffuser, ER, scattering, and
16-line FDN rings run in **32-bit IEEE float** (`508,352 B` `.bss`, `~496.4 KiB`),
verified by `quality_lab.py --reverb-probe` (**3/3 PASS**: `8k/500 = 0.78–0.83`,
`decay_mono = 0.95–1.00`, `cepsZ = 4.4–5.0`, `IACC_Lm = 0.11–0.23`,
`NED500 = 0.93–1.26`).

---

**Program changes** (`--parts auto`): each instrument a channel takes, up to four, is its own pass, and a note is played by the pass for the instrument it was written under, so earlier notes ring out. A list that names cues keeps one per channel.

**Song timing** (parts mode of `--render --midi --parts` only). Slow parts speak late, so each slow part (bowed strings, brass, choir, flute, organ) is written into the mix early by its own lag, measured when the song is rendered: its cue plays the part's first note unheard and the lead is the time to get within 10 dB of the loudest (at most 400 ms). Struck and plucked parts have none. A connected note speaks sooner, so it is held back to start only about 60 ms early; note ends and the pedal keep their written time, and every note start varies by up to 15 ms, the same on each render. Held events wait in `perf_q`.

## Procedural preset library (`src/presets.s`, `src/preset_text.s`)

- `src/presets.s` (`1,036 B` code + `1,350 B` `.rodata`, `165 B` `.bss`): pure-integer
  procedural generator emitted by `tools/gen_presets.py` (verified byte-exact
  across all `163,840` record bytes + **116 guards** via `tools/gen_presets.py --check`),
  constructing any `40`-byte record on demand from 16-archetype and 16-feel tables
  plus a bijective 64×64 adjective/noun permutation locking preset `0000` to
  `"Amber Aperture"`.
- `src/preset_text.s` (Chunk 2, `26,366 B` raw / `7,761 B` packed): preserves all
  **672 strings** (16 feels, 64 adjectives, 64 nouns, 256 scenes, 256 textures)
  **100% verbatim** at `0x700000`, unpacked lazily only when text is queried.

---

## UI renderer, vector font & X11 client (`src/ui.s`, `src/font.s`, `src/x11.s`)

All UI code lives in **Chunk 1** (`0x600000`, `12,777 B` raw / `5,930 B` packed,
`22,080 B` static `.bss`) and is never loaded for CLI audio rendering:

- **Typography (`src/font.s`, generated by `tools/gen_fonts.py`):** 95 polyline
  glyphs (ASCII 32..126). `ui_text_ex` bends each stroke through its curve points
  with Hermite segments and draws it with a 4-wide SSE distance-based antialiased
  line (`.Laa`), which the scope trace reuses.
- **Studio console (`src/ui.s`):** static box, label and hit tables. One hit table
  serves click, hover and wheel. Colours are a 3-byte palette (chrome + 16 feel
  accents); secondary text keeps at least 4.5:1 contrast.
- **Level and scope:** `ui_meter` reads each block just before it goes to the player,
  after the drum kit is mixed in. It keeps a falling peak per
  channel and one peak held for 1.5 s.
- **Hover labels:** `ui_hover` records the action and index under the pointer; `.Lhints`
  maps each action to a text. `ui_tip_tick` shows it beside the control after half a second,
  and a click, key or wheel step hides it until the pointer moves to another control.
- **Cue list:** `ui_list` holds the visible cue ids: one feel, the whole library
  during a search, the favourites, or the 64 sounds nearest to `ui_anchor` (summed
  difference of the 32 sound parameters), narrowed by the sound filter. `.Lsync` rebuilds it only when one
  of those inputs changes and keeps the selection inside it.
- **Resizing (`src/x11.s`):** `.Lfit` centres the largest 8:5 frame in the window and
  `.Lscale` stretches canvas rows bilinearly. A checksum per canvas row skips rows
  the window already shows, so a playing frame sends little beyond the scope.
- **Audio while drawing:** one thread renders sound and draws. `.Lxw` never waits for
  a busy X server: while the socket is full it keeps rendering audio blocks. Exports
  run in a forked child, so they neither pause nor reset the live engine.
- **Song panel:** `ui.s` lists a folder with `getdents64` and fills `ui_spath`, `ui_sout`
  and `ui_sparts`. `x11.s` forks a low-priority child that calls `perf_render_midi`, as
  the command line does. The child counts frames in a shared page (`perf_prog`).
- **Lazy canvas + 1-scanline X11 streaming (`src/x11.s`, `1,846 B` code):**
  allocates the 1280×800 offscreen canvas lazily via anonymous `mmap` only on the
  first UI frame and streams scanlines via `PutImage` over `/tmp/.X11-unix/X<N>`
  using template X11 packets.

---

## Memory budget (measured)

| Consumer | Bytes | Kind |
|---|---:|---|
| `build/celluloid86` on disk (ELF + Stage-0 + Stage-1 + Chunks 0/1/2) | **40,838** | ELF file (`R E`, `39.9 KiB`) |
| `build/celluloid86.raw` on disk (unpacked static ELF) | **109,664** | ELF file (`107.1 KiB`) |
| Chunk 0 static `.bss` (`main` + `io` + `dsp` + `fx` + `audio` + `presets`) | **520,437** | `.bss` (`508,352 B` f32 FX + `9,876 B` DSP) |
| Chunk 1 static `.bss` (`ui` + `x11`, lazy-loaded for UI/shots only) | 22,080 | `.bss` |
| Steady-state `VmRSS` during `--bench` (`build/celluloid86`, `/proc`) | **644 KB** | Live resident set (`696 KB VmData`) |
| Steady-state `VmRSS` during `--bench` (`build/celluloid86.raw`, `/proc`) | **632 KB** | Live resident set (`520 KB VmData`) |
| Steady-state `VmRSS` during `--ui` (`celluloid86` / `.raw`, Xvfb) | **4,184 / 4,128 KB** | Incl. lazy 1280×800 canvas (`4,096 KB`) |
| Transient unpack peak `VmHWM` (`build/celluloid86`, `munmap`'d pre-`main`) | 20,096 KB | Temporary Stage-1 PAQ arena |

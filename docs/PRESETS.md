# The Preset Library

CELLULOID 86 ships **4,096 cues in 16 feels**. The library is feel-first: a
composer browses by the emotion of the scene, reads a precise scene sentence,
and gets a purpose-built synth patch that answers it.

## Taxonomy

- **16 feels**, indexed 0..15.
- **256 cues per feel**, indexed locally 0..255.
- Local index = `scene * 16 + texture`, where both `scene` and `texture` are
  0..15.
- Absolute cue index = `feel * 256 + local`. The table order follows this
  formula, so `--category 3 --track 17` is always preset `3*256 + 17 = 785`.

| # | Feel | Subtitle | Cue range |
|---:|---|---|---|
| 00 | AWE | scale, wonder, the sublime | 0000–0255 |
| 01 | DREAD | fear, foreboding, unease | 0256–0511 |
| 02 | GRIEF | loss, absence, letting go | 0512–0767 |
| 03 | TENDERNESS | intimacy, care, quiet love | 0768–1023 |
| 04 | NOSTALGIA | memory, youth, what remains | 1024–1279 |
| 05 | HOPE | resolve, first light, repair | 1280–1535 |
| 06 | HEROISM | courage, sacrifice, ascent | 1536–1791 |
| 07 | SUSPENSE | tension, pursuit, the edge | 1792–2047 |
| 08 | ROMANCE | longing, devotion, desire | 2048–2303 |
| 09 | MYSTERY | secrets, shadows, the unsaid | 2304–2559 |
| 10 | SOLITUDE | isolation, stillness, inward | 2560–2815 |
| 11 | FURY | rage, rupture, collision | 2816–3071 |
| 12 | REVERIE | dream, drift, weightless | 3072–3327 |
| 13 | MIRTH | play, mischief, delight | 3328–3583 |
| 14 | REVERENCE | sacred, solemn, eternal | 3584–3839 |
| 15 | TRIUMPH | catharsis, victory, homecoming | 3840–4095 |

## How a cue is described

Every cue has two layers of language:

1. **Name** — `adjective + noun` from a 64 × 64 pool, mapped bijectively
   across the 4,096 cues by `build_name_table()` using feel-affinity pools
   (`ADJ_FEELS` / `NOUN_FEELS`) with neighbor-repeat spacing, locking index
   `0000` to `"Amber Aperture"`.
2. **Scene description** — a capitalised, specific cinematic situation followed
   by an em dash and a lower-case sonic texture:

   ```
   First sunrise spilling over a frozen mountain ridge — wide felt piano with slow-rising upper harmonics.
   ```

   - 256 scene phrases in total (16 per feel).
   - 256 texture phrases in total (16 per feel, one per texture archetype).
   - Each feel pairs each of its 16 scenes with each of its 16 textures, giving
     256 unique combinations per feel and 4,096 unique descriptions overall.

### The 16 texture archetypes (index 0..15)

| Texture | Archetype | Typical engine / colour |
|---:|---|---|
| 0 | Felt Piano | Pluck/Keys, triangle + sine, stereo companions, wire stiffness `B`, velocity-LP wool hammer transient, 2-stage decay |
| 1 | String Ensemble | String Ensemble, Helmholtz slip-stick bowed saw + stereo companions, BP bow rosin burst, 5-7 Hz vibrato, light ensemble chorus |
| 2 | Glass Bells | FM glass/bell, pure sine modulator, inharmonic ratios, Carson AA index cap, detuned stereo pair, shimmer |
| 3 | FM Bells | FM bell, higher strike feedback, inharmonic ratios (`1.414/2.76/3.5`), 2-stage bell decay, delay |
| 4 | Sub Pulse | Sub Bass (mono-centered), phase-locked sub + warm H2/H3 harmonics, HPF-safe delay, low cutoff |
| 5 | Brass Swell | Analog Poly, phase-aligned `0.55 * saw_blep4 − 0.45 * brass_pm` lip-buzz horn core, rising bloom |
| 6 | Choir Pad | Choir/Pad, Rosenberg differentiated glottal pulse (`OQ=0.62`), pre-SVF 3-formant (`+F1 − F2 + F3`) vowel morph, aspiration BP |
| 7 | Plucked Harp | Pluck/Keys, triangle + warm 2nd/3rd harmonics with stiffness `B`, quick brightness decay, medium room |
| 8 | Breathy Flute | Analog Poly, hollow/sine, 50 ms BP breath-jet chiff, delayed 5–6 Hz vibrato |
| 9 | Cathedral Organ | Organ/Drone, 16' rank (drawn by the sub level, 0 is off) + balanced drawbar partials (Nyquist-muted), pipe drift, full sustain, FDN reverb |
| 10 | Supersaw | String Ensemble, stereo 7-saw supersaw (`2.25×` level norm, centered detune), wide chorus |
| 11 | Noise Texture | Hybrid Texture, 3-pole pink noise filter, resonant BP/Notch/soft-HP (`Q` capped safe) |
| 12 | Arp Pulse | Pluck/Keys, 25% pulse/square, chord-safe synced amp/filter gate + alternating +1 octave sine ping, tempo-synced delay |
| 13 | Warm Bass | Sub Bass (mono-centered), triangle/saw, warm H2/H3 harmonics, round filter, HPF-safe delay |
| 14 | Drone | Organ/Drone (organ drawbars decoupled), slow attack, smooth LP12/LP24 drift, huge FDN space |
| 15 | Hybrid Hit | Hybrid Texture, saw/square/noise, `[2.756, 5.404, 1.4142]` metallic strike partials, `PR_PENV` sub slam, big tail |

Acoustic archetypes (0-3, 5-9, 15) are voiced as instruments, not pads: struck
and plucked sounds have zero sustain, so a held note dies away; releases stop
with the damper, bow or breath and the room carries the tail; chorus, echo,
shimmer and pitch drift start near zero, so only the feel adds them, within caps.

`CUE_VOICES` in `tools/gen_presets.py` then makes a cue play its own texture
phrase: "pizzicato-like strings" are short plucks, "humming" choirs are closed
and small, chapel organs lose their upperwork, walking basses are fingered notes.
Rain, wind and surf cues drop their second oscillator and sub so mostly noise is
left, and the arp tempo follows the phrase, from slow mourning to racing fury.
Sub Pulse and Warm Bass draw on sine, triangle, square and saw oscillators, as analog
monosynths do, and speak at once. Harp harmonics are nearly pure tones.
Flutes differ in breath and overblowing, arps in wave and filter peak, small glass bells in how fast they fade.
Drones carry saw, square or pulse overtones shaped by the filter; the softest feels stay nearly pure.
Felt pianos differ by feel in hammer brightness, string tuning, damping and room.
Scenes swing twice as far on these three textures, which have few audible controls.
Every brass feel is one instrument, horn (`wave1` 2) or trumpet (3), and only four feels
are muted (`wave2` 7). Open trumpets hold a little under full pressure, as recorded ones do.
Organ and flute notes hold their level. Small organs leave the 16' stop (`sub`) undrawn.

The feel shifts each archetype across cutoff, resonance, drive, envelope,
detune, chorus, LFO, filter-env, and FX space: AWE/HOPE/MIRTH/TRIUMPH lift air
and openness; DREAD/GRIEF/MYSTERY/SOLITUDE soften upper cutoffs while keeping
articulation clear; FURY adds drive and edge; REVERENCE stretches the cathedral
release and FDN decay.

## The 40-byte preset record (synthesized procedurally)

Rather than storing a flat `163,840`-byte table, `src/presets.s` (`1,036 B` code
+ `1,254 B` `.rodata`, `165 B` `.bss`) deterministically synthesizes any
`40`-byte record on demand from compact archetype/feel tables (`pr_arch_tbl`,
`pr_cat_tbl`) emitted by `tools/gen_presets.py` (exact `163,840 / 163,840` byte
ASM↔Python parity verified with `--check`):

| Offset | Name | Size | Meaning |
|---:|---|---:|---|
| 0 | `PR_NAME_ID` | 2 | Name index 0..4095 (`adj = id & 63`, `noun = id >> 6`) |
| 2 | `PR_CAT` | 1 | Feel 0..15 |
| 3 | `PR_SCENE` | 1 | Scene phrase 0..15 inside the feel |
| 4 | `PR_TEXTURE` | 1 | Texture phrase / archetype 0..15 |
| 5 | `PR_ENGINE` | 1 | 0 Analog, 1 Strings, 2 FM, 3 Choir, 4 Pluck, 5 Sub Bass, 6 Organ, 7 Hybrid |
| 6 | `PR_WAVE1` | 1 | Main oscillator shape 0..7 |
| 7 | `PR_WAVE2` | 1 | Second oscillator shape 0..7 (FM ratio selector when `eng == 2`) |
| 8 | `PR_DETUNE` | 1 | Detune/spread 0..255 → 0..50 cents (centered for fundamental accuracy) |
| 9 | `PR_MIX` | 1 | Osc2 level / FM index |
| 10 | `PR_SUB` | 1 | Sub oscillator level (phase-locked on `eng == 5`) |
| 11 | `PR_NOISE` | 1 | Shaped noise/breath/rosin/hammer level |
| 12 | `PR_CUTOFF` | 1 | 0..255 → 30 Hz..19 kHz exponential (modulated in Hz at 96 kHz) |
| 13 | `PR_RESO` | 1 | 0..255 → `LP24` ladder `k ∈ [0..4.02]` or SVF `k >= 0.10/0.14` |
| 14 | `PR_FTYPE` | 1 | 0 LP24 (ZDF 4-pole NL ladder), 1 LP12, 2 BP, 3 HP, 4 Notch |
| 15 | `PR_DRIVE` | 1 | Asymmetric tube/tape saturation (`tanh_p54`) + H2 bias |
| 16 | `PR_ATTACK` | 1 | 0..255 → 2 ms..8 s (RC `<30 ms`, smoothstep S-curve `>=30 ms`) |
| 17 | `PR_DECAY` | 1 | 0..255 → 10 ms..6 s (exact `r32` exponential, key-tracked) |
| 18 | `PR_SUSTAIN` | 1 | Sustain level |
| 19 | `PR_RELEASE` | 1 | 0..255 → 20 ms..10 s (exact `r32` exp, harmonic damper, `-90 dBFS` ramp-to-0) |
| 20 | `PR_LFO_RATE` | 1 | 0..255 → 0.05..20 Hz (with per-voice rate jitter) |
| 21 | `PR_LFO_DEPTH` | 1 | Modulation depth (delayed-onset vibrato envelope) |
| 22 | `PR_LFO_SHAPE` | 1 | 0 sine, 1 triangle, 2 saw, 3 square, 4 S&H; 3 on texture 1 is tremolo bowing and on texture 9 an organ tremulant (per-archetype safe nibble table) |
| 23 | `PR_GLIDE` | 1 | Micro-drift scale (`0.5×..2.0×` 2-pole orthogonal Brownian pitch/filter/amp drift) |
| 24 | `PR_REVERB` | 1 | FDN reverb mix (`0..0.72`, then × the texture's distance, `100..240%`) and T60 (`0.60..8.50 s`, then × the texture's room scale, `75%` piano .. `180%` organ) |
| 25 | `PR_DELAY` | 1 | True stereo ping-pong tape delay mix & feedback |
| 26 | `PR_CHORUS` | 1 | 6-tap Solina ensemble chorus blend |
| 27 | `PR_SHIMMER` | 1 | Grain-free octave shimmer diffuser send |
| 28 | `PR_M_WARMTH` | 1 | DNA macro: Warmth (`p10/med/p90`: 64/119/240) |
| 29 | `PR_M_AIR` | 1 | DNA macro: Air (`23/136/187`) |
| 30 | `PR_M_GRIT` | 1 | DNA macro: Grit (`61/120/215`) |
| 31 | `PR_M_WIDTH` | 1 | DNA macro: Width (`18/147/219`) |
| 32 | `PR_M_MOTION` | 1 | DNA macro: Motion (`62/118/178`) |
| 33 | `PR_M_TENSION` | 1 | DNA macro: Tension (`70/134/213`) |
| 34 | `PR_M_SPACE` | 1 | DNA macro: Space (`33/136/194`) |
| 35 | `PR_M_BLOOM` | 1 | DNA macro: Bloom (`58/115/212`) |
| 36 | `PR_FENV_AMT` | 1 | Filter envelope depth 0..255 → 0..3 octaves |
| 37 | `PR_FENV_DECAY` | 1 | Filter envelope decay 0..255 → 12 ms..2.5 s |
| 38 | `PR_VEL_SENS` | 1 | Velocity-to-brightness (`0` = per-engine default; else `(b/255)*1.8*(vel-0.62)` oct) |
| 39 | `PR_PENV` | 1 | Pitch envelope (`0` = per-texture acoustic scoop/drop; else hi nibble semitones, lo nibble time `5 ms × 2^(n/4)`) |

### Wave shapes

| Value | Shape |
|---:|---|
| 0 | Sine (Remez deg-9, `-136.1 dB` max error) |
| 1 | Triangle (PolyBLAMP4) |
| 2 | Saw (PolyBLEP4) |
| 3 | Square (PolyBLEP4) |
| 4 | 25 % pulse (PolyBLEP4) |
| 5 | Stereo 7-saw supersaw (two mirrored 7-saw PolyBLEP4 banks) |
| 6 | Hollow: sine + 2nd harmonic (Choir uses Rosenberg glottal pulse `OQ=0.62`) |
| 7 | Saw + square hybrid (`0.5 * (saw + square)`, shared PolyBLEP4) |

### Timbre DNA macros

The eight UI knobs are **real, live-adjustable, and slew-limited (`tau = 20 ms`)**:
every preset's Warmth, Air, Grit, Width, Motion, Tension, Space, and Bloom bytes
are derived directly from its engine settings and recentered for clear visual
separation across the library. Drag any knob vertically in the UI (or pass
`--macros` on the CLI) to apply signed −100..+100 offsets in real time without
cutting voices or tails; double-click a knob or press <kbd>R</kbd> / `RESET` to
clear tweaks.

## Showcase cues (verbatim from `build/celluloid86 --list`)

| Cue | Feel | Description |
|---:|---|---|
| 0000 Amber Aperture | AWE | First sunrise spilling over a frozen mountain ridge — wide felt piano with slow-rising upper harmonics. |
| 0373 Hidden Horizon | DREAD | A lift descending past the floor that should not exist — muted brass swell with a threatening edge. |
| 0741 Winter Requiem | GRIEF | A daughter dialling a number she cannot delete — low brass swell bending into a sigh. |
| 0768 Gentle Bloom | TENDERNESS | A mother tucking a sleeping child under a quilt — intimate felt piano with warm wooden resonance. |
| 1066 Long Prism | NOSTALGIA | A cassette rewinding to the song from the school dance — wobbly supersaw washed in cassette saturation. |
| 1315 Gilded Pulse | HOPE | A student opening the envelope with a scholarship inside — clear FM bells ringing out over rooftops. |
| 1578 First Passage | HEROISM | A firefighter climbing the stairwell as the roof gives way — towering supersaw stacking fifths at full width. |
| 2027 Restless Current | SUSPENSE | A chess clock ticking down in a silent tournament hall — scratchy noise textures like static and footsteps. |
| 2133 Velvet Fragment | ROMANCE | Hands brushing in a bookshop between the poetry shelves — golden brass swell opening into a kiss. |
| 2389 Iron Lullaby | MYSTERY | A pawn ticket found inside a dead man's violin — muted brass swell with a sly harmonic turn. |
| 2560 Gentle Aperture | SOLITUDE | A lighthouse keeper eating dinner by the turning beam — bare felt piano with long spaces between notes. |
| 2937 Broken Pulse | FURY | A riot shield line advancing through tear gas — full organ roaring with every stop pulled out. |
| 3301 Glass Archive | REVERIE | Waking inside a painting where the paint is still wet — veiled brass swell rising like a waking thought. |
| 3328 Sacred Bloom | MIRTH | Children stealing apples from the mayor's walled orchard — bouncy felt piano skipping through playful intervals. |
| 3669 Velvet Keeper | REVERENCE | Incense rising through shafts of light in a temple — pipe-like brass swell filling a stone nave. |
| 4095 Burnished Nocturne | TRIUMPH | The last brick placed on a house built by the whole street — hybrid hit with brass and bells ringing into a long tail. |

## Exploring the library

```bash
./build/celluloid86 --list                       # all 4096 cues
./build/celluloid86 --list --category 5          # HOPE only
./build/celluloid86 --list --limit 20
./build/celluloid86 --list --category 11 | grep -i "organ\|brass\|riot"
./build/celluloid86 --show 2937
```

In the live UI, Left/Right steps through the 256 cues of the current feel, the
right-hand shelf shows 8 neighboring cues with one-line sonic excerpts, and
Space auditions the selected cue.

## Regenerating or verifying presets

`tools/gen_presets.py` is the deterministic authoring compiler for
`src/presets.s` (Chunk 2 `src/preset_text.s` holds the 672 verbatim strings).

```bash
python3 tools/gen_presets.py --check    # verify exact 163,840-byte ASM<->Python parity + 116 guards
python3 tools/verify_presets.py --bin build/celluloid86
```

## Coverage and QA (v3 hyperrealism release)

- 4,096 records, 16 feels × 256, 4,096 unique names, 4,096 unique descriptions,
  4,096/4,096 em-dash scene/texture splits (`tools/verify_presets.py` PASS).
- `tools/gen_presets.py --check`: **PASS** (`163,840 / 163,840` byte parity, 116 guards).
- Fuzz battery (176/176 valid renders across all 16 feels, all 16 textures ×2,
  all 8 engines × MIDI 12..120, chords, strums, macros ±100, and 12 s tails):
  **0 clips** (max peak `−1.38 dBFS`), **0 NaN/Inf/explosions**, max `|DC| 0.00004`.
- 16-texture LUFS spread (`verifier-audio`, AFTER3): **`11.32 → 6.35 LU`**
  (`−19.80..−13.45 LUFS`, `std 1.50 LU`); 16-feel chord LUFS **`−18.00..−9.71 LUFS`**
  (`std 1.86 LU`).
- 48-render QA benchmark (`tools/quality_lab.py`): chord true peak max **`+0.43 → −1.34 dBTP`**,
  chord `<150 Hz` correlation median **`0.863 → 0.948`**, chord `max |Δx|`
  **`0.90 → 0.37`**, `tail_ceps_z` median **`14.34 → 10.28`**, single-note aliasing
  median **`−62.6 → −94.0 dBc`**.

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
   Standing on a rain-soaked platform after the last train — wide felt piano with slow-rising upper harmonics.
   ```

   - 256 scene phrases in total (16 per feel).
   - 256 texture phrases in total (16 per feel, one per texture archetype).
   - Each feel pairs each of its 16 scenes with each of its 16 textures, giving
     256 unique combinations per feel and 4,096 unique descriptions overall.

### The 16 texture archetypes (index 0..15)

| Texture | Archetype | Typical engine / colour |
|---:|---|---|
| 0 | Felt Piano | Pluck/Keys, triangle + sine, stereo companions, two-stage decay, hammer transient |
| 1 | String Ensemble | String Ensemble, detuned saws + stereo companions, slow swell, chorus |
| 2 | Glass Bells | FM glass/bell, sine carriers, coherent strike, index envelope, long shimmer tail |
| 3 | FM Bells | FM bell, higher index, two-stage bell decay, delay |
| 4 | Sub Pulse | Sub Bass, sine/triangle, 2nd/3rd harmonics, strong sub, low cutoff |
| 5 | Brass Swell | Analog Poly, saw/pulse, rising attack, drive |
| 6 | Choir Pad | Choir/Pad, hollow waves, two moving vowel formants, breath noise, long release |
| 7 | Plucked Harp | Pluck/Keys, triangle pluck, two-stage decay, medium room |
| 8 | Breathy Flute | Analog Poly, hollow/sine, low-pass, noise, vibrato |
| 9 | Cathedral Organ | Organ/Drone, drawbar partials (2nd–4th harmonics), full sustain, FDN reverb |
| 10 | Supersaw | String Ensemble, stereo 7-saw supersaw, wide detune, chorus |
| 11 | Noise Texture | Hybrid Texture, heavy noise, resonant BP/HP/notch |
| 12 | Arp Pulse | Pluck/Keys, 25% pulse/square, chord-safe synced amp/filter gate + alternating +1 octave sine ping, delay |
| 13 | Warm Bass | Sub Bass, triangle/saw, 2nd/3rd harmonics, round filter, short release |
| 14 | Drone | Organ/Drone, hollow/supersaw, drawbars, very slow attack, huge space |
| 15 | Hybrid Hit | Hybrid Texture, saw/square/noise, inharmonic metallic partial, short decay, big tail |

The felt-piano-ready feel bends the same archetype differently: AWE opens its
cutoff and reverb; DREAD detunes and darkens it; FURY adds drive; MIRTH shortens
the envelope and raises cutoff; REVERENCE stretches the release.

## The 40-byte preset record

`src/presets.s` stores 4,096 records of 40 packed bytes (`preset_table`):

| Offset | Name | Size | Meaning |
|---:|---|---:|---|
| 0 | `PR_NAME_ID` | 2 | Name index 0..4095 (`adj = id & 63`, `noun = id >> 6`) |
| 2 | `PR_CAT` | 1 | Feel 0..15 |
| 3 | `PR_SCENE` | 1 | Scene phrase 0..15 inside the feel |
| 4 | `PR_TEXTURE` | 1 | Texture phrase / archetype 0..15 |
| 5 | `PR_ENGINE` | 1 | 0 Analog, 1 Strings, 2 FM, 3 Choir, 4 Pluck, 5 Sub Bass, 6 Organ, 7 Hybrid |
| 6 | `PR_WAVE1` | 1 | Main oscillator shape 0..7 |
| 7 | `PR_WAVE2` | 1 | Second oscillator shape 0..7 |
| 8 | `PR_DETUNE` | 1 | Detune/spread 0..255 → 0..50 cents |
| 9 | `PR_MIX` | 1 | Osc2 level / FM index |
| 10 | `PR_SUB` | 1 | Sub oscillator level |
| 11 | `PR_NOISE` | 1 | Noise/breath level |
| 12 | `PR_CUTOFF` | 1 | 0..255 → 30 Hz..19 kHz exponential |
| 13 | `PR_RESO` | 1 | 0..255 → Q 0.6..~18.6 |
| 14 | `PR_FTYPE` | 1 | 0 LP24, 1 LP12, 2 BP, 3 HP, 4 Notch |
| 15 | `PR_DRIVE` | 1 | Saturation/drive amount |
| 16 | `PR_ATTACK` | 1 | 0..255 → 2 ms..8 s |
| 17 | `PR_DECAY` | 1 | 0..255 → 10 ms..6 s |
| 18 | `PR_SUSTAIN` | 1 | Sustain level |
| 19 | `PR_RELEASE` | 1 | 0..255 → 20 ms..10 s |
| 20 | `PR_LFO_RATE` | 1 | 0..255 → 0.05..20 Hz |
| 21 | `PR_LFO_DEPTH` | 1 | Modulation depth |
| 22 | `PR_LFO_SHAPE` | 1 | 0 sine, 1 triangle, 2 saw, 3 square, 4 S&H |
| 23 | `PR_GLIDE` | 1 | Analog pitch-drift amount (slow random per-voice drift, not portamento) |
| 24 | `PR_REVERB` | 1 | Reverb mix |
| 25 | `PR_DELAY` | 1 | Ping-pong delay mix |
| 26 | `PR_CHORUS` | 1 | Chorus/ensemble amount |
| 27 | `PR_SHIMMER` | 1 | Air/shimmer shelf send |
| 28 | `PR_M_WARMTH` | 1 | DNA macro: Warmth |
| 29 | `PR_M_AIR` | 1 | DNA macro: Air |
| 30 | `PR_M_GRIT` | 1 | DNA macro: Grit |
| 31 | `PR_M_WIDTH` | 1 | DNA macro: Width |
| 32 | `PR_M_MOTION` | 1 | DNA macro: Motion |
| 33 | `PR_M_TENSION` | 1 | DNA macro: Tension |
| 34 | `PR_M_SPACE` | 1 | DNA macro: Space |
| 35 | `PR_M_BLOOM` | 1 | DNA macro: Bloom |
| 36 | `PR_FENV_AMT` | 1 | Filter envelope depth 0..255 → 0..3 octaves |
| 37 | `PR_FENV_DECAY` | 1 | Filter envelope decay 0..255 → 12 ms..2.5 s |
| 38 | `PR_VEL_SENS` | 1 | Velocity-to-brightness 0..255 → 0..1.8 octaves |
| 39 | `PR_PENV` | 1 | Pitch envelope: hi nibble semitones (0..15), lo nibble time = 5 ms × 2^(n/4) |

Bytes 36–39 were appended after the original 36-byte layout, so every
parameter, macro, and record index is backward compatible. The synthesis engine
uses the same bytes: `PR_DETUNE` is applied symmetrically (osc1 half the
detune below the note, osc2 half above), `PR_RELEASE` also sets the FDN reverb
decay, and `PR_CUTOFF` also sets the reverb's high-frequency damping.

### Parameter mappings

```
attack  s  = 0.002 + (b/255)^2 * 8.0
decay   s  = 0.010 + (b/255)^2 * 6.0
release s  = 0.020 + (b/255)^2 * 10.0
cutoff  Hz = 30 * 2^(b/255 * 9.35)          (30 Hz .. ~19 kHz)
reso    Q  = 0.6 + (b/255)^2 * 18           (0.6 .. ~18.6)
lfo     Hz = 0.05 * 2^(b/255 * 8.64)        (0.05 .. 20 Hz)
detune  c  = (b/255) * 50                  (0 .. 50 cents)
fenv   oct = (b/255) * 3.0
fenv dec s = 0.012 + (b/255)^2 * 2.5
vel sens   = (b/255) * 1.8 * (velocity - 0.62)   (octaves of cutoff)
penv       = 2^(hi_nibble/12) decaying in 0.005 * 2^(lo_nibble/4) s
```

Engine trims: FM ×1.15 cutoff, organ ×1.10, sub bass ×0.75.

The filter modulation is applied in octaves (`g * 2^mod`) from three summed
sources: the closing filter envelope (starts at `PR_FENV_AMT`, decays with
`PR_FENV_DECAY`), the velocity offset, and the LFO filter sweep. The pitch
envelope starts above the note and decays to unison, giving plucks, basses and
hits their attack thump. `PR_GLIDE` drives a slow smoothed random drift of a
few cents per voice.

FM engines use `PR_WAVE2` to choose the modulator ratio from the inharmonic
table `1.0, 1.5, 2.0, 2.76, 3.5, 4.0, 1.414, 0.5`, giving glassy or bell-like
partials instead of only harmonic tones. FM carrier and modulator start in
coherent phase, and the modulation index follows velocity and a decaying
envelope for a clean strike. String and choir engines add a **stereo pair of
detuned companions** around the note (0.78 main + 0.42 per side at ±0.70 ×
detune) when not using the supersaw wave. Pluck/Keys adds a piano-like stereo
companion pair (0.8 main + 0.32 per side at ±0.35 × detune), a two-stage
decay, and a hammer transient; FM bells also use the two-stage decay. Choir/Pad
mixes two moving vowel-formant resonators into the filter path. Organ/Drone
adds drawbar partials at 2nd/3rd/4th harmonic (0.30/0.20/0.12); Sub Bass adds
2nd/3rd harmonics (0.22/0.10); Hybrid Texture adds an inharmonic partial at
2.76× (0.16). Per-engine loudness trims (`engine_trim`) keep the 16 textures
at a matched level.

### Wave shapes

| Value | Shape |
|---:|---|
| 0 | Sine |
| 1 | Triangle |
| 2 | Saw (PolyBLEP) |
| 3 | Square (PolyBLEP) |
| 4 | 25 % pulse (PolyBLEP) |
| 5 | Stereo 7-saw supersaw (two mirrored 7-saw banks) |
| 6 | Hollow: sine + 2nd harmonic |
| 7 | Saw + square hybrid |

### Timbre DNA macros

The eight UI knobs are **real and live-adjustable**: every preset's Warmth,
Air, Grit, Width, Motion, Tension, Space, and Bloom bytes are derived from its
actual engine settings (stretched monotonically across ~18–246 for clear visual
separation) with a feel-level bias. Drag any knob vertically in the UI (or pass
`--macros` on the CLI) to apply signed −100..+100 offsets in real time without
cutting voices or tails; double-click a knob or press <kbd>R</kbd> / `RESET` to
clear tweaks.

## Showcase cues

| Cue | Feel | Description |
|---:|---|---|
| 0000 Amber Aperture | AWE | First sunrise spilling over a frozen mountain ridge — wide felt piano with slow-rising upper harmonics. |
| 0373 Drowned Signal | DREAD | A lift descending past the floor that should not exist — muted brass swell with a threatening edge. |
| 0741 Winter Requiem | GRIEF | A daughter dialling a number she cannot delete — low brass swell bending into a sigh. |
| 0768 Pearl Keeper | TENDERNESS | A mother tucking a sleeping child under a quilt — intimate felt piano with warm wooden resonance. |
| 1066 Fading Compass | NOSTALGIA | A cassette rewinding to the song from the school dance — wobbly supersaw washed in cassette saturation. |
| 1315 First Tide | HOPE | A student opening the envelope with a scholarship inside — clear FM bells ringing out over rooftops. |
| 1578 Iron Choir | HEROISM | A firefighter climbing the stairwell as the roof gives way — towering supersaw stacking fifths at full width. |
| 2027 Restless Hourglass | SUSPENSE | A chess clock ticking down in a silent tournament hall — scratchy noise textures like static and footsteps. |
| 2133 Quiet Sapphire | ROMANCE | Hands brushing in a bookshop between the poetry shelves — golden brass swell opening into a kiss. |
| 2389 Black Vessel | MYSTERY | A pawn ticket found inside a dead man's violin — muted brass swell with a sly harmonic turn. |
| 2560 Silent Passage | SOLITUDE | A lighthouse keeper eating dinner by the turning beam — bare felt piano with long spaces between notes. |
| 2937 Broken Pulse | FURY | A riot shield line advancing through tear gas — full organ roaring with every stop pulled out. |
| 3301 Azure Lullaby | REVERIE | Waking inside a painting where the paint is still wet — veiled brass swell rising like a waking thought. |
| 3328 Winter Serenade | MIRTH | Children stealing apples from the mayor's walled orchard — bouncy felt piano skipping through playful intervals. |
| 3669 Crystal Vigil | REVERENCE | Incense rising through shafts of light in a temple — pipe-like brass swell filling a stone nave. |
| 4095 Gilded Symphony | TRIUMPH | The last brick placed on a house built by the whole street — hybrid hit with brass and bells ringing into a long tail. |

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

## Regenerating or editing presets

`tools/gen_presets.py` is the deterministic asset compiler for
`src/presets.s` and `src/preset_text.s`. It is an authoring tool, not part of
the build or runtime.

```bash
python3 tools/gen_presets.py            # rewrites src/presets.s + src/preset_text.s
python3 tools/gen_presets.py --check    # validation only (writes nothing)
```

Key structures inside the generator:

- `FEELS`: 16 dicts with `name`, `sub`, 16 `scenes`, and 16 `textures`.
- `ADJECTIVES` / `NOUNS`: 64 entries each.
- `ARCHETYPES`: 16 dicts with engine, wave, filter, envelope, LFO and FX settings.
- `CAT_MODS`: per-feel deltas in parameter-byte units.
- Scene variation is deterministic and coherent: `scene_character()` derives
  correlated brightness, space, motion and weight axes from the feel and scene,
  then adds only a ±1 micro-variation, so cues vary musically instead of jumping
  randomly. `ARCHETYPES` and `CAT_MODS` were retuned with the engine's per-engine
  loudness trims and stereo FX.

The generator validates and fails loudly on:

- wrong feel/archetype/texture counts;
- scene phrases outside 35–65 characters, not capitalised, with final
  punctuation, or containing non-ASCII bytes;
- texture phrases outside 30–65 characters, not lower-case, with a final
  period, or non-ASCII;
- duplicate phrases, names, or descriptions;
- parameter bytes outside 0..255;
- missing engine, wave, filter, or LFO variety.

After regenerating, run `make` and `make check`. Build requirements stay
unchanged; the checked-in `.s` files are the source of truth.

## Coverage and QA

- 4,096 records, 16 feels × 256.
- 4,096 unique names, 4,096 unique descriptions (exact and case-insensitive).
- 256 scene phrases + 256 texture phrases = 512 authored fragments.
- All 8 engines, 8 wave shapes (on both oscillators), 5 filter types, and 5 LFO
  shapes are used.
- 4,096-preset DSP sweep at 1.5 s, C4, velocity 110: **0 silent patches, 0
  samples at ±32767**; RMS p5/median/p95 −22.68/−18.24/−13.82 dBFS, min/max
  −28.76/−10.86 dBFS; peak min/median/max −19.51/−6.17/−0.54 dBFS (hottest:
  preset 1059). Feel medians span −19.69 to −17.16 dBFS and texture medians
  span −22.37 to −14.85 dBFS.
- 31-preset `tools/quality_lab.py --sweep` (3 s each, all 16 feels): **31/31
  pass**; stereo correlation min −0.07 / median +0.62 / max +0.98, width
  0.02–1.07 (median 0.38), gate-delta ratio max 2.30 (preset 3308 rhythmic Arp
  Pulse; hard limit 2.5); 16-note chords on presets 0, 2937, 4095, and 1578
  peak at −0.46 to −0.34 dBFS with 0 samples at ±32767.

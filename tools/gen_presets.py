#!/usr/bin/env python3
"""CELLULOID 86 — preset library asset compiler.

This deterministic build-time tool authors the 4,096-preset library and emits
two pure-assembly sources that are committed to the repository:

    src/presets.s       packed 4,096 x 40-byte preset table + globals
    src/preset_text.s   feel names, 512 scene/texture phrases, name pools and
                        the pure x86-64 runtime lookup/formatting routines

It is NOT needed to build CELLULOID 86.  The synthesizer itself contains no
Python, no C, no libc: only the generated x86-64 assembly is linked.

Library layout (binding contract: include/celluloid.inc):
    index = category*256 + scene*16 + texture
    category 0..15 in FEELS order
    scene 0..15, texture 0..15 match the 16 timbre archetypes
    each preset carries a unique name (64 adjectives x 64 nouns bijection)
    and a unique scene-feel description: "<scene> — <texture>."
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# ---------------------------------------------------------------------------
# 1. THE SIXTEEN FEELS
#    Scene phrases are specific cinematic moments. Texture phrases describe
#    the sound of archetype 0..15 tuned to that feel.  All ASCII, no double
#    quotes, no backslashes, no final punctuation.
# ---------------------------------------------------------------------------
FEELS = [
    {
        "name": "AWE",
        "sub": "scale, wonder, the sublime",
        "scenes": [
            "First sunrise spilling over a frozen mountain ridge",
            "A whale surfacing beside a lantern-lit research boat",
            "Standing under the dome of a silent desert planetarium",
            "The first glimpse of El Dorado through broken clouds",
            "A child seeing the ocean for the first time at dawn",
            "Aurora ribbons unfolding above a sleeping base camp",
            "Monks watching a total eclipse from a stone courtyard",
            "An astronaut lifting her visor to an unbroken horizon",
            "Migrating cranes crossing a vast copper-coloured moon",
            "A lone sail crossing an inland sea at first light",
            "Temple bells answering thunder across a mountain valley",
            "Walking through a redwood grove after centuries of rain",
            "The camera rises above the clouds to reveal a hidden city",
            "A thousand paper lanterns released over a black river",
            "The ocean drawing back to reveal a glass-smooth tidal floor",
            "Two travellers cresting a dune to find a sea of stars",
        ],
        "textures": [
            "wide felt piano with slow-rising upper harmonics",
            "panoramic strings opening like a sunrise",
            "pristine glass bells ringing in distant canyons",
            "luminous FM bells drifting across a night sky",
            "deep sub pulse breathing beneath the floor",
            "slow brass swell widening into gold",
            "wordless choir rising through cathedral air",
            "harp arpeggios scattering like light on water",
            "breathy flute floating over an open valley",
            "cathedral organ blooming into full air",
            "vast supersaw haze glowing at the edges",
            "wind-swept noise textures and distant thunder",
            "rippling arp pulse climbing toward the light",
            "rounded warm bass cradling the whole sky",
            "endless drone with faint overtone choirs",
            "hybrid orchestral hit followed by shimmering dust",
        ],
    },
    {
        "name": "DREAD",
        "sub": "fear, foreboding, unease",
        "scenes": [
            "Footsteps following you through an empty parking garage",
            "The basement light dies just as the door clicks shut",
            "A hospital corridor where every clock has stopped",
            "Something breathing under the floorboards of a rented house",
            "The last village before the forest goes completely dark",
            "A baby monitor picking up a voice from another room",
            "Fog swallowing the headlights on a coastal cliff road",
            "A lift descending past the floor that should not exist",
            "Cold fingers testing the lock of a cabin in the woods",
            "Muddy footprints leading from the lake to your porch",
            "The mine shaft elevator dropping faster than it should",
            "A jury reading a verdict nobody in the room believes",
            "Static on the radio spelling out your childhood street",
            "The scarecrow turning its head after the field goes black",
            "A shadow waiting at the end of a flooded underpass",
            "The countdown freezing at one on every screen in the city",
        ],
        "textures": [
            "felt piano detuned into damp, uneasy harmonics",
            "tremolo strings tightening like a held breath",
            "glass bells struck slowly with hair-thin cracks",
            "hollow FM bells tolling in an unlit room",
            "sub pulse throbbing just below hearing",
            "muted brass swell with a threatening edge",
            "hushed choir murmuring under the floor",
            "harp harmonics bent into uneasy half-steps",
            "breathy flute dissolving into cold air",
            "sour cathedral organ swelling in minor seconds",
            "supersaw smeared into a suffocating fog",
            "scraping noise textures and distant footsteps",
            "irregular arp pulse like something approaching",
            "cavernous warm bass pressing on the chest",
            "low drone with slow metallic breathing",
            "hybrid hit that decays into rising static",
        ],
    },
    {
        "name": "GRIEF",
        "sub": "loss, absence, letting go",
        "scenes": [
            "Folding a father's coat and placing it in the wardrobe",
            "The empty chair at the table on the first Christmas",
            "Scattering ashes from the headland where she grew up",
            "A voicemail saved for three years and played again",
            "Clearing a childhood bedroom one box at a time",
            "Two cups on the counter and only one is warm",
            "Rain on the windshield after leaving the funeral",
            "The dog waiting by the door long after the car leaves",
            "A hospital bracelet kept in a jewellery box",
            "Walking past the house where you both used to live",
            "The last letter arrives months after the postmark",
            "A widower setting two places out of habit",
            "Tears finally arriving at a bus stop in the rain",
            "The garden she planted coming back in bloom without her",
            "A daughter dialling a number she cannot delete",
            "Lights going out one window at a time on the old street",
        ],
        "textures": [
            "broken felt piano with soft unresolved chords",
            "solo strings leaning into a slow descending line",
            "glass bells ringing thin and far away",
            "fragile FM bells fading before they resolve",
            "sub pulse like a heartbeat slowly calming",
            "low brass swell bending into a sigh",
            "lonely choir humming through closed lips",
            "plucked harp notes falling like quiet tears",
            "hollow flute carrying a single held note",
            "small chapel organ breathing in a cold room",
            "pale supersaw drifting behind a closed door",
            "soft noise like rain against an attic window",
            "slow arp pulse losing its footing",
            "warm bass holding a low, patient chord",
            "grief drone with a slow-beating minor third",
            "hybrid hit swallowed by a long empty tail",
        ],
    },
    {
        "name": "TENDERNESS",
        "sub": "intimacy, care, quiet love",
        "scenes": [
            "A mother tucking a sleeping child under a quilt",
            "Lacing a partner's boots before a long winter walk",
            "Two mugs shared on a fire escape at midnight",
            "A nurse holding a newborn's hand through the incubator",
            "Brushing a daughter's hair before her first recital",
            "An old couple dancing in the kitchen without music",
            "A boyfriend learning to braid her hair by video call",
            "Feeding a stray cat on the fire stairs every morning",
            "A son adjusting his mother's scarf at the station",
            "Reading a chapter aloud until the lamp burns low",
            "A hand written on a steamed-up cafe window",
            "Wrapping a small gift in yesterday's newspaper",
            "Two foreheads resting together on a crowded train",
            "A gardener tying a ribbon around a sapling",
            "A friend sleeping on the floor beside a sickbed",
            "An elderly man putting his wife's gloves in his pocket",
        ],
        "textures": [
            "intimate felt piano with warm wooden resonance",
            "soft string ensemble breathing closely together",
            "tiny glass bells catching afternoon light",
            "sweet FM bells like a music box at dusk",
            "gentle sub pulse warm as a heartbeat",
            "mellow brass swell with a brushed, rounded edge",
            "close choir pad humming in a small room",
            "plucked harp notes arranged like a lullaby",
            "airy flute tracing a simple, caring melody",
            "parlour organ with soft pipes and a gentle tremolo",
            "rounded supersaw wrapped in cotton warmth",
            "soft noise like a blanket pulled up to the chin",
            "tender arp pulse rocking back and forth",
            "round warm bass supporting every step",
            "slow drone glowing like a night-light",
            "soft hybrid hit with a long, embracing tail",
        ],
    },
    {
        "name": "NOSTALGIA",
        "sub": "memory, youth, what remains",
        "scenes": [
            "A Super 8 reel finding summer 1987 in a shoebox",
            "The smell of sunscreen on a boardwalk arcade",
            "A cassette rewinding to the song from the school dance",
            "Riding bikes past the cinema on the last day of term",
            "Grandad's shed with every tool still in its place",
            "The pool hall where everyone knew your first name",
            "Watching the old town from a train leaving for good",
            "The family camcorder blinking PLAY on a rainy Sunday",
            "A dial tone from the kitchen phone after midnight",
            "The corner shop that still sells your favourite sweets",
            "Fireflies over the wheat field behind your first house",
            "A mixtape labelled in handwriting you still recognise",
            "The last drive-in screen flickering before demolition",
            "Childhood photographs developing in a darkroom tray",
            "A school choir practising in a hall that smells of chalk",
            "The same tram seat you always chose at seventeen",
        ],
        "textures": [
            "felt piano with tape wobble and dusty harmonics",
            "warm string ensemble filtered like an old film",
            "glass bells skipping like a worn music box",
            "sleepy FM bells drifting through a car radio",
            "soft sub pulse like a distant bassline on vinyl",
            "muted brass swell from a parade two streets away",
            "hazy choir pad bleeding through a bedroom wall",
            "plucked harp glissando remembered in slow motion",
            "breathy flute melody heard from a summer window",
            "small organ carrying a Sunday matinee melody",
            "wobbly supersaw washed in cassette saturation",
            "vinyl crackle and soft noise like rain on a caravan roof",
            "gentle arp pulse caught between two radio stations",
            "round warm bass glowing like a dashboard light",
            "wistful drone with a slow tape-echo heartbeat",
            "hybrid hit that rings like a locker slamming in 1994",
        ],
    },
    {
        "name": "HOPE",
        "sub": "resolve, first light, repair",
        "scenes": [
            "The first green shoot breaking through scorched earth",
            "Neighbours rebuilding a bridge after the floodwater falls",
            "A student opening the envelope with a scholarship inside",
            "Dawn breaking over a city after the longest blackout",
            "A boat rowing toward harbour through the last of the storm",
            "A doctor saying she is going to make it in the hallway",
            "A runner crossing the finish line months after surgery",
            "The first train leaving a town that was cut off by snow",
            "Planting saplings along the street that burned last summer",
            "A letter of acceptance taped to a fridge door",
            "Sunlight returning to the valley after a week of rain",
            "A choir finding the harmony on the final chorus",
            "The lights coming back on across the whole housing estate",
            "A father teaching his son to ride without training wheels",
            "Ships sounding their horns as the harbour reopens",
            "A clasped hand pulling you up onto the final ledge",
        ],
        "textures": [
            "open felt piano climbing with quiet confidence",
            "strings rising together in a warm major swell",
            "bright glass bells signaling a new morning",
            "clear FM bells ringing out over rooftops",
            "rising sub pulse steady as a second chance",
            "brass swell lifting the whole horizon",
            "choir pad opening into a wide, golden chord",
            "harp arpeggios climbing like sunlight on stairs",
            "hopeful flute leading a bright, simple theme",
            "chapel organ blooming in full major harmony",
            "radiant supersaw rising with wide-open filters",
            "clearing noise textures with birdsong and wind",
            "ascending arp pulse gathering momentum",
            "warm bass walking forward with purpose",
            "lifting drone with slow-blooming fifths",
            "hybrid hit turning into a bright, ringing tail",
        ],
    },
    {
        "name": "HEROISM",
        "sub": "courage, sacrifice, ascent",
        "scenes": [
            "A lone rider setting out before the pass closes",
            "The squad holding the ridge until the last signal flare",
            "A firefighter climbing the stairwell as the roof gives way",
            "The captain steering the ship straight into the storm",
            "A swordsman stepping forward with shield raised",
            "One pilot staying on the radio while the others land",
            "A runner taking the baton after a fall on the final leg",
            "The village militia standing shoulder to shoulder at the gate",
            "A mountaineer cutting the rope and reaching for the summit",
            "The young queen refusing to leave her people behind",
            "Rescue boats crossing a black sea toward the distress flare",
            "A boxer rising from the mat at the count of eight",
            "The last defender on the wall as the bells sound",
            "A surgeon beginning the impossible operation at dawn",
            "An engineer sprinting through the tunnel to close the valve",
            "The flag bearer leading the survivors out of the smoke",
        ],
        "textures": [
            "bold felt piano with low octaves and a firm pulse",
            "full string ensemble driving forward in unison",
            "bright glass bells ringing like a call to arms",
            "heroic FM bells over a rising brass-like shimmer",
            "sub pulse kicking like a war drum",
            "wide brass swell rising to a blazing peak",
            "massed choir chanting a slow, noble theme",
            "harp arpeggios sweeping upward behind the brass",
            "flute and breathy brass trading a bold call",
            "grand organ rolling through a hall of stone",
            "towering supersaw stacking fifths at full width",
            "smoke-clearing noise textures and distant thunder",
            "relentless arp pulse marching toward the ridge",
            "muscular warm bass anchoring every stride",
            "deep heroic drone with a rising fifth",
            "hybrid orchestra hit with a ringing anvil tail",
        ],
    },
    {
        "name": "SUSPENSE",
        "sub": "tension, pursuit, the edge",
        "scenes": [
            "A safecracker counting clicks while the guard patrols",
            "The detective noticing the one detail that does not fit",
            "A bomb hidden under a stadium seat with two minutes left",
            "Headlights closing in on a cyclist on a mountain switchback",
            "A sniper breathing slowly behind a curtain of rain",
            "The password rejected once, twice, on a locked terminal",
            "A spy smiling across a banquet table while the toast begins",
            "The surgeon watching the monitor as the rhythm changes",
            "Footsteps on the fire escape two floors below",
            "A jury foreman pausing before reading the verdict",
            "The rope bridge swaying above a river of white water",
            "A hostage negotiator watching the timer reach one minute",
            "The witness hesitating before pointing at the man in the dock",
            "A getaway car idling as the bank alarm begins to wail",
            "A chess clock ticking down in a silent tournament hall",
            "The pilot watching a warning light begin to flicker",
        ],
        "textures": [
            "sparse felt piano notes placed like careful footsteps",
            "tight tremolo strings circling a held pitch",
            "glass bells chiming at irregular, anxious intervals",
            "dry FM bells ticking like a device counting down",
            "quick sub pulse under the floor, never resting",
            "clipped brass swell with a razor-thin edge",
            "whispering choir pad waiting for a cue",
            "harp harmonics plucked in uneasy patterns",
            "thin breathy flute holding a suspended note",
            "held organ cluster that refuses to resolve",
            "filtered supersaw creeping forward in the dark",
            "scratchy noise textures like static and footsteps",
            "jittery arp pulse chasing its own tail",
            "tense warm bass ticking against the barline",
            "nervous drone beating in semitones",
            "sharp hybrid hit followed by a silenced room",
        ],
    },
    {
        "name": "ROMANCE",
        "sub": "longing, devotion, desire",
        "scenes": [
            "A slow dance on a rooftop as the city lights blur",
            "Two strangers sharing an umbrella on a Paris corner",
            "A love letter slipped under a hotel room door",
            "Lovers reunited on a station platform under falling snow",
            "A candlelit dinner ending with a question in a ring box",
            "Hands brushing in a bookshop between the poetry shelves",
            "A last slow waltz before the ship leaves the harbour",
            "A singer watching someone from behind a piano bar",
            "A couple dancing in an empty ballroom after closing",
            "Red wine and rain against a window in Florence",
            "A soldier and a nurse holding hands across a train seat",
            "A wedding vow whispered during a power cut",
            "A wife tracing her husband's scar in the lamplight",
            "Two silhouettes on a balcony above the Amalfi coast",
            "A first kiss on a merry-go-round after midnight",
            "An anniversary note tucked inside a lunchbox",
        ],
        "textures": [
            "warm felt piano with rolling, candlelit phrases",
            "lush string ensemble swelling like a slow dance",
            "soft glass bells glinting like champagne",
            "velvet FM bells echoing across a ballroom",
            "slow sub pulse like two hearts finding a tempo",
            "golden brass swell opening into a kiss",
            "passionate choir pad breathing beneath strings",
            "harp arpeggios cascading like silk",
            "sensual flute weaving a tender melody",
            "chapel organ playing a soft wedding theme",
            "silky supersaw draped in wide chorus",
            "warm noise like rain on a hotel window",
            "tender arp pulse rocking in three-four time",
            "round warm bass moving like a close dance",
            "romantic drone glowing with soft upper fifths",
            "hybrid hit dissolving into a sparkling haze",
        ],
    },
    {
        "name": "MYSTERY",
        "sub": "secrets, shadows, the unsaid",
        "scenes": [
            "A detective turning over a photograph with a cut corner",
            "A key left in a library book for someone unseen",
            "A masked guest arriving late to a masquerade ball",
            "Fog rolling through the lamp-lit alleys of Whitechapel",
            "A seance circle waiting for the candle to gutter",
            "A pawn ticket found inside a dead man's violin",
            "The missing painting returned with one figure changed",
            "A coded message hidden in the crossword of a newspaper",
            "Footprints leading to a locked room from the inside",
            "A stranger ordering your usual drink in an empty bar",
            "A clockmaker's shop where every clock tells a different hour",
            "An archivist opening a file that was never meant to exist",
            "A black cat crossing the threshold of the old observatory",
            "A will reading interrupted by a name nobody recognises",
            "A silent caller breathing on the line at ten past three",
            "A locksmith hired to open a door with no keyhole",
        ],
        "textures": [
            "muted felt piano wandering in an unresolved minor",
            "low strings playing a slow, secretive figure",
            "glass bells glinting like clues in the dark",
            "eccentric FM bells with an off-kilter delay",
            "deep sub pulse moving under floorboards",
            "muted brass swell with a sly harmonic turn",
            "veiled choir pad singing in vowels without words",
            "harp harmonics picked out like a cipher",
            "smoky breathy flute circling a single question",
            "shadowy organ with pulled stops and minor colour",
            "dark supersaw curling through narrow streets",
            "scratchy noise textures and distant foghorns",
            "prowling arp pulse stepping carefully",
            "noir warm bass walking with a question mark",
            "cryptic drone with slow, shifting overtones",
            "hybrid hit followed by a key turning in a lock",
        ],
    },
    {
        "name": "SOLITUDE",
        "sub": "isolation, stillness, inward",
        "scenes": [
            "A lighthouse keeper eating dinner by the turning beam",
            "The last passenger leaving a midnight ferry in winter",
            "A cabin at the edge of a frozen lake, one lamp lit",
            "An empty flat with boxes still taped from the move",
            "A writer watching snow erase the city beyond the desk",
            "A park bench at dawn before anyone else arrives",
            "A space station window with Earth turning far below",
            "A bus shelter on a country road after the last bus",
            "A diver resting alone on the sea floor watching light",
            "An attic room with a single window facing the moor",
            "A man shaving in the mirror of a rented room",
            "The library after closing, one lamp still burning",
            "A fishing boat drifting home across a windless bay",
            "A woman walking home through fresh, untrodden snow",
            "A mountaineer alone in a tent listening to the wind",
            "A monk sweeping the same courtyard at first light",
        ],
        "textures": [
            "bare felt piano with long spaces between notes",
            "solo string voice holding one quiet drone",
            "lone glass bells ringing into an empty room",
            "distant FM bells fading over a still lake",
            "slow sub pulse like the room settling at night",
            "soft low brass swell carried away by wind",
            "single choir pad humming to itself",
            "sparse harp notes placed like footprints in snow",
            "breathy flute drifting across a wide, empty plain",
            "small chapel organ breathing alone",
            "thin supersaw shimmering at the edge of hearing",
            "cold wind and soft noise over frozen ground",
            "slow arp pulse moving like a metronome left on",
            "quiet warm bass holding the floor down",
            "long drone with slow, patient overtones",
            "soft hybrid hit leaving a long, empty echo",
        ],
    },
    {
        "name": "FURY",
        "sub": "rage, rupture, collision",
        "scenes": [
            "A crowd breaking through the barricade at the city gates",
            "A storm tearing the roof off a clifftop lighthouse",
            "Two brothers fighting in the rain behind the old mill",
            "A betrayed soldier kicking open the council door",
            "The reactor overloading while the alarms scream red",
            "A boxer taking one hit too many and swinging back",
            "A wildfire jumping the highway toward the suburbs",
            "A riot shield line advancing through tear gas",
            "A wolfhound breaking its chain as the thunder cracks",
            "A driver flooring the accelerator through a closing gate",
            "The river bursting its banks into the sleeping town",
            "A rejected heir tearing up the family contract",
            "A fighter jet punching through the sound barrier at dusk",
            "A blacksmith hammering a blade as the forge roars high",
            "A mob throwing torches through the embassy windows",
            "The last wall falling under a battering ram at midnight",
        ],
        "textures": [
            "hammered felt piano with clusters and driving lows",
            "aggressive string ensemble slashing in low registers",
            "glass bells shattered into sharp metallic fragments",
            "screaming FM bells pushed into heavy distortion",
            "pounding sub pulse like fists on a steel door",
            "blasting brass swell with snapped reeds and bite",
            "shouting choir pad driven hard into saturation",
            "harp strings plucked into percussive, angry attacks",
            "overblown flute shrieking over a churning low end",
            "full organ roaring with every stop pulled out",
            "supersaw stack amplified into a wall of fire",
            "ripping noise textures, sirens and shattered glass",
            "furious arp pulse slamming through the barline",
            "overdriven warm bass pushing against the limiter",
            "howling drone with grinding, unstable overtones",
            "massive hybrid hit that tears straight into the red",
        ],
    },
    {
        "name": "REVERIE",
        "sub": "dream, drift, weightless",
        "scenes": [
            "Floating above a sleeping town on a crescent moon",
            "Drifting through a library where the books are breathing",
            "A childhood bedroom slowly filling with warm seawater",
            "Lying in tall grass watching clouds rearrange the sky",
            "A paper boat sailing across a flooded ballroom",
            "Walking through a forest where the trees glow softly",
            "A staircase spiralling upward into a pastel-coloured sky",
            "Dancing barefoot on a cloud above a thunderstorm",
            "A train travelling across a bridge made of moonlight",
            "Falling gently through a room full of floating feathers",
            "A goldfish swimming through the air of a sunlit kitchen",
            "An hourglass turning into a galaxy of slow stars",
            "Swinging on a rope that hangs from the northern lights",
            "A carousel turning slowly in the middle of the ocean",
            "Waking inside a painting where the paint is still wet",
            "Riding a bicycle along a road made of piano keys",
        ],
        "textures": [
            "dreamlike felt piano drifting in and out of focus",
            "weightless strings suspended in slow motion",
            "glass bells cascading like light through water",
            "floating FM bells with long, blurry reflections",
            "slow sub pulse rocking like a hammock",
            "veiled brass swell rising like a waking thought",
            "airy choir pad dissolving into pastel light",
            "harp glissandi scattering like feathers",
            "floating flute melody untethered from the beat",
            "soft organ drifting through a hall without walls",
            "blurred supersaw glowing like stained glass",
            "washed-out noise textures like surf in a dream",
            "liquid arp pulse rippling out of time",
            "soft warm bass floating under a cloud",
            "weightless drone folding into itself",
            "hybrid hit melting into a slow-motion halo",
        ],
    },
    {
        "name": "MIRTH",
        "sub": "play, mischief, delight",
        "scenes": [
            "Children stealing apples from the mayor's walled orchard",
            "A street band leading a wedding party through the market",
            "Two old friends swapping outrageous lies over espresso",
            "A puppy stealing a sock at the family picnic",
            "A clown tripping over his own shoes and bowing anyway",
            "The office printer catching fire on April Fool's morning",
            "A bicycle race between a baker and the town postman",
            "A cat knocking a whole shelf of jars onto the floor",
            "Cousins building a raft out of garden furniture",
            "A street magician pulling a pigeon from a hat",
            "The school play going gloriously off-script",
            "A tea party for three dolls and one bewildered dog",
            "Fireworks set off early at a village fete",
            "An ice-cream truck chased by a determined flock of geese",
            "Grandmother winning the card game and gloating gently",
            "A brass band practising in a room too small for it",
        ],
        "textures": [
            "bouncy felt piano skipping through playful intervals",
            "pizzicato-like strings bouncing off one another",
            "tiny glass bells sparkling like giggles",
            "cartoon FM bells hopping across the stereo field",
            "cheeky sub pulse bopping along underneath",
            "bright brass swell with a cheeky upward slide",
            "playful choir pad chirping in call and response",
            "harp notes plucked in quick, mischievous runs",
            "perky flute trading phrases with a cheeky whistle",
            "calliope organ whirling through a fairground tune",
            "rubbery supersaw bending notes with a grin",
            "rustling noise textures, popping corks and shuffling feet",
            "skipping arp pulse with hiccups and syncopation",
            "plump warm bass walking on tiptoe",
            "wobbling drone with a playful, rubbery vibrato",
            "hybrid hit followed by a cheeky woodblock answer",
        ],
    },
    {
        "name": "REVERENCE",
        "sub": "sacred, solemn, eternal",
        "scenes": [
            "A single candle carried into a cathedral at midnight",
            "Monks beginning the first office as frost melts outside",
            "A pilgrim kneeling at the summit of a stone stairway",
            "The old abbey bell sounding across a sleeping valley",
            "A funeral procession crossing the square in silence",
            "Incense rising through shafts of light in a temple",
            "A choir entering the sanctuary in two slow lines",
            "A king laying his crown on the altar stone",
            "The sea freezing still beneath a winter pilgrimage moon",
            "A thousand candles floating down a holy river",
            "A rabbi and a priest standing together at the memorial",
            "Snow falling on the courtyard of a mountain monastery",
            "A stone circle waiting for the solstice sun",
            "The bones of a cathedral rising from the mist",
            "A quiet vigil held in a field of white crosses",
            "The moment of silence before an ancient ritual begins",
        ],
        "textures": [
            "solemn felt piano played like a prayer",
            "full strings in slow, hymn-like harmony",
            "glass bells ringing like an altar bell",
            "clear FM bells marking the sacred hour",
            "deep sub pulse like the earth breathing",
            "pipe-like brass swell filling a stone nave",
            "true choir pad singing a sustained 'ah'",
            "harp arpeggios circling a single holy chord",
            "chant-like flute rising through incense smoke",
            "cavernous cathedral organ in full solemn stop",
            "wide supersaw treated like a pipe organ",
            "reverent noise like wind through high windows",
            "steady arp pulse like a rosary counted in sound",
            "ancient warm bass anchoring the ceremony",
            "eternal drone with slow, halo-like overtones",
            "hybrid hit like a great door opening",
        ],
    },
    {
        "name": "TRIUMPH",
        "sub": "catharsis, victory, homecoming",
        "scenes": [
            "The team lifting the trophy as the stadium erupts",
            "The home crowd singing along as the final whistle blows",
            "A soldier walking through the airport arrivals gate",
            "Graduates throwing caps into a bright summer sky",
            "The village celebrating the dam finally holding",
            "A bride and groom running through a shower of rice",
            "The ship coming home to fireworks over the harbour",
            "A cancer survivor crossing the charity run finish line",
            "The lost dog running across the field into waiting arms",
            "A city plaza exploding with joy at the final goal",
            "The curtain falling on a triumphant opening night",
            "A farm family watching the first harvest truck roll out",
            "An astronaut stepping onto the grass after a year in orbit",
            "The orchestra rising to receive a thunderous ovation",
            "New citizens taking their oath under a hall of flags",
            "The last brick placed on a house built by the whole street",
        ],
        "textures": [
            "bright felt piano rippling through full major chords",
            "full strings soaring together in a final theme",
            "glass bells ringing out like a victory fanfare",
            "radiant FM bells sweeping through the whole stereo field",
            "huge sub pulse driving the celebration forward",
            "heroic brass swell climbing to a sunlit summit",
            "massed choir pad rising into a joyous 'ah'",
            "harp arpeggios sweeping upward in golden runs",
            "soaring flute and woodwind melody at full breath",
            "grand organ rolling out a ceremonial festival chord",
            "towering supersaw with all voices stacked to the sky",
            "bright noise textures clearing into open air",
            "triumphant arp pulse tumbling forward in bright waves",
            "warm bass marching home under full harmony",
            "glowing drone blooming into an octave-wide halo",
            "hybrid hit with brass and bells ringing into a long tail",
        ],
    },
]

CATEGORY_NAMES = [f["name"] for f in FEELS]
CATEGORY_SUBS = [f["sub"] for f in FEELS]

# ---------------------------------------------------------------------------
# 2. NAME POOLS — 64 adjectives x 64 nouns; every pairing is used once.
# ---------------------------------------------------------------------------
ADJECTIVES = [
    "Amber", "Ashen", "Autumn", "Azure", "Bitter", "Black", "Blessed", "Blue",
    "Brittle", "Broken", "Burnished", "Cedar", "Cinder", "Crimson", "Crystal",
    "Drowned", "Dusk", "Elder", "Ember", "Fading", "Feral", "First",
    "Forgotten", "Frozen", "Gentle", "Gilded", "Glass", "Golden", "Hallowed",
    "Haunted", "Hidden", "Hollow", "Holy", "Iron", "Ivory", "Last", "Late",
    "Lonely", "Long", "Low", "Midnight", "Muted", "Northern", "Opaline", "Pale",
    "Paper", "Pearl", "Quiet", "Red", "Restless", "Sacred", "Salt", "Scarlet",
    "Secret", "Silent", "Silver", "Sleeping", "Slow", "Soft", "Still", "Velvet",
    "Violet", "Wandering", "Winter",
]

NOUNS = [
    "Aperture", "Archive", "Aurora", "Bell", "Bloom", "Bridge", "Cathedral",
    "Choir", "Comet", "Compass", "Constellation", "Corridor", "Current",
    "Daybreak", "Departure", "Echo", "Elegy", "Fragment", "Garden", "Harbor",
    "Halo", "Horizon", "Hourglass", "Hymn", "Interval", "Journey", "Keeper",
    "Lantern", "Lullaby", "Machine", "Meadow", "Meridian", "Monolith",
    "Moonlight", "Nocturne", "Observatory", "Ocean", "Overture", "Passage",
    "Pendulum", "Pilgrim", "Postcard", "Prelude", "Prism", "Pulse", "Refrain",
    "Reliquary", "Requiem", "Reverie", "Rhapsody", "River", "Sapphire",
    "Season", "Serenade", "Signal", "Sonata", "Station", "Symphony",
    "Tapestry", "Threshold", "Tide", "Vessel", "Vigil", "Waltz",
]

# ---------------------------------------------------------------------------
# 3. PARAMETER DESIGN
#    Archetype = texture index 0..15.  Each archetype defines the timbre core;
#    the feel category bends its mood (darker/brighter, tighter/wider, etc.);
#    the scene adds deterministic musical variation so every preset differs.
# ---------------------------------------------------------------------------
def clamp(v: float, lo: int, hi: int) -> int:
    return int(max(lo, min(hi, round(v))))

def b_attack(s: float) -> int:
    return clamp(255 * math.sqrt(max(0.0, (s - 0.002) / 7.998)), 2, 250)

def b_decay(s: float) -> int:
    return clamp(255 * math.sqrt(max(0.0, (s - 0.010) / 5.990)), 6, 250)

def b_release(s: float) -> int:
    return clamp(255 * math.sqrt(max(0.0, (s - 0.020) / 9.980)), 6, 250)

def b_cutoff(hz: float) -> int:
    return clamp(255 * math.log2(max(30.0, min(19000.0, hz)) / 30.0) / 9.35, 20, 245)

def b_q(q: float) -> int:
    return clamp(255 * math.sqrt(max(0.0, (q - 0.6) / 18.0)), 0, 235)

def b_lfo(hz: float) -> int:
    return clamp(255 * math.log2(max(0.05, min(20.0, hz)) / 0.05) / 8.64, 6, 220)

def b_cents(c: float) -> int:
    return clamp(c / 50.0 * 255, 0, 235)

def b_amt(p: float) -> int:
    return clamp(p * 255, 0, 250)

def b_fenv(octaves: float) -> int:
    return clamp(octaves / 3.0 * 255, 0, 255)

def b_fenv_s(s: float) -> int:
    return clamp(255 * math.sqrt(max(0.0, (s - 0.012) / 2.488)), 4, 255)

def b_vel(octaves: float) -> int:
    return clamp(octaves / 1.8 * 255, 0, 255)

def b_penv(semitones: float, ms: float) -> int:
    st = clamp(semitones, 0, 15)
    n = clamp(4.0 * math.log2(max(5.0, min(67.0, ms)) / 5.0), 0, 15)
    return (st << 4) | n

# Physical definitions (seconds, Hz, 0..1 levels) kept readable, converted below.
# Each archetype is tuned for a natural, musical balance: the envelope times
# follow acoustic behaviour (piano/harp/bells ring for seconds, pads breathe
# slowly, basses stay tight) and loudness sits within a few dB across textures.
ARCHETYPES = [
    # 0 — Felt Piano
    dict(engine=4, wave1=[1, 1, 0, 6], wave2=[0, 0, 1, 6], detune_c=5, mix=.50, sub=.20,
         noise=.08, cutoff_hz=3600, q=0.90, ftype=[0, 1, 1, 0], drive=.10, attack_s=.006,
         decay_s=5.00, sustain=.40, release_s=1.80, lfo_hz=.55, lfo_depth=.10,
         lfo_shape=[0, 1, 0, 2], glide=.012, reverb=.60, delay=.18, chorus=.28, shimmer=.18,
         fenv_oct=1.25, fenv_s=.42, vel_oct=1.15, penv_st=0, penv_ms=20),
    # 1 — String Ensemble
    dict(engine=1, wave1=[2, 5, 2, 2], wave2=[2, 0, 1, 2], detune_c=22, mix=.10, sub=.05,
         noise=.04, cutoff_hz=3000, q=1.20, ftype=[0, 1, 0, 1], drive=.08, attack_s=.62,
         decay_s=2.80, sustain=.70, release_s=2.10, lfo_hz=.45, lfo_depth=.18,
         lfo_shape=[0, 1, 0, 2], glide=.025, reverb=.60, delay=.20, chorus=.45, shimmer=.28,
         fenv_oct=.45, fenv_s=.95, vel_oct=.55, penv_st=0, penv_ms=20),
    # 2 — Glass Bells
    dict(engine=2, wave1=[0, 0, 0, 6], wave2=[0, 1, 6, 5], detune_c=5, mix=.74, sub=.22,
         noise=.08, cutoff_hz=10500, q=0.90, ftype=[1, 0, 1, 0], drive=.16, attack_s=.002,
         decay_s=5.60, sustain=.42, release_s=4.00, lfo_hz=.65, lfo_depth=.12,
         lfo_shape=[0, 1, 0, 2], glide=.0, reverb=.90, delay=.42, chorus=.48, shimmer=.62,
         fenv_oct=.40, fenv_s=.50, vel_oct=1.05, penv_st=0, penv_ms=20),
    # 3 — FM Bells
    dict(engine=2, wave1=[0, 6, 0, 0], wave2=[1, 2, 6, 7], detune_c=10, mix=.90, sub=.22,
         noise=.05, cutoff_hz=9500, q=1.10, ftype=[0, 1, 0, 1], drive=.20, attack_s=.003,
         decay_s=5.20, sustain=.42, release_s=3.40, lfo_hz=.85, lfo_depth=.16,
         lfo_shape=[0, 1, 2, 0], glide=.0, reverb=.88, delay=.52, chorus=.50, shimmer=.48,
         fenv_oct=.50, fenv_s=.60, vel_oct=1.05, penv_st=0, penv_ms=20),
    # 4 — Sub Pulse
    dict(engine=5, wave1=[0, 0, 1, 0], wave2=[0, 1, 0, 2], detune_c=2, mix=.22, sub=.52,
         noise=.01, cutoff_hz=480, q=1.00, ftype=[0, 1, 0, 0], drive=.12, attack_s=.045,
         decay_s=1.60, sustain=.62, release_s=.75, lfo_hz=1.80, lfo_depth=.22,
         lfo_shape=[0, 3, 1, 0], glide=.010, reverb=.22, delay=.04, chorus=.06, shimmer=.02,
         fenv_oct=.45, fenv_s=.25, vel_oct=.60, penv_st=2, penv_ms=25),
    # 5 — Brass Swell
    dict(engine=0, wave1=[2, 2, 2, 1], wave2=[2, 3, 2, 2], detune_c=10, mix=.50, sub=.18,
         noise=.07, cutoff_hz=3200, q=1.90, ftype=[0, 1, 0, 1], drive=.30, attack_s=.34,
         decay_s=2.20, sustain=.84, release_s=1.30, lfo_hz=.85, lfo_depth=.20,
         lfo_shape=[0, 1, 2, 0], glide=.018, reverb=.58, delay=.16, chorus=.42, shimmer=.22,
         fenv_oct=.90, fenv_s=.55, vel_oct=.95, penv_st=0, penv_ms=30),
    # 6 — Choir Pad
    dict(engine=3, wave1=[6, 6, 1, 5], wave2=[6, 0, 6, 1], detune_c=18, mix=.44, sub=.14,
         noise=.22, cutoff_hz=4000, q=1.60, ftype=[1, 0, 1, 0], drive=.10, attack_s=1.10,
         decay_s=3.20, sustain=.88, release_s=3.00, lfo_hz=.34, lfo_depth=.26,
         lfo_shape=[0, 1, 0, 2], glide=.022, reverb=.86, delay=.26, chorus=.74, shimmer=.38,
         fenv_oct=.38, fenv_s=1.20, vel_oct=.45, penv_st=0, penv_ms=20),
    # 7 — Plucked Harp
    dict(engine=4, wave1=[1, 1, 0, 1], wave2=[1, 2, 1, 0], detune_c=5, mix=.58, sub=.24,
         noise=.05, cutoff_hz=6200, q=1.05, ftype=[1, 0, 1, 0], drive=.14, attack_s=.003,
         decay_s=4.80, sustain=.37, release_s=2.20, lfo_hz=.50, lfo_depth=.10,
         lfo_shape=[0, 1, 0, 2], glide=.0, reverb=.72, delay=.34, chorus=.38, shimmer=.42,
         fenv_oct=1.00, fenv_s=.28, vel_oct=1.15, penv_st=0, penv_ms=20),
    # 8 — Breathy Flute
    dict(engine=0, wave1=[0, 0, 6, 0], wave2=[6, 1, 0, 1], detune_c=4, mix=.26, sub=.10,
         noise=.30, cutoff_hz=4000, q=2.20, ftype=[1, 0, 1, 0], drive=.08, attack_s=.20,
         decay_s=1.80, sustain=.84, release_s=1.20, lfo_hz=1.10, lfo_depth=.30,
         lfo_shape=[0, 1, 0, 0], glide=.035, reverb=.68, delay=.28, chorus=.46, shimmer=.36,
         fenv_oct=.40, fenv_s=.65, vel_oct=.85, penv_st=0, penv_ms=20),
    # 9 — Cathedral Organ
    dict(engine=6, wave1=[6, 6, 0, 3], wave2=[3, 2, 6, 1], detune_c=3, mix=.16, sub=.05,
         noise=.03, cutoff_hz=3600, q=1.00, ftype=[0, 1, 0, 0], drive=.05, attack_s=.045,
         decay_s=1.40, sustain=.76, release_s=1.50, lfo_hz=.45, lfo_depth=.14,
         lfo_shape=[0, 1, 2, 0], glide=.004, reverb=.72, delay=.14, chorus=.62, shimmer=.36,
         fenv_oct=.12, fenv_s=.30, vel_oct=.20, penv_st=0, penv_ms=20),
    # 10 — Supersaw
    dict(engine=1, wave1=[5, 5, 2, 5], wave2=[2, 1, 2, 2], detune_c=28, mix=.06, sub=.10,
         noise=.07, cutoff_hz=3200, q=1.40, ftype=[0, 1, 0, 1], drive=.06, attack_s=.26,
         decay_s=2.40, sustain=.66, release_s=1.90, lfo_hz=.55, lfo_depth=.22,
         lfo_shape=[0, 1, 2, 4], glide=.016, reverb=.50, delay=.26, chorus=.55, shimmer=.44,
         fenv_oct=.80, fenv_s=.75, vel_oct=.75, penv_st=0, penv_ms=20),
    # 11 — Noise Texture
    dict(engine=7, wave1=[5, 6, 2, 7], wave2=[2, 6, 0, 2], detune_c=16, mix=.40, sub=.20,
         noise=.55, cutoff_hz=2900, q=3.60, ftype=[2, 3, 4, 0], drive=.34, attack_s=.45,
         decay_s=2.80, sustain=.62, release_s=2.20, lfo_hz=.32, lfo_depth=.46,
         lfo_shape=[0, 1, 4, 2], glide=.010, reverb=.74, delay=.32, chorus=.50, shimmer=.50,
         fenv_oct=.30, fenv_s=1.10, vel_oct=.60, penv_st=0, penv_ms=20),
    # 12 — Arp Pulse
    dict(engine=4, wave1=[4, 3, 4, 2], wave2=[3, 4, 3, 2], detune_c=8, mix=.56, sub=.24,
         noise=.04, cutoff_hz=3800, q=3.00, ftype=[0, 1, 0, 1], drive=.28, attack_s=.003,
         decay_s=1.10, sustain=.37, release_s=.26, lfo_hz=4.20, lfo_depth=.30,
         lfo_shape=[0, 1, 2, 3], glide=.0, reverb=.44, delay=.52, chorus=.30, shimmer=.20,
         fenv_oct=1.25, fenv_s=.18, vel_oct=1.00, penv_st=1, penv_ms=15),
    # 13 — Warm Bass
    dict(engine=5, wave1=[1, 2, 0, 1], wave2=[0, 1, 0, 2], detune_c=4, mix=.24, sub=.42,
         noise=.01, cutoff_hz=950, q=1.50, ftype=[0, 1, 0, 1], drive=.10, attack_s=.060,
         decay_s=1.60, sustain=.66, release_s=.70, lfo_hz=.50, lfo_depth=.10,
         lfo_shape=[0, 1, 0, 2], glide=.012, reverb=.30, delay=.04, chorus=.18, shimmer=.04,
         fenv_oct=.70, fenv_s=.28, vel_oct=.85, penv_st=1, penv_ms=20),
    # 14 — Drone
    dict(engine=6, wave1=[6, 5, 0, 5], wave2=[0, 2, 6, 6], detune_c=14, mix=.32, sub=.26,
         noise=.16, cutoff_hz=2000, q=2.00, ftype=[0, 4, 1, 0], drive=.08, attack_s=.90,
         decay_s=4.00, sustain=.93, release_s=4.20, lfo_hz=.16, lfo_depth=.40,
         lfo_shape=[0, 1, 4, 2], glide=.022, reverb=.86, delay=.22, chorus=.60, shimmer=.50,
         fenv_oct=.25, fenv_s=1.80, vel_oct=.35, penv_st=0, penv_ms=20),
    # 15 — Hybrid Hit
    dict(engine=7, wave1=[2, 5, 7, 5], wave2=[3, 2, 3, 2], detune_c=14, mix=.64, sub=.44,
         noise=.36, cutoff_hz=4800, q=2.60, ftype=[0, 1, 0, 1], drive=.52, attack_s=.004,
         decay_s=3.00, sustain=.26, release_s=2.20, lfo_hz=.80, lfo_depth=.34,
         lfo_shape=[0, 1, 4, 2], glide=.0, reverb=.74, delay=.30, chorus=.44, shimmer=.50,
         fenv_oct=1.65, fenv_s=.32, vel_oct=1.10, penv_st=5, penv_ms=35),
]

def archetype_bytes(a: dict) -> dict:
    return dict(
        engine=a["engine"],
        wave1=a["wave1"], wave2=a["wave2"], ftype=a["ftype"], lfo_shape=a["lfo_shape"],
        fenv=b_fenv(a["fenv_oct"]),
        fenv_dec=b_fenv_s(a["fenv_s"]),
        vel=b_vel(a["vel_oct"]),
        penv=b_penv(a["penv_st"], a["penv_ms"]),
        detune=b_cents(a["detune_c"]),
        mix=b_amt(a["mix"]),
        sub=b_amt(a["sub"]),
        noise=b_amt(a["noise"]),
        cutoff=b_cutoff(a["cutoff_hz"]),
        reso=b_q(a["q"]),
        drive=b_amt(a["drive"]),
        attack=b_attack(a["attack_s"]),
        decay=b_decay(a["decay_s"]),
        sustain=b_amt(a["sustain"]),
        release=b_release(a["release_s"]),
        lfo_rate=b_lfo(a["lfo_hz"]),
        lfo_depth=b_amt(a["lfo_depth"]),
        glide=b_amt(a["glide"]),
        reverb=b_amt(a["reverb"]),
        delay=b_amt(a["delay"]),
        chorus=b_amt(a["chorus"]),
        shimmer=b_amt(a["shimmer"]),
    )

ARCH_BYTES = [archetype_bytes(a) for a in ARCHETYPES]

# Per-feel mood deltas in parameter-byte units (applied after archetype mapping).
# Each feel shapes brightness, space, envelope weight, motion and grit together so
# the emotional identity is unmistakable while the archetype stays recognisable.
CAT_MODS = [
    # 0 AWE — scale, wonder, the sublime
    dict(cutoff=+12, attack=+4, decay=+8, sustain=+4, release=+8, reso=+4, drive=-10,
         detune=0, lfo_depth=+4, lfo_rate=-4, noise=+2, sub=+8, mix=+6, reverb=+10,
         delay=+4, chorus=+8, shimmer=+20, warmth_b=-8, air_b=+12, grit_b=-8, width_b=+10,
         motion_b=0, tension_b=-10, space_b=+10, bloom_b=+6,
         fenv_b=+10, fenvs_b=+8, vel_b=+8),
    # 1 DREAD — fear, foreboding, unease
    dict(cutoff=-28, attack=+4, decay=+6, sustain=-8, release=+10, reso=+18, drive=+20,
         detune=+14, lfo_depth=+14, lfo_rate=-8, noise=+12, sub=+6, mix=+6, reverb=+4,
         delay=+10, chorus=+4, shimmer=-30, warmth_b=+6, air_b=-10, grit_b=+12, width_b=-6,
         motion_b=-4, tension_b=+30, space_b=0, bloom_b=-4,
         fenv_b=+14, fenvs_b=+12, vel_b=+4),
    # 2 GRIEF — loss, absence, letting go
    dict(cutoff=-10, attack=+8, decay=+8, sustain=-10, release=+18, reso=-8, drive=-24,
         detune=+6, lfo_depth=+10, lfo_rate=-10, noise=+6, sub=+2, mix=0, reverb=+10,
         delay=+10, chorus=+12, shimmer=-6, warmth_b=+8, air_b=-6, grit_b=0, width_b=+2,
         motion_b=-8, tension_b=-20, space_b=+8, bloom_b=+4,
         fenv_b=-10, fenvs_b=+14, vel_b=-8),
    # 3 TENDERNESS — intimacy, care, quiet love
    dict(cutoff=-4, attack=+4, decay=0, sustain=+4, release=+6, reso=-14, drive=-24,
         detune=+2, lfo_depth=-2, lfo_rate=-6, noise=-4, sub=+4, mix=0, reverb=-4,
         delay=+8, chorus=+18, shimmer=+4, warmth_b=+14, air_b=0, grit_b=-12, width_b=+4,
         motion_b=-4, tension_b=-26, space_b=-4, bloom_b=+8,
         fenv_b=-20, fenvs_b=-6, vel_b=-14),
    # 4 NOSTALGIA — memory, youth, what remains
    dict(cutoff=-14, attack=0, decay=-2, sustain=-2, release=+4, reso=-4, drive=+6,
         detune=+12, lfo_depth=+8, lfo_rate=-12, noise=+14, sub=+2, mix=0, reverb=+4,
         delay=+16, chorus=+22, shimmer=0, warmth_b=+8, air_b=0, grit_b=0, width_b=+4,
         motion_b=0, tension_b=-8, space_b=+4, bloom_b=0,
         fenv_b=-8, fenvs_b=+4, vel_b=-4),
    # 5 HOPE — resolve, first light, repair
    dict(cutoff=+10, attack=-4, decay=+4, sustain=+6, release=+6, reso=-6, drive=-12,
         detune=+2, lfo_depth=-2, lfo_rate=+4, noise=-4, sub=+2, mix=+2, reverb=+6,
         delay=+8, chorus=+10, shimmer=+18, warmth_b=0, air_b=+6, grit_b=0, width_b=0,
         motion_b=0, tension_b=-14, space_b=+2, bloom_b=+6,
         fenv_b=+8, fenvs_b=0, vel_b=+8),
    # 6 HEROISM — courage, sacrifice, ascent
    dict(cutoff=+4, attack=+2, decay=+2, sustain=+8, release=+8, reso=+4, drive=+22,
         detune=+6, lfo_depth=+4, lfo_rate=+2, noise=0, sub=+18, mix=+12, reverb=+4,
         delay=+4, chorus=+8, shimmer=+8, warmth_b=+2, air_b=0, grit_b=+4, width_b=0,
         motion_b=0, tension_b=+6, space_b=+2, bloom_b=0,
         fenv_b=+12, fenvs_b=-4, vel_b=+10),
    # 7 SUSPENSE — tension, pursuit, the edge
    dict(cutoff=-8, attack=-8, decay=-6, sustain=-6, release=-6, reso=+20, drive=+14,
         detune=+4, lfo_depth=+20, lfo_rate=+14, noise=+10, sub=+2, mix=+2, reverb=-6,
         delay=+14, chorus=0, shimmer=-14, warmth_b=-4, air_b=0, grit_b=+10, width_b=-6,
         motion_b=+12, tension_b=+34, space_b=-8, bloom_b=-10,
         fenv_b=+10, fenvs_b=-14, vel_b=+2),
    # 8 ROMANCE — longing, devotion, desire
    dict(cutoff=+2, attack=+4, decay=+4, sustain=+6, release=+8, reso=-8, drive=-20,
         detune=+6, lfo_depth=+6, lfo_rate=-2, noise=0, sub=0, mix=0, reverb=+8,
         delay=+14, chorus=+20, shimmer=+20, warmth_b=+8, air_b=+2, grit_b=-10, width_b=+8,
         motion_b=0, tension_b=-16, space_b=+6, bloom_b=0,
         fenv_b=-6, fenvs_b=+8, vel_b=-4),
    # 9 MYSTERY — secrets, shadows, the unsaid
    dict(cutoff=-18, attack=+2, decay=+2, sustain=-2, release=+6, reso=+8, drive=+6,
         detune=+6, lfo_depth=+12, lfo_rate=-8, noise=+12, sub=+2, mix=0, reverb=+6,
         delay=+22, chorus=+4, shimmer=-12, warmth_b=+4, air_b=-4, grit_b=0, width_b=0,
         motion_b=+2, tension_b=+14, space_b=+6, bloom_b=0,
         fenv_b=+4, fenvs_b=+8, vel_b=-2),
    # 10 SOLITUDE — isolation, stillness, inward
    dict(cutoff=-10, attack=+8, decay=+4, sustain=-6, release=+14, reso=-10, drive=-18,
         detune=+4, lfo_depth=+2, lfo_rate=-14, noise=+8, sub=0, mix=0, reverb=+12,
         delay=+12, chorus=+8, shimmer=+8, warmth_b=+4, air_b=-4, grit_b=-8, width_b=-6,
         motion_b=-10, tension_b=-10, space_b=+12, bloom_b=+4,
         fenv_b=-8, fenvs_b=+10, vel_b=-8),
    # 11 FURY — rage, rupture, collision
    dict(cutoff=+8, attack=-14, decay=-10, sustain=+4, release=-8, reso=+18, drive=+44,
         detune=+16, lfo_depth=+12, lfo_rate=+10, noise=+10, sub=+10, mix=+6, reverb=-8,
         delay=-12, chorus=-6, shimmer=-20, warmth_b=-10, air_b=0, grit_b=+25, width_b=0,
         motion_b=+6, tension_b=+36, space_b=-12, bloom_b=-15,
         fenv_b=+24, fenvs_b=-12, vel_b=+14),
    # 12 REVERIE — dream, drift, weightless
    dict(cutoff=+2, attack=+14, decay=+8, sustain=+4, release=+16, reso=-4, drive=-16,
         detune=+8, lfo_depth=+14, lfo_rate=-12, noise=+4, sub=0, mix=0, reverb=+10,
         delay=+22, chorus=+24, shimmer=+32, warmth_b=0, air_b=+8, grit_b=0, width_b=+10,
         motion_b=+6, tension_b=-22, space_b=+14, bloom_b=+8,
         fenv_b=-4, fenvs_b=+14, vel_b=-6),
    # 13 MIRTH — play, mischief, delight
    dict(cutoff=+10, attack=-8, decay=-14, sustain=-4, release=-12, reso=-4, drive=-4,
         detune=+8, lfo_depth=+20, lfo_rate=+22, noise=+2, sub=0, mix=0, reverb=-6,
         delay=+10, chorus=+14, shimmer=+8, warmth_b=-8, air_b=+6, grit_b=0, width_b=0,
         motion_b=+10, tension_b=-28, space_b=-8, bloom_b=-10,
         fenv_b=+8, fenvs_b=-16, vel_b=+8),
    # 14 REVERENCE — sacred, solemn, eternal
    dict(cutoff=+2, attack=+8, decay=+4, sustain=+8, release=+16, reso=-12, drive=+2,
         detune=0, lfo_depth=+8, lfo_rate=-8, noise=0, sub=+10, mix=0, reverb=+12,
         delay=-8, chorus=+16, shimmer=+16, warmth_b=+6, air_b=0, grit_b=-8, width_b=0,
         motion_b=-8, tension_b=-4, space_b=+14, bloom_b=+10,
         fenv_b=-6, fenvs_b=+8, vel_b=-4),
    # 15 TRIUMPH — catharsis, victory, homecoming
    dict(cutoff=+12, attack=-2, decay=+2, sustain=+8, release=+10, reso=+2, drive=+10,
         detune=+4, lfo_depth=+8, lfo_rate=+4, noise=0, sub=+10, mix=+4, reverb=+6,
         delay=+6, chorus=+14, shimmer=+20, warmth_b=0, air_b=0, grit_b=0, width_b=+8,
         motion_b=0, tension_b=+8, space_b=+2, bloom_b=0,
         fenv_b=+10, fenvs_b=0, vel_b=+10),
]

BOUNDS = {
    "detune": (0, 195), "mix": (0, 230), "sub": (0, 240), "noise": (0, 220),
    "cutoff": (20, 245), "reso": (0, 150), "drive": (0, 225), "attack": (2, 235),
    "decay": (6, 245), "sustain": (10, 250), "release": (6, 240),
    "lfo_rate": (6, 200), "lfo_depth": (4, 150), "glide": (0, 55),
    "reverb": (0, 245), "delay": (0, 200), "chorus": (0, 225), "shimmer": (0, 225),
    "fenv": (0, 240), "fenv_dec": (4, 255), "vel": (0, 235),
}

# Amplitude of the coherent scene-variation offsets, in parameter bytes.
# A feel's 16 scenes move through a smooth character space (bright/warm/motion/
# space/bite/weight) instead of jumping randomly, so every cue stays musical.
VARIETY = {
    "detune": 3, "mix": 5, "sub": 5, "noise": 4, "cutoff": 4, "reso": 3,
    "drive": 4, "attack": 2, "decay": 3, "sustain": 3, "release": 3,
    "lfo_rate": 4, "lfo_depth": 6, "glide": 2, "reverb": 4, "delay": 4,
    "chorus": 4, "shimmer": 4, "fenv": 5, "fenv_dec": 6, "vel": 4,
}

def hash32(*parts: int) -> int:
    h = 0x9E3779B9
    for p in parts:
        h ^= (p + 0x7F4A7C15 + ((h << 6) & 0xFFFFFFFF) + (h >> 2)) & 0xFFFFFFFF
        h = (h * 0x85EBCA6B) & 0xFFFFFFFF
        h ^= h >> 13
    return h & 0xFFFFFFFF

def jitter(h: int, field_idx: int, span: int) -> int:
    """Centered deterministic jitter in [-span, +span]."""
    if span == 0:
        return 0
    v = (h >> ((field_idx * 5) % 27)) & 0x7FFFFFFF
    v = (v * 1103515245 + 12345) & 0x7FFFFFFF
    return (v % (2 * span + 1)) - span

def arm_name_id(index: int) -> int:
    # x ^= x>>6 is a bijection on 12-bit words; multiplying by an odd number
    # modulo 4096 is also a bijection.  Their composition spreads every word
    # pair across all feels while keeping index 0 on "Amber Aperture".
    x = index & 4095
    x ^= x >> 6
    return (x * 1367) & 4095

def scene_character(cat: int, scene: int, tex: int):
    """Smooth, correlated character dimensions for a cue, each in about [-1, 1].

    Six musical axes (bright, warm, motion, space, bite, weight) are sampled from
    slowly varying sinusoids whose phase depends on the feel/texture pair.  The
    16 scenes of a feel therefore evolve gently around a coherent mood instead
    of each parameter jumping to an unrelated random value.
    """
    ph = (hash32(cat, tex, 0x51ED270B) & 0xFFFF) / 65536.0 * 2.0 * math.pi
    a = 2.0 * math.pi * scene / 16.0 + ph
    bright = 0.62 * math.sin(a) + 0.30 * math.sin(2.0 * a + 0.7) + 0.08 * math.sin(5.0 * a + 1.3)
    warm = 0.60 * math.cos(a + 0.35) + 0.32 * math.sin(2.0 * a + 2.1) + 0.08 * math.sin(4.0 * a + 0.2)
    motion = 0.55 * math.sin(a + 1.9) + 0.35 * math.cos(2.0 * a + 0.4) + 0.10 * math.sin(3.0 * a + 2.6)
    space = 0.60 * math.cos(a + 1.15) + 0.30 * math.sin(2.0 * a + 1.4) + 0.10 * math.sin(4.0 * a + 1.9)
    bite = 0.50 * math.sin(2.0 * a + 0.2) + 0.38 * math.cos(a + 2.4) + 0.12 * math.sin(3.0 * a + 0.9)
    weight = 0.58 * math.cos(2.0 * a + 1.1) + 0.34 * math.sin(a + 0.8) + 0.08 * math.cos(3.0 * a + 2.2)
    return bright, warm, motion, space, bite, weight

def variety_weight(key: str, dims) -> float:
    """Map the six character axes onto one parameter (fraction of VARIETY span)."""
    bright, warm, motion, space, bite, weight = dims
    weights = {
        "detune": 0.30 * space + 0.30 * motion,
        "mix": 0.40 * bright - 0.20 * weight + 0.20 * bite,
        "sub": 0.55 * weight - 0.20 * bright + 0.15 * warm,
        "noise": 0.30 * bright + 0.40 * bite + 0.20 * motion,
        "cutoff": 0.55 * bright - 0.35 * warm + 0.15 * weight,
        "reso": 0.60 * bite + 0.20 * bright - 0.15 * warm,
        "drive": 0.60 * bite - 0.15 * space + 0.15 * warm,
        "attack": 0.45 * space + 0.25 * warm - 0.30 * bite,
        "decay": 0.45 * space + 0.30 * weight + 0.15 * warm,
        "sustain": 0.55 * weight - 0.25 * bite + 0.15 * warm,
        "release": 0.65 * space + 0.15 * warm,
        "lfo_rate": 0.65 * motion + 0.15 * bright,
        "lfo_depth": 0.70 * motion + 0.25 * space,
        "glide": 0.45 * motion + 0.25 * warm,
        "reverb": 0.70 * space - 0.15 * bite,
        "delay": 0.60 * space + 0.35 * motion,
        "chorus": 0.55 * motion + 0.35 * space + 0.15 * bright,
        "shimmer": 0.55 * bright + 0.45 * space,
        "fenv": 0.60 * bright - 0.35 * warm + 0.20 * bite,
        "fenv_dec": 0.55 * space + 0.30 * motion,
        "vel": 0.55 * bite + 0.30 * bright,
    }
    return weights[key]

def derive_record(cat: int, scene: int, tex: int) -> bytes:
    idx = cat * 256 + scene * 16 + tex
    base = ARCH_BYTES[tex]
    mods = CAT_MODS[cat]
    h = hash32(cat, scene, tex, 0x51ED270B)
    variant = scene % 4
    dims = scene_character(cat, scene, tex)

    p = {}
    mod_alias = {"fenv": "fenv_b", "fenv_dec": "fenvs_b", "vel": "vel_b"}
    for fi, (k, span) in enumerate(VARIETY.items()):
        v = base[k] + mods.get(mod_alias.get(k, k), 0)
        v += variety_weight(k, dims) * span
        v += jitter(h, fi, 1)          # tiny per-cue identity, never a random outlier
        lo, hi = BOUNDS[k]
        p[k] = clamp(v, lo, hi)
    p["penv"] = base["penv"]

    engine = base["engine"]
    wave1 = base["wave1"][variant]
    wave2 = base["wave2"][(variant + (1 if (scene % 5) == 4 else 0)) % len(base["wave2"])]
    ftype = base["ftype"][(variant + (scene // 4)) % len(base["ftype"])]
    lfo_shape = base["lfo_shape"][(variant + scene // 4) % len(base["lfo_shape"])]

    # Subtle musical safeguards so descriptions stay truthful and feels coherent.
    if tex == 0:              # Felt Piano: natural decay and warm body, never a pad
        p["sustain"] = min(p["sustain"], 112)
        p["cutoff"] = min(p["cutoff"], 230)
        p["fenv"] = max(p["fenv"], 60)
    if tex in (2, 3):         # Bells: clean strike, singing body, generous tail
        p["attack"] = min(p["attack"], 22)
        p["release"] = max(p["release"], 105)
        p["sustain"] = clamp(p["sustain"], 30, 90)
        p["cutoff"] = max(p["cutoff"], 178)
        p["noise"] = min(p["noise"], 45)
    if tex == 4:              # Sub Pulse: always sub-forward, dark, no brittle top
        p["sub"] = max(p["sub"], 140)
        p["cutoff"] = min(p["cutoff"], 172)
        p["noise"] = min(p["noise"], 45)
    if tex == 13:             # Warm Bass: keep body and sub, controlled top
        p["sub"] = max(p["sub"], 128)
        p["cutoff"] = min(p["cutoff"], 200)
        p["noise"] = min(p["noise"], 40)
    if tex == 11:             # Noise textures: audible bed, no resonant whistle
        p["noise"] = max(p["noise"], 110)
        p["reso"] = min(p["reso"], 130)
        p["cutoff"] = clamp(p["cutoff"], 130, 210)
        if ftype == 2:        # band-pass window: wide + hot so it matches HP/Notch/LP
            p["noise"] = 228
            p["mix"] = clamp(p["mix"] + 48, 0, 235)
            p["drive"] = clamp(p["drive"] + 48, 0, 225)
            p["reso"] = 18
            p["cutoff"] = clamp(p["cutoff"] + 28, 150, 235)
    if tex == 8:              # Breathy Flute: breath present, no whistly resonance
        p["reso"] = min(p["reso"], 115)
        p["noise"] = clamp(p["noise"], 60, 160)
    if tex in (0, 7, 12, 15):  # Plucks/hits: keep transient clear
        p["attack"] = min(p["attack"], 35)
    if tex in (1, 6, 10, 14):  # Ensemble/pad/drone: lush, sustained
        p["sustain"] = max(p["sustain"], 175)
        p["release"] = max(p["release"], 95)
        p["fenv"] = min(p["fenv"], 112)
    if tex == 15:
        p["sustain"] = min(p["sustain"], 85)
        p["noise"] = min(p["noise"], 190)
    if tex == 9:              # Organ: keep the filter steady, let stops do the work
        p["fenv"] = min(p["fenv"], 70)

    # -- Truthful macro DNA derived from the actual parameters ------------
    cutoff, reso, drive = p["cutoff"], p["reso"], p["drive"]
    detune, mix, sub, noise = p["detune"], p["mix"], p["sub"], p["noise"]
    attack, decay, sustain, release = p["attack"], p["decay"], p["sustain"], p["release"]
    lfo_rate, lfo_depth, glide = p["lfo_rate"], p["lfo_depth"], p["glide"]
    reverb, delay, chorus, shimmer = p["reverb"], p["delay"], p["chorus"], p["shimmer"]
    fenv, fenv_dec, vel = p["fenv"], p["fenv_dec"], p["vel"]

    warmth = 0.50 * (255 - cutoff) + 0.25 * sub + 0.15 * drive + 0.10 * (255 - noise) + mods["warmth_b"]
    air = 0.40 * cutoff + 0.18 * noise + 0.22 * shimmer + 0.10 * (255 - reso) + 0.10 * vel + mods["air_b"]
    grit = 0.55 * drive + 0.22 * reso + 0.13 * noise + 0.10 * mix + mods["grit_b"]
    width = 0.52 * chorus + 0.30 * detune + 0.18 * shimmer + mods["width_b"]
    motion = 0.44 * lfo_depth + 0.24 * lfo_rate + 0.18 * delay + 0.14 * chorus + mods["motion_b"]
    tension = 0.27 * reso + 0.24 * drive + 0.17 * (255 - sustain) + 0.17 * (255 - cutoff) + 0.15 * fenv + mods["tension_b"]
    space = 0.55 * reverb + 0.22 * delay + 0.15 * release + 0.08 * shimmer + mods["space_b"]
    bloom = 0.30 * attack + 0.23 * release + 0.17 * reverb + 0.14 * sustain + 0.16 * fenv_dec + mods["bloom_b"]

    def macro(val: float, field_idx: int) -> int:
        v = val + jitter(hash32(h, 0xA5), field_idx, 3)
        return clamp(v, 8, 250)

    rec = bytearray()
    rec += arm_name_id(idx).to_bytes(2, "little")
    rec += bytes([cat, scene, tex, engine, wave1, wave2])
    rec += bytes([p[k] for k in (
        "detune", "mix", "sub", "noise", "cutoff", "reso")])
    rec += bytes([ftype, p["drive"], p["attack"], p["decay"], p["sustain"], p["release"],
                  p["lfo_rate"], p["lfo_depth"], lfo_shape, p["glide"],
                  p["reverb"], p["delay"], p["chorus"], p["shimmer"]])
    rec += bytes([macro(warmth, 0), macro(air, 1), macro(grit, 2), macro(width, 3),
                  macro(motion, 4), macro(tension, 5), macro(space, 6), macro(bloom, 7)])
    rec += bytes([p["fenv"], p["fenv_dec"], vel, p["penv"]])
    assert len(rec) == 40, len(rec)
    return bytes(rec)

# ---------------------------------------------------------------------------
# 4. VALIDATION
# ---------------------------------------------------------------------------
def validate_content() -> None:
    errors = []
    if len(FEELS) != 16:
        errors.append(f"FEELS must have 16 entries, got {len(FEELS)}")
    if len(ADJECTIVES) != 64:
        errors.append(f"ADJECTIVES must have 64 entries, got {len(ADJECTIVES)}")
    if len(NOUNS) != 64:
        errors.append(f"NOUNS must have 64 entries, got {len(NOUNS)}")
    if len(set(ADJECTIVES)) != len(ADJECTIVES):
        errors.append("duplicate adjectives")
    if len(set(NOUNS)) != len(NOUNS):
        errors.append("duplicate nouns")
    if len(ARCHETYPES) != 16:
        errors.append("need 16 archetypes")
    all_scenes, all_tex, all_subs = set(), set(), set()
    for c, f in enumerate(FEELS):
        nm = f["name"]
        if not nm.isupper() or len(nm) > 11:
            errors.append(f"cat {c}: bad name {nm!r}")
        if not CATEGORY_SUBS[c].isascii():
            errors.append(f"cat {c}: non-ascii subtitle")
        if len(f["scenes"]) != 16:
            errors.append(f"cat {c}: {len(f['scenes'])} scenes")
        if len(f["textures"]) != 16:
            errors.append(f"cat {c}: {len(f['textures'])} textures")
        for kind, arr, lo, hi, seen in (("scene", f["scenes"], 35, 65, all_scenes),
                                        ("texture", f["textures"], 30, 65, all_tex)):
            for i, s in enumerate(arr):
                if not s.isascii():
                    errors.append(f"{nm} {kind} {i}: non-ASCII: {s!r}")
                if '"' in s or "\\" in s:
                    errors.append(f"{nm} {kind} {i}: quote/backslash: {s!r}")
                if not (lo <= len(s) <= hi):
                    errors.append(f"{nm} {kind} {i}: len {len(s)} not {lo}..{hi}: {s!r}")
                if kind == "scene" and not s[0].isupper():
                    errors.append(f"{nm} scene {i}: not capitalized: {s!r}")
                if kind == "texture" and not s[0].islower():
                    errors.append(f"{nm} texture {i}: not lower-case: {s!r}")
                if s[-1] in ".!?,;:":
                    errors.append(f"{nm} {kind} {i}: trailing punctuation: {s!r}")
                if s in seen:
                    errors.append(f"{nm} {kind} {i}: duplicate phrase: {s!r}")
                seen.add(s)
                # Em dash or other non-ASCII is rejected above; ASCII only.
    for sub in CATEGORY_SUBS:
        if sub in all_subs:
            errors.append(f"duplicate subtitle {sub!r}")
        all_subs.add(sub)
    if errors:
        print("CONTENT VALIDATION FAILED:", file=sys.stderr)
        for e in errors:
            print("  -", e, file=sys.stderr)
        raise SystemExit(1)

# ---------------------------------------------------------------------------
# 5. EMIT src/presets.s
# ---------------------------------------------------------------------------
def emit_presets(records: list[bytes]) -> str:
    out = []
    out.append("/* CELLULOID 86 - 4,096 score-ready presets. GENERATED by tools/gen_presets.py. */")
    out.append("/* Do not edit by hand. Build needs only GNU as + GNU ld (no Python).       */")
    out.append("/* Record: 40 bytes, index = category*256 + scene*16 + texture.              */")
    out.append(".intel_syntax noprefix")
    out.append('.include "celluloid.inc"')
    out.append("")
    out.append(".section .rodata")
    out.append(".balign 16")
    out.append(".globl preset_table")
    out.append(".type preset_table, @object")
    out.append("preset_table:")
    for i, r in enumerate(records):
        c, s, t = i // 256, (i // 16) % 16, i % 16
        body = ", ".join(f"0x{b:02X}" for b in r)
        out.append(f"  .byte {body}  /* {i:04d} c{c:02d} s{s:02d} t{t:02d} */")
    out.append(".size preset_table, .-preset_table")
    out.append("")
    out.append('.section .note.GNU-stack,"",@progbits')
    out.append("")
    return "\n".join(out)

# ---------------------------------------------------------------------------
# 6. EMIT src/preset_text.s
# ---------------------------------------------------------------------------
def asm_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

def emit_text() -> str:
    o = []
    A = o.append
    A("/* CELLULOID 86 - feel names, scene/texture phrases and pure-asm lookup API. */")
    A("/* GENERATED by tools/gen_presets.py. Do not edit by hand.                    */")
    A(".intel_syntax noprefix")
    A('.include "celluloid.inc"')
    A("")
    A(".section .rodata")
    A("")
    # Category names & subtitles
    A(".balign 8")
    for c, f in enumerate(FEELS):
        A(f".Lcat_name_{c}: .asciz {asm_str(f['name'])}")
        A(f".Lcat_sub_{c}:  .asciz {asm_str(f['sub'])}")
    A("")
    for c, f in enumerate(FEELS):
        for s, phrase in enumerate(f["scenes"]):
            A(f".Lscene_{c}_{s}: .asciz {asm_str(phrase)}")
    A("")
    for c, f in enumerate(FEELS):
        for t, phrase in enumerate(f["textures"]):
            A(f".Ltexture_{c}_{t}: .asciz {asm_str(phrase)}")
    A("")
    for i, w in enumerate(ADJECTIVES):
        A(f".Ladj_{i}: .asciz {asm_str(w)}")
    for i, w in enumerate(NOUNS):
        A(f".Lnoun_{i}: .asciz {asm_str(w)}")
    A("")
    # pointer tables
    A(".balign 8")
    A(".Lcat_name_ptrs:")
    for c in range(16):
        A(f"  .quad .Lcat_name_{c}")
    A(".Lcat_sub_ptrs:")
    for c in range(16):
        A(f"  .quad .Lcat_sub_{c}")
    A(".Ladj_ptrs:")
    for i in range(64):
        A(f"  .quad .Ladj_{i}")
    A(".Lnoun_ptrs:")
    for i in range(64):
        A(f"  .quad .Lnoun_{i}")
    A("")
    A("/* 256 scene pointers: index = category*16 + scene */")
    A(".balign 8")
    A(".Lscene_ptrs:")
    for c in range(16):
        for s in range(16):
            A(f"  .quad .Lscene_{c}_{s}")
    A("/* 256 texture pointers: index = category*16 + texture */")
    A(".balign 8")
    A(".Ltexture_ptrs:")
    for c in range(16):
        for t in range(16):
            A(f"  .quad .Ltexture_{c}_{t}")
    A("")
    A(".section .text")
    A("")
    def func(name: str, body: list[str]) -> None:
        A(f".globl {name}")
        A(f".type {name}, @function")
        A(f"{name}:")
        for line in body:
            A(line)
        A(f".size {name}, .-{name}")
        A("")
    func("preset_count", [
        "    mov eax, PRESET_COUNT",
        "    ret",
    ])
    func("preset_category_count", [
        "    mov eax, CATEGORY_COUNT",
        "    ret",
    ])
    func("preset_get", [
        "    test edi, edi",
        "    jns .Lpg_lo_ok",
        "    xor edi, edi",
        ".Lpg_lo_ok:",
        f"    cmp edi, PRESET_COUNT - 1",
        "    jle .Lpg_hi_ok",
        "    mov edi, PRESET_COUNT - 1",
        ".Lpg_hi_ok:",
        "    mov eax, edi",
        "    imul rax, rax, PRESET_SIZE",
        "    lea rcx, [rip + preset_table]",
        "    add rax, rcx",
        "    ret",
    ])
    # local helpers
    A("/* .Lcopy_no_nul(rdi=dst, rsi=src) -> rax=len; copies bytes, no terminator */")
    A(".Lcopy_no_nul:")
    A("    xor eax, eax")
    A(".Lcn_loop:")
    A("    mov dl, BYTE PTR [rsi + rax]")
    A("    test dl, dl")
    A("    je .Lcn_done")
    A("    mov BYTE PTR [rdi + rax], dl")
    A("    inc rax")
    A("    jmp .Lcn_loop")
    A(".Lcn_done:")
    A("    ret")
    A("")
    A("/* .Lcopy_str(rdi=dst, rsi=src) -> rax=len; copies bytes and writes NUL */")
    A(".Lcopy_str:")
    A("    call .Lcopy_no_nul")
    A("    mov BYTE PTR [rdi + rax], 0")
    A("    ret")
    A("")
    func("preset_category_name", [
        "    mov eax, edi",
        "    and eax, CATEGORY_COUNT - 1",
        "    lea rcx, [rip + .Lcat_name_ptrs]",
        "    mov rax, QWORD PTR [rcx + rax*8]",
        "    ret",
    ])
    func("preset_category_sub", [
        "    mov eax, edi",
        "    and eax, CATEGORY_COUNT - 1",
        "    lea rcx, [rip + .Lcat_sub_ptrs]",
        "    mov rax, QWORD PTR [rcx + rax*8]",
        "    ret",
    ])
    func("preset_build_scene", [
        "    mov r8, rsi",
        "    movzx eax, BYTE PTR [rdi + PR_CAT]",
        "    and eax, CATEGORY_COUNT - 1",
        "    shl eax, 4",
        "    movzx ecx, BYTE PTR [rdi + PR_SCENE]",
        "    and ecx, 15",
        "    or eax, ecx",
        "    lea rdx, [rip + .Lscene_ptrs]",
        "    mov rsi, QWORD PTR [rdx + rax*8]",
        "    mov rdi, r8",
        "    call .Lcopy_str",
        "    ret",
    ])
    func("preset_build_texture", [
        "    mov r8, rsi",
        "    movzx eax, BYTE PTR [rdi + PR_CAT]",
        "    and eax, CATEGORY_COUNT - 1",
        "    shl eax, 4",
        "    movzx ecx, BYTE PTR [rdi + PR_TEXTURE]",
        "    and ecx, 15",
        "    or eax, ecx",
        "    lea rdx, [rip + .Ltexture_ptrs]",
        "    mov rsi, QWORD PTR [rdx + rax*8]",
        "    mov rdi, r8",
        "    call .Lcopy_str",
        "    ret",
    ])
    func("preset_build_name", [
        "    push rbx",
        "    push r12",
        "    push r13",
        "    mov rbx, rdi",
        "    mov r12, rsi",
        "    mov r13, rsi",
        "    movzx eax, WORD PTR [rbx + PR_NAME_ID]",
        "    and eax, 4095",
        "    mov ecx, eax",
        "    and ecx, 63",
        "    shr eax, 6",
        "    lea rdx, [rip + .Ladj_ptrs]",
        "    mov rsi, QWORD PTR [rdx + rcx*8]",
        "    mov rdi, r12",
        "    call .Lcopy_no_nul",
        "    add r12, rax",
        "    mov BYTE PTR [r12], 0x20",
        "    inc r12",
        "    movzx eax, WORD PTR [rbx + PR_NAME_ID]",
        "    and eax, 4095",
        "    shr eax, 6",
        "    lea rdx, [rip + .Lnoun_ptrs]",
        "    mov rsi, QWORD PTR [rdx + rax*8]",
        "    mov rdi, r12",
        "    call .Lcopy_no_nul",
        "    add r12, rax",
        "    mov BYTE PTR [r12], 0",
        "    mov rax, r12",
        "    sub rax, r13",
        "    pop r13",
        "    pop r12",
        "    pop rbx",
        "    ret",
    ])
    func("preset_build_desc", [
        "    push rbx",
        "    push r12",
        "    push r13",
        "    mov rbx, rdi",
        "    mov r12, rsi",
        "    /* scene */",
        "    call preset_build_scene",
        "    mov r13, rax",
        "    /* em dash separator: space, E2 80 94, space */",
        "    lea rdx, [r12 + r13]",
        "    mov BYTE PTR [rdx], 0x20",
        "    mov BYTE PTR [rdx + 1], 0xE2",
        "    mov BYTE PTR [rdx + 2], 0x80",
        "    mov BYTE PTR [rdx + 3], 0x94",
        "    mov BYTE PTR [rdx + 4], 0x20",
        "    add r13, 5",
        "    /* texture */",
        "    mov rdi, rbx",
        "    lea rsi, [r12 + r13]",
        "    call preset_build_texture",
        "    add r13, rax",
        "    mov BYTE PTR [r12 + r13], 0x2E",
        "    mov BYTE PTR [r12 + r13 + 1], 0",
        "    lea rax, [r13 + 1]",
        "    pop r13",
        "    pop r12",
        "    pop rbx",
        "    ret",
    ])
    A('.section .note.GNU-stack,"",@progbits')
    A("")
    return "\n".join(o)

# ---------------------------------------------------------------------------
# 7. MAIN
# ---------------------------------------------------------------------------
def main() -> int:
    validate_content()
    records = []
    for c in range(16):
        for s in range(16):
            for t in range(16):
                records.append(derive_record(c, s, t))
    assert len(records) == 4096
    assert len(set(records)) == 4096, "parameter records must all differ"

    # sanity on names & descriptions
    names = set()
    for i, r in enumerate(records):
        nid = int.from_bytes(r[0:2], "little")
        names.add((ADJECTIVES[nid & 63], NOUNS[nid >> 6]))
    assert len(names) == 4096, len(names)

    (ROOT / "src").mkdir(exist_ok=True)
    (ROOT / "src" / "presets.s").write_text(emit_presets(records), encoding="ascii")
    (ROOT / "src" / "preset_text.s").write_text(emit_text(), encoding="ascii")

    # brief deterministic summary
    print(f"presets: {len(records)} records, {len(records) * 40} bytes packed table")
    print(f"phrases: {sum(len(f['scenes']) for f in FEELS)} scenes + "
          f"{sum(len(f['textures']) for f in FEELS)} textures")
    print(f"names:   {len(ADJECTIVES)} adjectives x {len(NOUNS)} nouns = {len(names)} unique")
    for idx in (0, 173, 512 + 5 * 16 + 9, 155 * 16 + 12, 15 * 256 + 255):
        r = records[idx]
        nid = int.from_bytes(r[0:2], "little")
        c, s, t = r[2], r[3], r[4]
        print(f"  [{idx:04d}] {ADJECTIVES[nid & 63]} {NOUNS[nid >> 6]} | {FEELS[c]['name']} | "
              f"{FEELS[c]['scenes'][s]} — {FEELS[c]['textures'][t]}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

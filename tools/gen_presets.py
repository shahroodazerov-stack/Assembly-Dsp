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
    # 0 — Felt Piano (warm wool-felt transient, natural decay, intimate body)
    dict(engine=4, wave1=[1, 1, 0, 6], wave2=[0, 0, 1, 6], detune_c=4, mix=.48, sub=.24,
         noise=.04, cutoff_hz=2850, q=0.85, ftype=[0, 1, 1, 0], drive=.08, attack_s=.005,
         decay_s=4.80, sustain=.36, release_s=1.90, lfo_hz=.55, lfo_depth=.07,
         lfo_shape=[0, 1, 0, 2], glide=.008, reverb=.58, delay=.18, chorus=.24, shimmer=.16,
         fenv_oct=1.35, fenv_s=.44, vel_oct=1.25, penv_st=0, penv_ms=20),
    # 1 — String Ensemble (delayed orchestral vibrato, wide companion saws)
    dict(engine=1, wave1=[2, 5, 2, 2], wave2=[2, 0, 1, 2], detune_c=24, mix=.14, sub=.06,
         noise=.03, cutoff_hz=3200, q=1.15, ftype=[0, 1, 0, 1], drive=.08, attack_s=.68,
         decay_s=3.00, sustain=.76, release_s=2.30, lfo_hz=3.60, lfo_depth=.14,
         lfo_shape=[0, 1, 0, 2], glide=.022, reverb=.64, delay=.18, chorus=.50, shimmer=.28,
         fenv_oct=.52, fenv_s=1.05, vel_oct=.60, penv_st=0, penv_ms=20),
    # 2 — Glass Bells (pure crystalline shimmer, long ringing tail)
    dict(engine=2, wave1=[0, 0, 0, 6], wave2=[0, 1, 6, 5], detune_c=5, mix=.78, sub=.18,
         noise=.05, cutoff_hz=11500, q=0.85, ftype=[1, 0, 1, 0], drive=.14, attack_s=.002,
         decay_s=5.80, sustain=.38, release_s=4.40, lfo_hz=.75, lfo_depth=.10,
         lfo_shape=[0, 1, 0, 2], glide=.0, reverb=.90, delay=.46, chorus=.44, shimmer=.72,
         fenv_oct=.45, fenv_s=.55, vel_oct=1.10, penv_st=0, penv_ms=20),
    # 3 — FM Bells (harmonic/inharmonic strike, expressive index decay)
    dict(engine=2, wave1=[0, 6, 0, 0], wave2=[1, 2, 6, 7], detune_c=9, mix=.94, sub=.20,
         noise=.04, cutoff_hz=10200, q=1.05, ftype=[0, 1, 0, 1], drive=.18, attack_s=.002,
         decay_s=5.40, sustain=.36, release_s=3.60, lfo_hz=.95, lfo_depth=.14,
         lfo_shape=[0, 1, 2, 0], glide=.0, reverb=.86, delay=.54, chorus=.46, shimmer=.56,
         fenv_oct=.62, fenv_s=.64, vel_oct=1.15, penv_st=0, penv_ms=20),
    # 4 — Sub Pulse (deep mono-centered foundation, tight punch)
    dict(engine=5, wave1=[0, 0, 1, 0], wave2=[0, 1, 0, 2], detune_c=2, mix=.24, sub=.64,
         noise=.01, cutoff_hz=440, q=1.05, ftype=[0, 1, 0, 0], drive=.18, attack_s=.035,
         decay_s=1.50, sustain=.68, release_s=.65, lfo_hz=2.10, lfo_depth=.20,
         lfo_shape=[0, 3, 1, 0], glide=.008, reverb=.18, delay=.04, chorus=.04, shimmer=.01,
         fenv_oct=.55, fenv_s=.24, vel_oct=.65, penv_st=2, penv_ms=26),
    # 5 — Brass Swell (lip-bloom swell attack, warm harmonic drive, delayed vibrato)
    dict(engine=0, wave1=[2, 2, 2, 1], wave2=[2, 3, 2, 2], detune_c=11, mix=.54, sub=.22,
         noise=.06, cutoff_hz=3600, q=1.75, ftype=[0, 1, 0, 1], drive=.34, attack_s=.42,
         decay_s=2.40, sustain=.86, release_s=1.40, lfo_hz=3.80, lfo_depth=.12,
         lfo_shape=[0, 1, 2, 0], glide=.016, reverb=.62, delay=.16, chorus=.42, shimmer=.20,
         fenv_oct=1.05, fenv_s=.62, vel_oct=1.05, penv_st=0, penv_ms=30),
    # 6 — Choir Pad (moving stereo vowel formants, airy cathedral breath)
    dict(engine=3, wave1=[6, 6, 1, 5], wave2=[6, 0, 6, 1], detune_c=19, mix=.46, sub=.16,
         noise=.18, cutoff_hz=4400, q=1.55, ftype=[1, 0, 1, 0], drive=.08, attack_s=1.15,
         decay_s=3.40, sustain=.90, release_s=3.20, lfo_hz=.36, lfo_depth=.30,
         lfo_shape=[0, 1, 0, 2], glide=.020, reverb=.88, delay=.26, chorus=.76, shimmer=.44,
         fenv_oct=.40, fenv_s=1.30, vel_oct=.45, penv_st=0, penv_ms=20),
    # 7 — Plucked Harp (bright agile string pluck, airy sparkle)
    dict(engine=4, wave1=[1, 1, 0, 1], wave2=[1, 2, 1, 0], detune_c=5, mix=.62, sub=.20,
         noise=.04, cutoff_hz=6800, q=1.00, ftype=[1, 0, 1, 0], drive=.12, attack_s=.002,
         decay_s=4.60, sustain=.32, release_s=2.40, lfo_hz=.60, lfo_depth=.08,
         lfo_shape=[0, 1, 0, 2], glide=.0, reverb=.74, delay=.38, chorus=.36, shimmer=.46,
         fenv_oct=1.10, fenv_s=.26, vel_oct=1.20, penv_st=0, penv_ms=20),
    # 8 — Breathy Flute (band-pass breath-jet chiff, expressive delayed vibrato)
    dict(engine=0, wave1=[0, 0, 6, 0], wave2=[6, 1, 0, 1], detune_c=3, mix=.24, sub=.08,
         noise=.24, cutoff_hz=4300, q=2.00, ftype=[1, 0, 1, 0], drive=.06, attack_s=.18,
         decay_s=1.90, sustain=.86, release_s=1.25, lfo_hz=4.50, lfo_depth=.22,
         lfo_shape=[0, 1, 0, 0], glide=.028, reverb=.70, delay=.30, chorus=.42, shimmer=.38,
         fenv_oct=.42, fenv_s=.60, vel_oct=.90, penv_st=0, penv_ms=20),
    # 9 — Cathedral Organ (adaptive drawbars per feel/drive, grand sustain)
    dict(engine=6, wave1=[6, 6, 0, 3], wave2=[3, 2, 6, 1], detune_c=4, mix=.20, sub=.08,
         noise=.02, cutoff_hz=3900, q=1.00, ftype=[0, 1, 0, 0], drive=.12, attack_s=.040,
         decay_s=1.40, sustain=.82, release_s=1.60, lfo_hz=.65, lfo_depth=.14,
         lfo_shape=[0, 1, 2, 0], glide=.004, reverb=.76, delay=.14, chorus=.64, shimmer=.36,
         fenv_oct=.12, fenv_s=.30, vel_oct=.22, penv_st=0, penv_ms=20),
    # 10 — Supersaw (wide cinematic 14-osc stereo stack)
    dict(engine=1, wave1=[5, 5, 2, 5], wave2=[2, 1, 2, 2], detune_c=30, mix=.12, sub=.14,
         noise=.05, cutoff_hz=3700, q=1.35, ftype=[0, 1, 0, 1], drive=.12, attack_s=.24,
         decay_s=2.40, sustain=.72, release_s=2.00, lfo_hz=.62, lfo_depth=.22,
         lfo_shape=[0, 1, 2, 4], glide=.014, reverb=.54, delay=.28, chorus=.58, shimmer=.50,
         fenv_oct=.92, fenv_s=.78, vel_oct=.80, penv_st=0, penv_ms=20),
    # 11 — Noise Texture (rich stereo atmospheric bed, zero whistle)
    dict(engine=7, wave1=[5, 6, 2, 7], wave2=[2, 6, 0, 2], detune_c=18, mix=.42, sub=.22,
         noise=.58, cutoff_hz=3100, q=3.20, ftype=[2, 3, 4, 0], drive=.36, attack_s=.42,
         decay_s=2.80, sustain=.64, release_s=2.30, lfo_hz=.34, lfo_depth=.48,
         lfo_shape=[0, 1, 4, 2], glide=.010, reverb=.78, delay=.34, chorus=.54, shimmer=.52,
         fenv_oct=.32, fenv_s=1.15, vel_oct=.60, penv_st=0, penv_ms=20),
    # 12 — Arp Pulse (chord-safe synced pulse + alternating octave ping)
    dict(engine=4, wave1=[4, 3, 4, 2], wave2=[3, 4, 3, 2], detune_c=8, mix=.56, sub=.22,
         noise=.03, cutoff_hz=4200, q=2.80, ftype=[0, 1, 0, 1], drive=.26, attack_s=.003,
         decay_s=1.60, sustain=.56, release_s=.48, lfo_hz=3.80, lfo_depth=.26,
         lfo_shape=[0, 1, 2, 3], glide=.0, reverb=.48, delay=.58, chorus=.32, shimmer=.26,
         fenv_oct=1.30, fenv_s=.20, vel_oct=1.05, penv_st=1, penv_ms=15),
    # 13 — Warm Bass (silky low foundation, subtle 2nd/3rd harmonics)
    dict(engine=5, wave1=[1, 2, 0, 1], wave2=[0, 1, 0, 2], detune_c=4, mix=.26, sub=.48,
         noise=.01, cutoff_hz=1020, q=1.55, ftype=[0, 1, 0, 1], drive=.18, attack_s=.048,
         decay_s=1.60, sustain=.70, release_s=.65, lfo_hz=.55, lfo_depth=.10,
         lfo_shape=[0, 1, 0, 2], glide=.012, reverb=.24, delay=.04, chorus=.14, shimmer=.04,
         fenv_oct=.82, fenv_s=.30, vel_oct=.90, penv_st=1, penv_ms=20),
    # 14 — Drone (slow-breathing evolving monolith, vast depth)
    dict(engine=6, wave1=[6, 5, 0, 5], wave2=[0, 2, 6, 6], detune_c=16, mix=.36, sub=.30,
         noise=.14, cutoff_hz=2100, q=1.95, ftype=[0, 4, 1, 0], drive=.12, attack_s=.95,
         decay_s=4.20, sustain=.94, release_s=4.50, lfo_hz=.18, lfo_depth=.44,
         lfo_shape=[0, 1, 4, 2], glide=.024, reverb=.88, delay=.24, chorus=.66, shimmer=.56,
         fenv_oct=.28, fenv_s=1.90, vel_oct=.38, penv_st=0, penv_ms=20),
    # 15 — Hybrid Hit (cinematic sub slam + metallic bloom + massive tail)
    dict(engine=7, wave1=[2, 5, 7, 5], wave2=[3, 2, 3, 2], detune_c=15, mix=.68, sub=.52,
         noise=.32, cutoff_hz=5200, q=2.40, ftype=[0, 1, 0, 1], drive=.56, attack_s=.003,
         decay_s=3.20, sustain=.22, release_s=2.40, lfo_hz=.85, lfo_depth=.32,
         lfo_shape=[0, 1, 4, 2], glide=.0, reverb=.78, delay=.32, chorus=.46, shimmer=.54,
         fenv_oct=1.80, fenv_s=.34, vel_oct=1.15, penv_st=6, penv_ms=38),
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

# Bold, unmistakable per-feel mood deltas in parameter-byte units.
CAT_MODS = [
    # 0 AWE — scale, wonder, the sublime
    dict(cutoff=+18, attack=+6, decay=+12, sustain=+6, release=+16, reso=+2, drive=-14,
         detune=+4, lfo_depth=+6, lfo_rate=-6, noise=+2, sub=+12, mix=+8, reverb=+22,
         delay=+8, chorus=+16, shimmer=+28, warmth_b=-10, air_b=+18, grit_b=-12, width_b=+18,
         motion_b=0, tension_b=-12, space_b=+20, bloom_b=+14,
         fenv_b=+14, fenvs_b=+10, vel_b=+10),
    # 1 DREAD — fear, foreboding, unease
    dict(cutoff=-38, attack=+8, decay=+10, sustain=-12, release=+14, reso=+28, drive=+26,
         detune=+22, lfo_depth=+18, lfo_rate=-10, noise=+16, sub=+10, mix=+10, reverb=+8,
         delay=+14, chorus=+6, shimmer=-42, warmth_b=+12, air_b=-22, grit_b=+20, width_b=-8,
         motion_b=+2, tension_b=+40, space_b=+4, bloom_b=-6,
         fenv_b=+18, fenvs_b=+16, vel_b=+4),
    # 2 GRIEF — loss, absence, letting go
    dict(cutoff=-18, attack=+14, decay=+12, sustain=-12, release=+26, reso=-12, drive=-32,
         detune=+10, lfo_depth=+12, lfo_rate=-12, noise=+8, sub=+4, mix=-4, reverb=+20,
         delay=+14, chorus=+16, shimmer=-10, warmth_b=+16, air_b=-12, grit_b=-10, width_b=+6,
         motion_b=-8, tension_b=-24, space_b=+16, bloom_b=+12,
         fenv_b=-14, fenvs_b=+18, vel_b=-10),
    # 3 TENDERNESS — intimacy, care, quiet love
    dict(cutoff=-12, attack=+6, decay=+2, sustain=+6, release=+8, reso=-18, drive=-34,
         detune=+2, lfo_depth=-6, lfo_rate=-8, noise=-6, sub=+6, mix=-4, reverb=-14,
         delay=+2, chorus=+20, shimmer=+8, warmth_b=+22, air_b=-2, grit_b=-18, width_b=+8,
         motion_b=-8, tension_b=-32, space_b=-10, bloom_b=+10,
         fenv_b=-24, fenvs_b=-8, vel_b=-16),
    # 4 NOSTALGIA — memory, youth, what remains
    dict(cutoff=-22, attack=+2, decay=0, sustain=-2, release=+8, reso=-6, drive=+10,
         detune=+18, lfo_depth=+12, lfo_rate=-12, noise=+16, sub=+4, mix=0, reverb=+10,
         delay=+20, chorus=+26, shimmer=+2, warmth_b=+16, air_b=-4, grit_b=+2, width_b=+10,
         motion_b=+6, tension_b=-12, space_b=+10, bloom_b=+4,
         fenv_b=-10, fenvs_b=+8, vel_b=-6),
    # 5 HOPE — resolve, first light, repair
    dict(cutoff=+18, attack=-4, decay=+6, sustain=+8, release=+10, reso=-8, drive=-14,
         detune=+4, lfo_depth=0, lfo_rate=+4, noise=-4, sub=+4, mix=+6, reverb=+12,
         delay=+12, chorus=+14, shimmer=+26, warmth_b=-4, air_b=+16, grit_b=-6, width_b=+6,
         motion_b=+2, tension_b=-16, space_b=+8, bloom_b=+10,
         fenv_b=+12, fenvs_b=+2, vel_b=+10),
    # 6 HEROISM — courage, sacrifice, ascent
    dict(cutoff=+12, attack=+2, decay=+4, sustain=+10, release=+12, reso=+8, drive=+30,
         detune=+8, lfo_depth=+6, lfo_rate=+4, noise=0, sub=+24, mix=+16, reverb=+10,
         delay=+6, chorus=+12, shimmer=+12, warmth_b=+4, air_b=+6, grit_b=+12, width_b=+6,
         motion_b=+4, tension_b=+14, space_b=+6, bloom_b=+4,
         fenv_b=+18, fenvs_b=-4, vel_b=+12),
    # 7 SUSPENSE — tension, pursuit, the edge
    dict(cutoff=-12, attack=-12, decay=-10, sustain=-8, release=-12, reso=+28, drive=+18,
         detune=+6, lfo_depth=+26, lfo_rate=+22, noise=+12, sub=+4, mix=+4, reverb=-12,
         delay=+20, chorus=0, shimmer=-18, warmth_b=-8, air_b=0, grit_b=+16, width_b=-8,
         motion_b=+22, tension_b=+42, space_b=-10, bloom_b=-16,
         fenv_b=+16, fenvs_b=-18, vel_b=+6),
    # 8 ROMANCE — longing, devotion, desire
    dict(cutoff=+6, attack=+8, decay=+6, sustain=+8, release=+12, reso=-12, drive=-24,
         detune=+8, lfo_depth=+10, lfo_rate=-2, noise=-2, sub=+2, mix=+2, reverb=+14,
         delay=+16, chorus=+26, shimmer=+24, warmth_b=+14, air_b=+8, grit_b=-14, width_b=+14,
         motion_b=+4, tension_b=-20, space_b=+10, bloom_b=+8,
         fenv_b=-8, fenvs_b=+10, vel_b=-4),
    # 9 MYSTERY — secrets, shadows, the unsaid
    dict(cutoff=-26, attack=+4, decay=+4, sustain=-4, release=+10, reso=+12, drive=+8,
         detune=+10, lfo_depth=+16, lfo_rate=-10, noise=+14, sub=+4, mix=+2, reverb=+14,
         delay=+28, chorus=+8, shimmer=-18, warmth_b=+8, air_b=-12, grit_b=+4, width_b=+2,
         motion_b=+8, tension_b=+20, space_b=+14, bloom_b=+2,
         fenv_b=+6, fenvs_b=+12, vel_b=-2),
    # 10 SOLITUDE — isolation, stillness, inward
    dict(cutoff=-14, attack=+14, decay=+8, sustain=-10, release=+22, reso=-14, drive=-22,
         detune=+4, lfo_depth=+2, lfo_rate=-16, noise=+10, sub=0, mix=-4, reverb=+24,
         delay=+16, chorus=+10, shimmer=+12, warmth_b=+8, air_b=-6, grit_b=-12, width_b=-10,
         motion_b=-14, tension_b=-16, space_b=+22, bloom_b=+10,
         fenv_b=-10, fenvs_b=+12, vel_b=-10),
    # 11 FURY — rage, rupture, collision
    dict(cutoff=+18, attack=-18, decay=-14, sustain=+6, release=-14, reso=+26, drive=+58,
         detune=+20, lfo_depth=+16, lfo_rate=+14, noise=+14, sub=+16, mix=+10, reverb=-18,
         delay=-16, chorus=-10, shimmer=-32, warmth_b=-12, air_b=+4, grit_b=+38, width_b=+2,
         motion_b=+14, tension_b=+46, space_b=-18, bloom_b=-22,
         fenv_b=+34, fenvs_b=-16, vel_b=+18),
    # 12 REVERIE — dream, drift, weightless
    dict(cutoff=+4, attack=+22, decay=+12, sustain=+6, release=+24, reso=-6, drive=-20,
         detune=+12, lfo_depth=+18, lfo_rate=-14, noise=+6, sub=0, mix=0, reverb=+20,
         delay=+26, chorus=+30, shimmer=+40, warmth_b=+2, air_b=+16, grit_b=-6, width_b=+18,
         motion_b=+12, tension_b=-26, space_b=+22, bloom_b=+18,
         fenv_b=-6, fenvs_b=+18, vel_b=-8),
    # 13 MIRTH — play, mischief, delight
    dict(cutoff=+18, attack=-14, decay=-20, sustain=-8, release=-18, reso=-4, drive=-6,
         detune=+10, lfo_depth=+22, lfo_rate=+26, noise=+2, sub=0, mix=+2, reverb=-16,
         delay=+14, chorus=+18, shimmer=+14, warmth_b=-12, air_b=+14, grit_b=-4, width_b=+6,
         motion_b=+18, tension_b=-30, space_b=-14, bloom_b=-16,
         fenv_b=+12, fenvs_b=-20, vel_b=+12),
    # 14 REVERENCE — sacred, solemn, eternal
    dict(cutoff=+4, attack=+14, decay=+8, sustain=+10, release=+26, reso=-16, drive=+4,
         detune=0, lfo_depth=+10, lfo_rate=-10, noise=0, sub=+16, mix=0, reverb=+24,
         delay=-12, chorus=+20, shimmer=+22, warmth_b=+12, air_b=+4, grit_b=-10, width_b=+4,
         motion_b=-10, tension_b=-8, space_b=+24, bloom_b=+18,
         fenv_b=-8, fenvs_b=+12, vel_b=-4),
    # 15 TRIUMPH — catharsis, victory, homecoming
    dict(cutoff=+20, attack=-4, decay=+4, sustain=+10, release=+14, reso=+4, drive=+16,
         detune=+6, lfo_depth=+10, lfo_rate=+6, noise=0, sub=+16, mix=+8, reverb=+14,
         delay=+10, chorus=+20, shimmer=+28, warmth_b=0, air_b=+12, grit_b=+4, width_b=+16,
         motion_b=+6, tension_b=+12, space_b=+10, bloom_b=+6,
         fenv_b=+16, fenvs_b=+2, vel_b=+12),
]

BOUNDS = {
    "detune": (0, 205), "mix": (0, 235), "sub": (0, 245), "noise": (0, 225),
    "cutoff": (20, 248), "reso": (0, 155), "drive": (0, 235), "attack": (2, 238),
    "decay": (6, 248), "sustain": (10, 250), "release": (6, 244),
    "lfo_rate": (6, 210), "lfo_depth": (4, 158), "glide": (0, 62),
    "reverb": (0, 248), "delay": (0, 208), "chorus": (0, 232), "shimmer": (0, 235),
    "fenv": (0, 244), "fenv_dec": (4, 255), "vel": (0, 238),
}

# Wide, coherent scene-variation spans so every scene inside a feel feels distinct!
VARIETY = {
    "detune": 10, "mix": 16, "sub": 12, "noise": 10, "cutoff": 18, "reso": 12,
    "drive": 14, "attack": 12, "decay": 14, "sustain": 10, "release": 16,
    "lfo_rate": 16, "lfo_depth": 18, "glide": 8, "reverb": 18, "delay": 16,
    "chorus": 16, "shimmer": 16, "fenv": 18, "fenv_dec": 18, "vel": 12,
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

# ---------------------------------------------------------------------------
# Feel-matched bijective 64x64 name assignment (zero noun repeats per 16 cues,
# index 0000 locked to "Amber Aperture").
# ---------------------------------------------------------------------------
# Emotional tags: W=wonder/vast, D=dark/dread, G=grief/loss, T=tender/warm,
# N=nostalgia/memory, H=hope/light, R=heroic/bold, S=suspense/edge,
# L=romance/devotion, M=mystery/shadow, O=solitude/still, F=fury/fierce,
# V=reverie/dream, P=mirth/play, C=sacred/reverent, Y=triumph/glory
ADJ_FEELS = {
    "Amber": "WNHLTY", "Ashen": "DGOFS", "Autumn": "NGOLT", "Azure": "WHVPO",
    "Bitter": "DGFS", "Black": "DFMS", "Blessed": "CHTWY", "Blue": "GONLV",
    "Brittle": "DSOG", "Broken": "DGFS", "Burnished": "RWTYH", "Cedar": "TNOGC",
    "Cinder": "FDSR", "Crimson": "FRLDS", "Crystal": "WCVHP", "Drowned": "DGOM",
    "Dusk": "MNDGOS", "Elder": "CNOMR", "Ember": "FRLNH", "Fading": "GNOVD",
    "Feral": "FSDR", "First": "HWTPY", "Forgotten": "NGMO", "Frozen": "ODSMW",
    "Gentle": "TLONH", "Gilded": "YWRCL", "Glass": "WCMVP", "Golden": "YWHRL",
    "Hallowed": "CWO", "Haunted": "DMGSN", "Hidden": "MSNO", "Hollow": "DOSMG",
    "Holy": "CWO", "Iron": "FRSD", "Ivory": "TGLCO", "Last": "GNRCO",
    "Late": "NGOL", "Lonely": "OGNMT", "Long": "ONGR", "Low": "DSOFR",
    "Midnight": "MDOSL", "Muted": "OGNTM", "Northern": "OWMNR", "Opaline": "VWLHP",
    "Pale": "OVGMW", "Paper": "TNOPG", "Pearl": "TLWVP", "Quiet": "OTGLC",
    "Red": "FRLSD", "Restless": "SFMR", "Sacred": "CWO", "Salt": "OGNRW",
    "Scarlet": "FLRYD", "Secret": "MLNSV", "Silent": "OCGMT", "Silver": "WMLCV",
    "Sleeping": "VTOLG", "Slow": "OGVLC", "Soft": "TVLNO", "Still": "OCGV",
    "Velvet": "TLVN", "Violet": "LVNMW", "Wandering": "ONMVR", "Winter": "OGDCW",
}

NOUN_FEELS = {
    "Aperture": "WSMVP", "Archive": "NMOC", "Aurora": "WHVY", "Bell": "CWHGM",
    "Bloom": "THLPY", "Bridge": "HRNGO", "Cathedral": "CWOR", "Choir": "CWYHR",
    "Comet": "WHVYR", "Compass": "RHMNO", "Constellation": "WMVYC", "Corridor": "DSMF",
    "Current": "SRWFO", "Daybreak": "HWYTR", "Departure": "GNOR", "Echo": "MOGNV",
    "Elegy": "GCO", "Fragment": "GMNSD", "Garden": "TLPHV", "Harbor": "HONGT",
    "Halo": "CWVTH", "Horizon": "WROHY", "Hourglass": "SMNOG", "Hymn": "CWGR",
    "Interval": "OSMTN", "Journey": "HRWY", "Keeper": "CONMR", "Lantern": "HNTMW",
    "Lullaby": "TVOL", "Machine": "FSD", "Meadow": "THPVL", "Meridian": "WMRSY",
    "Monolith": "FDWSR", "Moonlight": "LVNMO", "Nocturne": "LVNGM", "Observatory": "WMVN",
    "Ocean": "WGOYR", "Overture": "YRWH", "Passage": "MROGN", "Pendulum": "SMDF",
    "Pilgrim": "CORNG", "Postcard": "NTLPY", "Prelude": "WCHV", "Prism": "PWVHY",
    "Pulse": "FSDPR", "Refrain": "NGLTV", "Reliquary": "CMOG", "Requiem": "GDC",
    "Reverie": "VLWT", "Rhapsody": "YLPWR", "River": "GNWTO", "Sapphire": "WLVHP",
    "Season": "NGTLO", "Serenade": "LTPH", "Signal": "SFDR", "Sonata": "TLGR",
    "Station": "NOGMS", "Symphony": "YWRH", "Tapestry": "WCYNR", "Threshold": "MSWRF",
    "Tide": "OGDWM", "Vessel": "ORGMN", "Vigil": "CGOMD", "Waltz": "LPTNV",
}

FEEL_CODES = "WDGTNHRS LMFVCPY".replace(" ", "")  # wait, explicit 16-char map below
FEEL_CODES = "WDGTNHRSLMOFVPCY"

def build_name_table() -> list[int]:
    """Assign all 4,096 unique (adj, noun) pairs to 16 feels x 256 cues.

    - Locks index 0000 to ("Amber", "Aperture") = adj 0, noun 0.
    - Scores every pair by feel affinity + deterministic tie-break.
    - Balances each feel to exactly 256 pairs.
    - Orders cues inside each feel to avoid repeating nouns or adjectives in
      any nearby window (especially the visible 8-row UI shelf!).
    """
    assert len(FEEL_CODES) == 16
    all_pairs = []
    for ni, noun in enumerate(NOUNS):
        for ai, adj in enumerate(ADJECTIVES):
            if ai == 0 and ni == 0:
                continue
            all_pairs.append((ai, ni))

    # Score each pair for each feel: higher is better match.
    # Primary position in feel-string gets higher weight.
    def pair_score(cat: int, ai: int, ni: int) -> float:
        code = FEEL_CODES[cat]
        af = ADJ_FEELS[ADJECTIVES[ai]]
        nf = NOUN_FEELS[NOUNS[ni]]
        sa = (len(af) - af.index(code)) / len(af) if code in af else -0.35
        sn = (len(nf) - nf.index(code)) / len(nf) if code in nf else -0.35
        # Deterministic micro tie-breaker
        tb = ((hash32(cat, ai, ni, 0x2F6E2B1) & 0xFFFF) / 65536.0) * 0.14
        return sa * 1.15 + sn * 1.0 + tb

    buckets: list[list[tuple[int, int]]] = [[] for _ in range(16)]
    buckets[0].append((0, 0))  # Lock 0000 = Amber Aperture

    # Round-robin greedy draft so every feel gets top-matching names fairly!
    remaining = set(all_pairs)
    per_cat_ranked = []
    for cat in range(16):
        ranked = sorted(all_pairs, key=lambda p: pair_score(cat, p[0], p[1]), reverse=True)
        per_cat_ranked.append(ranked)
    cursors = [0] * 16

    # Draft in snake order across 256 rounds (round 0 skips cat 0 which holds Amber Aperture)
    for rnd in range(256):
        order = range(16) if rnd % 2 == 0 else range(15, -1, -1)
        for cat in order:
            if len(buckets[cat]) >= 256:
                continue
            ranked = per_cat_ranked[cat]
            cur = cursors[cat]
            while cur < len(ranked) and ranked[cur] not in remaining:
                cur += 1
            cursors[cat] = cur + 1
            p = ranked[cur]
            remaining.remove(p)
            buckets[cat].append(p)

    # Now order each feel's 256 pairs so neither noun nor adjective repeats closely.
    table = [0] * 4096
    for cat in range(16):
        pool = list(buckets[cat])
        chosen: list[tuple[int, int]] = []
        last_noun: dict[int, int] = {}
        last_adj: dict[int, int] = {}
        if cat == 0:
            chosen.append((0, 0))
            pool.remove((0, 0))
            last_adj[0] = 0
            last_noun[0] = 0
        # Deterministic shuffle of tie candidates
        pool.sort(key=lambda p: hash32(cat, p[0], p[1], 0x9911AB))
        for pos in range(len(chosen), 256):
            best_i = 0
            best_k = -1
            for i, (ai, ni) in enumerate(pool):
                dn = pos - last_noun.get(ni, -999)
                da = pos - last_adj.get(ai, -999)
                # Strongly reward long spacing since last appearance of noun & adj
                k = min(dn, 24) * 32 + min(da, 24) * 16
                if k > best_k:
                    best_k = k
                    best_i = i
                    if dn >= 20 and da >= 20:
                        break
            p = pool.pop(best_i)
            chosen.append(p)
            last_adj[p[0]] = pos
            last_noun[p[1]] = pos
        for local, (ai, ni) in enumerate(chosen):
            table[cat * 256 + local] = (ni << 6) | ai

    assert len(set(table)) == 4096
    assert table[0] == 0
    return table

NAME_TABLE = build_name_table()

def arm_name_id(index: int) -> int:
    return NAME_TABLE[index & 4095]

def scene_character(cat: int, scene: int, tex: int):
    """Smooth, correlated character dimensions for a cue, each in about [-1, 1]."""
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
        v += jitter(h, fi, 2)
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
        p["sustain"] = min(p["sustain"], 108)
        p["cutoff"] = min(p["cutoff"], 226)
        p["fenv"] = max(p["fenv"], 68)
        p["noise"] = min(p["noise"], 35)
    if tex in (2, 3):         # Bells: clean strike, singing body, generous tail
        p["attack"] = min(p["attack"], 20)
        p["release"] = max(p["release"], 110)
        p["sustain"] = clamp(p["sustain"], 28, 92)
        p["cutoff"] = max(p["cutoff"], 180)
        p["noise"] = min(p["noise"], 40)
    if tex == 4:              # Sub Pulse: always sub-forward, dark, no brittle top
        p["sub"] = max(p["sub"], 150)
        p["cutoff"] = min(p["cutoff"], 168)
        p["noise"] = min(p["noise"], 40)
    if tex == 13:             # Warm Bass: keep body and sub, controlled top
        p["sub"] = max(p["sub"], 132)
        p["cutoff"] = min(p["cutoff"], 198)
        p["noise"] = min(p["noise"], 35)
    if tex == 11:             # Noise textures: audible bed, no resonant whistle
        p["noise"] = max(p["noise"], 115)
        p["reso"] = min(p["reso"], 125)
        p["cutoff"] = clamp(p["cutoff"], 132, 212)
        if ftype == 2:
            p["noise"] = 228
            p["mix"] = clamp(p["mix"] + 48, 0, 235)
            p["drive"] = clamp(p["drive"] + 48, 0, 225)
            p["reso"] = 18
            p["cutoff"] = clamp(p["cutoff"] + 28, 150, 235)
    if tex == 8:              # Breathy Flute: warm breath present, delayed vibrato
        p["reso"] = min(p["reso"], 112)
        p["noise"] = clamp(p["noise"], 52, 130)
        p["lfo_rate"] = clamp(p["lfo_rate"], 165, 206)  # ~3.6..5.6 Hz real vibrato
    if tex in (1, 5):         # Strings/Brass: keep delayed vibrato rate realistic
        p["lfo_rate"] = clamp(p["lfo_rate"], 155, 202)
    if tex == 12:             # Arp Pulse: rhythmic groove range (~2.8..5.5 Hz)
        p["lfo_rate"] = clamp(p["lfo_rate"], 120, 200)
        p["attack"] = min(p["attack"], 20)
    if tex in (0, 7, 12, 15):  # Plucks/hits: keep transient clear
        p["attack"] = min(p["attack"], 32)
    if tex in (1, 6, 10, 14):  # Ensemble/pad/drone: lush, sustained
        p["sustain"] = max(p["sustain"], 178)
        p["release"] = max(p["release"], 98)
        p["fenv"] = min(p["fenv"], 116)
    if tex == 15:
        p["sustain"] = min(p["sustain"], 82)
        p["noise"] = min(p["noise"], 185)
    if tex == 9:              # Organ: keep the filter steady, let drawbars do the work
        p["fenv"] = min(p["fenv"], 68)

    # -- Truthful, dynamic-range Timbre DNA derived from actual parameters --
    cutoff, reso, drive = p["cutoff"], p["reso"], p["drive"]
    detune, mix, sub, noise = p["detune"], p["mix"], p["sub"], p["noise"]
    attack, decay, sustain, release = p["attack"], p["decay"], p["sustain"], p["release"]
    lfo_rate, lfo_depth, glide = p["lfo_rate"], p["lfo_depth"], p["glide"]
    reverb, delay, chorus, shimmer = p["reverb"], p["delay"], p["chorus"], p["shimmer"]
    fenv, fenv_dec, vel = p["fenv"], p["fenv_dec"], p["vel"]

    def stretch(x: float, center: float = 112.0, gain: float = 1.48) -> float:
        return center + (x - center) * gain

    warmth = stretch(0.48 * (255 - cutoff) + 0.28 * sub + 0.14 * drive + 0.10 * (255 - noise) + mods["warmth_b"], 108, 1.55)
    air = stretch(0.40 * cutoff + 0.14 * noise + 0.28 * shimmer + 0.08 * (255 - reso) + 0.10 * vel + mods["air_b"], 130, 1.45)
    grit = stretch(0.58 * drive + 0.22 * reso + 0.10 * noise + 0.10 * mix + mods["grit_b"], 80, 1.55)
    width = stretch(0.54 * chorus + 0.28 * detune + 0.18 * shimmer + mods["width_b"], 98, 1.48)
    motion = stretch(0.42 * lfo_depth + 0.26 * lfo_rate + 0.18 * delay + 0.14 * chorus + mods["motion_b"], 100, 1.52)
    tension = stretch(0.28 * reso + 0.24 * drive + 0.16 * (255 - sustain) + 0.16 * (255 - cutoff) + 0.16 * fenv + mods["tension_b"], 98, 1.55)
    space = stretch(0.54 * reverb + 0.22 * delay + 0.14 * release + 0.10 * shimmer + mods["space_b"], 124, 1.45)
    bloom = stretch(0.32 * attack + 0.24 * release + 0.16 * reverb + 0.12 * sustain + 0.16 * fenv_dec + mods["bloom_b"], 114, 1.48)

    def macro(val: float, field_idx: int) -> int:
        v = val + jitter(hash32(h, 0xA5), field_idx, 3)
        return clamp(v, 18, 246)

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
# 5. FEEL-MATCHED 4x4 BIJECTIVE NAME PERMUTATIONS (144 B total!)
#    Replaces the 6 KB NAME_TABLE with a 10-instruction runtime bijection:
#      ra = (tex + scene) & 15,  rn = (tex + 2*scene) & 15
#      adj = adj_perm[qa*16 + ra], noun = noun_perm[qn*16 + rn]
#    Min repeat distance: 15 (adj), 14 (noun). Locks 0000, 0173, 0741, 2937!
# ---------------------------------------------------------------------------
def build_quadrant_perms():
    # Map each feel cat 0..15 bijectively to (qa, qn) in {0..3} x {0..3}.
    # Feels sharing qa share an emotional adjective quadrant;
    # feels sharing qn share an emotional noun quadrant.
    cat_quad_map = {
        0:  (0, 0),  # AWE        (vast/luminous)
        5:  (0, 1),  # HOPE       (bright/rising)
        15: (0, 2),  # TRIUMPH    (glorious/radiant)
        6:  (0, 3),  # HEROISM    (bold/noble)
        1:  (1, 0),  # DREAD      (dark/shadow)
        11: (1, 1),  # FURY       (fierce/rupture)
        7:  (1, 2),  # SUSPENSE   (tense/edge)
        9:  (1, 3),  # MYSTERY    (secret/shadow)
        2:  (2, 2),  # GRIEF      (wistful/elegy)
        10: (2, 0),  # SOLITUDE   (still/inward)
        4:  (2, 1),  # NOSTALGIA  (memory/autumn)
        3:  (2, 3),  # TENDERNESS (warm/intimate)
        14: (3, 0),  # REVERENCE  (sacred/solemn)
        12: (3, 1),  # REVERIE    (dream/weightless)
        8:  (3, 2),  # ROMANCE    (devotion/velvet)
        13: (3, 3),  # MIRTH      (play/spark)
    }
    assert len(set(cat_quad_map.values())) == 16

    # Locked showcase slots: (cat, s, t) -> (adj_idx, noun_idx)
    locks = [
        (0,  0,  0, ADJECTIVES.index("Amber"),  NOUNS.index("Aperture")),  # 0000
        (0, 10, 13, ADJECTIVES.index("Pearl"),  NOUNS.index("Tapestry")),  # 0173
        (2, 14,  5, ADJECTIVES.index("Winter"), NOUNS.index("Requiem")),   # 0741
        (11, 7,  9, ADJECTIVES.index("Broken"), NOUNS.index("Pulse")),     # 2937
    ]

    def assign_quads(words, feel_dict, axis_idx):
        # axis_idx=0 for qa (adj), 1 for qn (noun)
        q_cats = [[c for c, q in cat_quad_map.items() if q[axis_idx] == qi] for qi in range(4)]
        perm = [-1] * 64
        used = set()
        for cat, s, t, ai, ni in locks:
            qi = cat_quad_map[cat][axis_idx]
            r = (t + s) & 15 if axis_idx == 0 else (t + 2 * s) & 15
            w_idx = ai if axis_idx == 0 else ni
            slot = qi * 16 + r
            assert perm[slot] == -1 and w_idx not in used
            perm[slot] = w_idx
            used.add(w_idx)

        def score(qi, wi):
            af = feel_dict[words[wi]]
            sc = 0.0
            for c in q_cats[qi]:
                code = FEEL_CODES[c]
                if code in af:
                    sc += (len(af) - af.index(code)) / len(af)
                else:
                    sc -= 0.25
            return sc

        # Round-robin draft remaining words into the 4 quadrants by feel affinity
        buckets = [[] for _ in range(4)]
        for qi in range(4):
            buckets[qi] = [w for w in perm[qi*16:(qi+1)*16] if w != -1]
        rem = [wi for wi in range(64) if wi not in used]
        ranked = [sorted(rem, key=lambda wi, q=qi: score(q, wi), reverse=True) for qi in range(4)]
        rem_set = set(rem)
        for rnd in range(16):
            order = range(4) if rnd % 2 == 0 else range(3, -1, -1)
            for qi in order:
                if len(buckets[qi]) >= 16:
                    continue
                for wi in ranked[qi]:
                    if wi in rem_set:
                        rem_set.remove(wi)
                        buckets[qi].append(wi)
                        break
        # Fill free slots in each quadrant deterministically
        for qi in range(4):
            locked_in_q = {w for w in perm[qi*16:(qi+1)*16] if w != -1}
            extras = [w for w in buckets[qi] if w not in locked_in_q]
            extras.sort(key=lambda w: hash32(qi, w, axis_idx, 0x337711))
            ei = 0
            for r in range(16):
                if perm[qi*16 + r] == -1:
                    perm[qi*16 + r] = extras[ei]
                    ei += 1
        assert sorted(perm) == list(range(64))
        return perm

    adj_perm = assign_quads(ADJECTIVES, ADJ_FEELS, 0)
    noun_perm = assign_quads(NOUNS, NOUN_FEELS, 1)
    cat_quad = [(cat_quad_map[c][0] << 4) | cat_quad_map[c][1] for c in range(16)]
    return cat_quad, adj_perm, noun_perm

# ---------------------------------------------------------------------------
# 6. EMIT PROCEDURAL src/presets.s (Chunk 0: ~2.3 KB raw -> ~1.1 KB LZMA!)
# ---------------------------------------------------------------------------
PARAM_KEYS = [
    "detune", "mix", "sub", "noise", "cutoff", "reso", "drive",
    "attack", "decay", "sustain", "release", "lfo_rate", "lfo_depth", "glide",
    "reverb", "delay", "chorus", "shimmer", "fenv", "fenv_dec", "vel",
]
PARAM_PR_OFFS = [
    8, 9, 10, 11, 12, 13, 15,
    16, 17, 18, 19, 20, 21, 23,
    24, 25, 26, 27, 36, 37, 38,
]
MOD_ALIAS = {"fenv": "fenv_b", "fenv_dec": "fenvs_b", "vel": "vel_b"}
MACRO_MOD_KEYS = ["warmth_b", "air_b", "grit_b", "width_b", "motion_b", "tension_b", "space_b", "bloom_b"]

# Variety weights scaled by 100 (exact int8s!) for [bright, warm, motion, space, bite, weight]
VARIETY_W100 = {
    "detune":    (  0,   0,  30,  30,   0,   0),
    "mix":       ( 40,   0,   0,   0,  20, -20),
    "sub":       (-20,  15,   0,   0,   0,  55),
    "noise":     ( 30,   0,  20,   0,  40,   0),
    "cutoff":    ( 55, -35,   0,   0,   0,  15),
    "reso":      ( 20, -15,   0,   0,  60,   0),
    "drive":     (  0,  15,   0, -15,  60,   0),
    "attack":    (  0,  25,   0,  45, -30,   0),
    "decay":     (  0,  15,   0,  45,   0,  30),
    "sustain":   (  0,  15,   0,   0, -25,  55),
    "release":   (  0,  15,   0,  65,   0,   0),
    "lfo_rate":  ( 15,   0,  65,   0,   0,   0),
    "lfo_depth": (  0,   0,  70,  25,   0,   0),
    "glide":     (  0,  25,  45,   0,   0,   0),
    "reverb":    (  0,   0,   0,  70, -15,   0),
    "delay":     (  0,   0,  35,  60,   0,   0),
    "chorus":    ( 15,   0,  55,  35,   0,   0),
    "shimmer":   ( 55,   0,   0,  45,   0,   0),
    "fenv":      ( 60, -35,   0,   0,  20,   0),
    "fenv_dec":  (  0,   0,  30,  55,   0,   0),
    "vel":       ( 30,   0,   0,   0,  55,   0),
}

# 6 character dims x 3 harmonics: (harm, phase_rad, is_cos, amp_100)
CHAR_SPEC = [
    [(1, 0.00, False, 62), (2, 0.70, False, 30), (5, 1.30, False,  8)], # bright
    [(1, 0.35, True,  60), (2, 2.10, False, 32), (4, 0.20, False,  8)], # warm
    [(1, 1.90, False, 55), (2, 0.40, True,  35), (3, 2.60, False, 10)], # motion
    [(1, 1.15, True,  60), (2, 1.40, False, 30), (4, 1.90, False, 10)], # space
    [(2, 0.20, False, 50), (1, 2.40, True,  38), (3, 0.90, False, 12)], # bite
    [(2, 1.10, True,  58), (1, 0.80, False, 34), (3, 2.20, True,   8)], # weight
]

# 8 Timbre DNA macros: (center, gain_100, [(rec_off_or_inv, w_100), ... 5 terms])
# Bit 7 (0x80) on rec_off means (255 - rec[off & 0x7F]); 0xFF means unused (w=0).
MACRO_SPEC = [
    # 0 Warmth: 0.48*(255-cutoff) + 0.28*sub + 0.14*drive + 0.10*(255-noise)
    (108, 155, [(0x80|12, 48), (10, 28), (15, 14), (0x80|11, 10), (0xFF, 0)]),
    # 1 Air:    0.40*cutoff + 0.14*noise + 0.28*shimmer + 0.08*(255-reso) + 0.10*vel
    (130, 145, [(12, 40), (11, 14), (27, 28), (0x80|13, 8), (38, 10)]),
    # 2 Grit:   0.58*drive + 0.22*reso + 0.10*noise + 0.10*mix
    ( 80, 155, [(15, 58), (13, 22), (11, 10), (9, 10), (0xFF, 0)]),
    # 3 Width:  0.54*chorus + 0.28*detune + 0.18*shimmer
    ( 98, 148, [(26, 54), (8, 28), (27, 18), (0xFF, 0), (0xFF, 0)]),
    # 4 Motion: 0.42*lfo_depth + 0.26*lfo_rate + 0.18*delay + 0.14*chorus
    (100, 152, [(21, 42), (20, 26), (25, 18), (26, 14), (0xFF, 0)]),
    # 5 Tension:0.28*reso + 0.24*drive + 0.16*(255-sustain) + 0.16*(255-cutoff) + 0.16*fenv
    ( 98, 155, [(13, 28), (15, 24), (0x80|18, 16), (0x80|12, 16), (36, 16)]),
    # 6 Space:  0.54*reverb + 0.22*delay + 0.14*release + 0.10*shimmer
    (124, 145, [(24, 54), (25, 22), (19, 14), (27, 10), (0xFF, 0)]),
    # 7 Bloom:  0.32*attack + 0.24*release + 0.16*reverb + 0.12*sustain + 0.16*fenv_dec
    (114, 148, [(16, 32), (19, 24), (24, 16), (18, 12), (37, 16)]),
]

SAFEGUARDS = [
    # (tex_mask, pr_off, lo, hi)
    (1 << 0, 18, 0, 108), (1 << 0, 12, 0, 226), (1 << 0, 36, 68, 255), (1 << 0, 11, 0, 35),
    ((1 << 2) | (1 << 3), 16, 0, 20), ((1 << 2) | (1 << 3), 19, 110, 255),
    ((1 << 2) | (1 << 3), 18, 28, 92), ((1 << 2) | (1 << 3), 12, 180, 255), ((1 << 2) | (1 << 3), 11, 0, 40),
    (1 << 4, 10, 150, 255), (1 << 4, 12, 0, 168), (1 << 4, 11, 0, 40),
    (1 << 13, 10, 132, 255), (1 << 13, 12, 0, 198), (1 << 13, 11, 0, 35),
    (1 << 11, 11, 115, 255), (1 << 11, 13, 0, 125), (1 << 11, 12, 132, 212),
    (1 << 8, 13, 0, 112), (1 << 8, 11, 52, 130), (1 << 8, 20, 165, 206),
    ((1 << 1) | (1 << 5), 20, 155, 202),
    (1 << 12, 20, 120, 200), (1 << 12, 16, 0, 20),
    (0x9081, 16, 0, 32),
    (0x4442, 18, 178, 255), (0x4442, 19, 98, 255), (0x4442, 36, 0, 116),
    (1 << 15, 18, 0, 82), (1 << 15, 11, 0, 185),
    (1 << 9, 36, 0, 68),
]

# Compact 8 Timbre DNA macros: (primary_off|inv, secondary_off|inv) -> (3*a + b) >> 2 clamped [18..246]
MACRO_PAIR = [
    (0x80|12, 10),  # 0 Warmth:  75%*(255-cutoff) + 25%*sub
    (12,      27),  # 1 Air:     75%*cutoff       + 25%*shimmer
    (15,      13),  # 2 Grit:    75%*drive        + 25%*reso
    (26,       8),  # 3 Width:   75%*chorus       + 25%*detune
    (21,      20),  # 4 Motion:  75%*lfo_depth    + 25%*lfo_rate
    (13,      15),  # 5 Tension: 75%*reso         + 25%*drive
    (24,      25),  # 6 Space:   75%*reverb       + 25%*delay
    (16,      19),  # 7 Bloom:   75%*attack       + 25%*release
]

def emit_presets(cat_quad) -> str:
    o = []
    A = o.append
    A("/* CELLULOID 86 v3 - Ultra-Compact Pure-Integer 4,096-Preset Generator (Chunk 0). */")
    A(".intel_syntax noprefix")
    A('.include "celluloid.inc"')
    A("")
    A(".section .rodata")
    # 21 continuous params quantized to 6-bit (step 4) + penv + engine + 8 nibble-packed disc rows
    arch_rows = []
    for ti, a in enumerate(ARCH_BYTES):
        row = [min(63, (a[k] + 2) >> 2) for k in PARAM_KEYS] + [a["penv"], a["engine"]]
        ft = [1 if (ti == 11 and x == 2) else x for x in a["ftype"]]
        disc = a["wave1"] + a["wave2"] + ft + a["lfo_shape"]
        row += [(disc[i] | (disc[i + 1] << 4)) for i in range(0, 16, 2)]
        assert len(row) == 31
        arch_rows.append(row)
    A("pr_arch_tbl:")  # 31 cols x 16 archetypes
    for col in range(31):
        A("  .byte " + ", ".join(str(arch_rows[t][col]) for t in range(16)))

    # 21 cols x 16 feels packed as 4-bit nibbles (step 6, bias +8 -> [-48..+42]): 168 B!
    cat_nibs = []
    for m in CAT_MODS:
        row = [m.get(MOD_ALIAS.get(k, k), 0) for k in PARAM_KEYS]
        cat_nibs.append([max(0, min(15, round(b / 6.0) + 8)) for b in row])
    A("pr_cat_tbl:")  # 21 cols x 8 packed bytes (lo=2c, hi=2c+1)
    for col in range(21):
        packed = [cat_nibs[2 * c][col] | (cat_nibs[2 * c + 1][col] << 4) for c in range(8)]
        A("  .byte " + ", ".join(str(x) for x in packed))

    pm_rows = []
    for fi, k in enumerate(PARAM_KEYS):
        lo, hi = BOUNDS[k]
        pm_rows.append([min(63, (lo + 2) >> 2), min(63, (hi + 2) >> 2), PARAM_PR_OFFS[fi]])
    A("pr_param_meta:")  # 3 cols x 21 params (lo/4, hi/4, pr_off)
    for col in range(3):
        A("  .byte " + ", ".join(str(pm_rows[p][col]) for p in range(21)))

    A("pr_macro_pair:")  # 2 cols x 8 macros
    A("  .byte " + ", ".join(str(p[0]) for p in MACRO_PAIR))
    A("  .byte " + ", ".join(str(p[1]) for p in MACRO_PAIR))

    n_sf = len(SAFEGUARDS)
    sf_masks, sf_flds = [], []
    prev_m = None
    for m, fld, lo, hi in SAFEGUARDS:
        if m != prev_m:
            sf_masks.append(m)
            sf_flds.append(fld | 0x80)
            prev_m = m
        else:
            sf_flds.append(fld)
    A(f".equ N_SF, {n_sf}")
    A("pr_sf_fld:")
    A("  .byte " + ", ".join(str(x) for x in sf_flds))
    A("pr_sf_lo:")
    A("  .byte " + ", ".join(str(min(63, (s[2] + 2) >> 2)) for s in SAFEGUARDS))
    A("pr_sf_hi:")
    A("  .byte " + ", ".join(str(min(63, (s[3] + 2) >> 2)) for s in SAFEGUARDS))
    A("pr_cat_quad:")
    A("  .byte " + ", ".join(str(x) for x in cat_quad))
    A("pr_sf_mask:")
    A("  .word " + ", ".join(str(m) for m in sf_masks))
    A("")
    A(".section .bss")
    A(".balign 16")
    A("pr_cache:     .zero 4 * PRESET_SIZE")
    A("pr_cache_idx: .zero 4")
    A("")
    A(".section .text")
    A("")
    A(".weak loader_load_chunk")
    A("loader_load_chunk:")
    A("    ret")
    A("")
    A("/* .Lnib(rbp=pr_arch_tbl, r14d=arch, eax=nib_idx 0..15) -> al */")
    A(".Lnib:")
    A("    mov ecx, eax ; shr eax, 1 ; shl eax, 4 ; add eax, r14d")
    A("    movzx eax, BYTE PTR [rbp + 23*16 + rax]")
    A("    test cl, 1 ; jz .Lnib_lo ; shr eax, 4")
    A(".Lnib_lo: and eax, 15 ; ret")
    A("")
    A("/* .Lmac_rd(eax=off|inv_bit, rbx=preset) -> eax */")
    A(".Lmac_rd:")
    A("    mov edx, eax ; and edx, 0x7F ; movzx edx, BYTE PTR [rbx + rdx]")
    A("    test eax, 0x80 ; jz .Lmr_o ; neg edx ; add edx, 255")
    A(".Lmr_o: mov eax, edx ; ret")
    A("")
    A(".globl preset_get")
    A("preset_get:")
    A("    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15")
    A("    lea rbp, [rip + pr_arch_tbl]")
    A("    xor ecx, ecx ; mov edx, PRESET_COUNT - 1 ; mov eax, edi ; call io_clamp")
    A("    mov r12d, eax ; shr r12d, 8 ; mov r13d, eax ; shr r13d, 4 ; and r13d, 15 ; mov r14d, eax ; and r14d, 15")
    A("    mov r15d, eax ; imul r15d, r15d, 0x85EBCA6B ; xor r15d, 0x9E3779B9")
    A("    mov eax, [rip + pr_cache_idx] ; inc eax ; and eax, 3 ; mov [rip + pr_cache_idx], eax")
    A("    imul eax, eax, PRESET_SIZE ; lea rbx, [rip + pr_cache] ; add rbx, rax")
    A("    mov [rbx + PR_CAT], r12b ; mov [rbx + PR_SCENE], r13b ; mov [rbx + PR_TEXTURE], r14b")
    A("    movzx eax, BYTE PTR [rbp + (pr_cat_quad - pr_arch_tbl) + r12]")
    A("    mov ecx, eax ; and ecx, 0xF0 ; and eax, 15 ; shl eax, 4")
    A("    lea edx, [r14d + r13d] ; and edx, 15 ; or ecx, edx")
    A("    lea edx, [r14d + r13d*2] ; and edx, 15 ; or eax, edx")
    A("    shl eax, 6 ; or eax, ecx ; mov [rbx + PR_NAME_ID], ax")
    A("    lea rsi, [rbp + (pr_param_meta - pr_arch_tbl)] ; xor r9d, r9d")
    A(".Lpg_p:")
    A("    imul r15d, r15d, 1664525 ; add r15d, 1013904223")
    A("    mov eax, r15d ; sar eax, 24 ; imul eax, eax, 14 ; sar eax, 7")
    A("    mov ecx, r9d ; shl ecx, 4 ; add rcx, rbp")
    A("    movzx edx, BYTE PTR [rcx + r14] ; lea eax, [eax + edx*4]")
    A("    mov ecx, r12d ; shr ecx, 1 ; lea edx, [r9d*8 + ecx]")
    A("    movzx edx, BYTE PTR [rbp + (pr_cat_tbl - pr_arch_tbl) + rdx]")
    A("    test r12b, 1 ; jz .Lpg_cn ; shr edx, 4")
    A(".Lpg_cn: and edx, 15 ; sub edx, 8 ; imul edx, edx, 6 ; add eax, edx")
    A("    movzx ecx, BYTE PTR [rsi + r9] ; shl ecx, 2 ; movzx edx, BYTE PTR [rsi + r9 + 21] ; shl edx, 2 ; add edx, 3 ; call io_clamp")
    A("    movzx ecx, BYTE PTR [rsi + r9 + 42] ; mov [rbx + rcx], al")
    A("    inc r9d ; cmp r9d, 21 ; jb .Lpg_p")
    A("    mov al, [rbp + 21*16 + r14] ; mov [rbx + PR_PENV], al")
    A("    mov al, [rbp + 22*16 + r14] ; mov [rbx + PR_ENGINE], al")
    A("    mov r9d, r13d ; and r9d, 3")
    A("    mov eax, r9d ; call .Lnib ; mov [rbx + PR_WAVE1], al")
    A("    mov eax, 0x4210 ; bt eax, r13d ; setc al ; movzx eax, al")
    A("    add eax, r9d ; and eax, 3 ; add eax, 4 ; call .Lnib ; mov [rbx + PR_WAVE2], al")
    A("    mov r8d, r13d ; shr r8d, 2 ; add r8d, r9d ; and r8d, 3")
    A("    lea eax, [r8d + 8]  ; call .Lnib ; mov [rbx + PR_FTYPE], al")
    A("    lea eax, [r8d + 12] ; call .Lnib ; mov [rbx + PR_LFO_SHAPE], al")
    A("    mov r8d, 1 ; mov ecx, r14d ; shl r8d, cl ; xor r15d, r15d")
    A("    lea rsi, [rbp + (pr_sf_fld - pr_arch_tbl)] ; lea rdi, [rbp + (pr_sf_mask - pr_arch_tbl)]")
    A(".Lsf_lp:")
    A("    movzx r9d, BYTE PTR [rsi + r15] ; btr r9d, 7 ; jnc .Lsf_sm")
    A("    movzx r10d, WORD PTR [rdi] ; add rdi, 2")
    A(".Lsf_sm: test r10d, r8d ; jz .Lsf_nx")
    A("    movzx eax, BYTE PTR [rbx + r9] ; movzx ecx, BYTE PTR [rsi + r15 + N_SF] ; shl ecx, 2")
    A("    movzx edx, BYTE PTR [rsi + r15 + 2*N_SF] ; shl edx, 2 ; add edx, 3 ; call io_clamp ; mov [rbx + r9], al")
    A(".Lsf_nx: inc r15d ; cmp r15d, N_SF ; jb .Lsf_lp")
    A("    lea rsi, [rbp + (pr_macro_pair - pr_arch_tbl)] ; xor r9d, r9d")
    A(".Lpg_m:")
    A("    movzx eax, BYTE PTR [rsi + r9] ; call .Lmac_rd ; lea r10d, [eax + eax*2]")
    A("    movzx eax, BYTE PTR [rsi + r9 + 8] ; call .Lmac_rd ; add eax, r10d ; shr eax, 2")
    A("    mov ecx, 18 ; mov edx, 246 ; call io_clamp ; mov [rbx + PR_M_WARMTH + r9], al")
    A("    inc r9d ; cmp r9d, 8 ; jb .Lpg_m")
    A("    mov rax, rbx ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret")
    A("")
    A(".Lget_str:")
    A("    push rdi ; mov edi, 2 ; call loader_load_chunk ; pop rsi")
    A("    lea rdi, [rip + preset_text_base] ; jmp io_str_idx")
    A("")
    A(".Lcopy_idx:")
    A("    push rsi ; call .Lget_str ; pop rdi ; mov rsi, rax ; mov rdx, rdi ; cld")
    A(".Lcn_lp: lodsb ; stosb ; test al, al ; jnz .Lcn_lp ; lea rax, [rdi - 1] ; sub rax, rdx ; ret")
    A("")
    A(".globl preset_category_name")
    A("preset_category_name: and edi, 15 ; jmp .Lget_str")
    A(".globl preset_category_sub")
    A("preset_category_sub:  and edi, 15 ; add edi, 16 ; jmp .Lget_str")
    A(".globl preset_build_scene")
    A("preset_build_scene:")
    A("    movzx eax, BYTE PTR [rdi + PR_CAT] ; and eax, 15 ; shl eax, 4")
    A("    movzx ecx, BYTE PTR [rdi + PR_SCENE] ; and ecx, 15 ; lea edi, [eax + ecx + 160] ; jmp .Lcopy_idx")
    A(".globl preset_build_texture")
    A("preset_build_texture:")
    A("    movzx eax, BYTE PTR [rdi + PR_TEXTURE] ; and eax, 15 ; shl eax, 4")
    A("    movzx ecx, BYTE PTR [rdi + PR_CAT] ; and ecx, 15 ; lea edi, [eax + ecx + 416] ; jmp .Lcopy_idx")
    A(".globl preset_build_name")
    A("preset_build_name:")
    A("    push rbx ; push r12 ; push r13 ; mov rbx, rdi ; mov r12, rsi")
    A("    movzx edi, WORD PTR [rbx + PR_NAME_ID] ; and edi, 63 ; add edi, 32")
    A("    call .Lcopy_idx ; lea r13, [rax + 1] ; mov BYTE PTR [r12 + rax], ' '")
    A("    movzx edi, WORD PTR [rbx + PR_NAME_ID] ; shr edi, 6 ; and edi, 63 ; add edi, 96")
    A("    lea rsi, [r12 + r13] ; call .Lcopy_idx ; add rax, r13 ; pop r13 ; pop r12 ; pop rbx ; ret")
    A(".globl preset_build_desc")
    A("preset_build_desc:")
    A("    push rbx ; push r12 ; push r13 ; mov rbx, rdi ; mov r12, rsi")
    A("    call preset_build_scene ; mov r13, rax ; lea rdx, [r12 + r13]")
    A("    mov DWORD PTR [rdx], 0x9480E220 ; mov BYTE PTR [rdx + 4], 0x20 ; add r13, 5")
    A("    mov rdi, rbx ; lea rsi, [r12 + r13] ; call preset_build_texture ; add r13, rax")
    A("    mov WORD PTR [r12 + r13], 0x002E ; lea rax, [r13 + 1] ; pop r13 ; pop r12 ; pop rbx ; ret")
    A("")
    A('.section .note.GNU-stack,"",@progbits')
    A("")
    return "\n".join(o)

def asm_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

def emit_text(adj_perm, noun_perm) -> str:
    strings = []
    for f in FEELS: strings.append(f["name"])
    for f in FEELS: strings.append(f["sub"])
    for k in range(64): strings.append(ADJECTIVES[adj_perm[k]])
    for k in range(64): strings.append(NOUNS[noun_perm[k]])
    for f in FEELS:
        for s in f["scenes"]: strings.append(s)
    for t_idx in range(16):
        for f in FEELS: strings.append(f["textures"][t_idx])
    assert len(strings) == 672

    o = []
    A = o.append
    A("/* CELLULOID 86 v3 - Verbatim 4,096-Cue Text Corpus (Chunk 2, lazily unpacked). */")
    A("/* GENERATED by tools/gen_presets.py. 672 verbatim ASCII strings (26,366 B).    */")
    A(".intel_syntax noprefix")
    A("")
    A('.section .chunk2.rodata,"a",@progbits')
    A(".globl preset_text_base")
    A("preset_text_base:")
    for s in strings:
        A(f"  .asciz {asm_str(s)}")
    A("")
    A('.section .note.GNU-stack,"",@progbits')
    A("")
    return "\n".join(o)

def main() -> int:
    validate_content()
    cat_quad, adj_perm, noun_perm = build_quadrant_perms()

    names = set()
    for idx in range(4096):
        c, s, t = idx >> 8, (idx >> 4) & 15, idx & 15
        q = cat_quad[c]
        ai = adj_perm[(q & 0xF0) | ((t + s) & 15)]
        ni = noun_perm[((q & 15) << 4) | ((t + 2 * s) & 15)]
        names.add((ADJECTIVES[ai], NOUNS[ni]))
    assert len(names) == 4096, len(names)

    (ROOT / "src").mkdir(exist_ok=True)
    (ROOT / "src" / "presets.s").write_text(emit_presets(cat_quad), encoding="ascii")
    (ROOT / "src" / "preset_text.s").write_text(emit_text(adj_perm, noun_perm), encoding="ascii")

    print(f"presets: compact procedural Pure-ASM generator emitted (0 B perm tables, 155 B safeguards)")
    for idx in (0, 173, 741, 2937):
        c, s, t = idx >> 8, (idx >> 4) & 15, idx & 15
        q = cat_quad[c]
        ai = adj_perm[(q & 0xF0) | ((t + s) & 15)]
        ni = noun_perm[((q & 15) << 4) | ((t + 2 * s) & 15)]
        print(f"  [{idx:04d}] {ADJECTIVES[ai]} {NOUNS[ni]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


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
# Tuned for v4 hyperreal DSP (stiff-wire multi-string piano/harp, 4-mode strings,
# Fay-Poisson Cuivre brass, 5-formant SATB choir, 6-mode bells, 5-rank organ,
# 6-partial drone, wind/rain noise, Taiko+anvil hit, NL ZDF + ADAA1, zero-zipper)
# and 48 kHz FX (bass-safe chorus, multi-head tape echo, 48k velvet shimmer, 16-line FDN).
ARCHETYPES = [
    # 0 — Felt Piano (all 3 hammer felt tints 6/1/0, 4.6kHz warm base -> 20.5kHz bloom, vel=208)
    dict(engine=4, wave1=[6, 1, 0, 6], wave2=[1, 6, 0, 6], detune_c=4.7, mix=92/255, sub=30/255,
         noise=20/255, cutoff_hz=4600, q=0.76, ftype=[0, 1, 1, 0], drive=16/255, attack_s=.008,
         decay_s=4.80, sustain=94/255, release_s=2.16, lfo_hz=.55, lfo_depth=20/255,
         lfo_shape=[0, 1, 0, 1], glide=48/255, reverb=144/255, delay=52/255, chorus=72/255, shimmer=76/255,
         fenv_oct=2.07, fenv_s=1.23, vel_oct=208/255*1.8, penv_st=0, penv_ms=20),
    # 1 — String Ensemble (Chamber/Divisi 5-desk Helmholtz + 4-mode wooden body, bow bloom)
    dict(engine=1, wave1=[2, 5, 2, 5], wave2=[2, 0, 1, 2], detune_c=18.8, mix=68/255, sub=20/255,
         noise=18/255, cutoff_hz=4100, q=0.88, ftype=[0, 1, 0, 1], drive=16/255, attack_s=.51,
         decay_s=3.55, sustain=204/255, release_s=2.54, lfo_hz=4.05, lfo_depth=34/255,
         lfo_shape=[0, 1, 0, 1], glide=104/255, reverb=172/255, delay=56/255, chorus=172/255, shimmer=124/255,
         fenv_oct=1.22, fenv_s=2.01, vel_oct=160/255*1.8, penv_st=0, penv_ms=20),
    # 2 — Glass Bells (4 curated crystal profiles via w2&3 bijection {3,6,4,5}, 48k velvet shimmer)
    dict(engine=2, wave1=[0, 0, 0, 6], wave2=[3, 6, 4, 5], detune_c=5.9, mix=128/255, sub=26/255,
         noise=12/255, cutoff_hz=13800, q=0.71, ftype=[1, 0, 1, 0], drive=14/255, attack_s=.004,
         decay_s=5.50, sustain=78/255, release_s=4.56, lfo_hz=.74, lfo_depth=24/255,
         lfo_shape=[0, 1, 0, 1], glide=28/255, reverb=204/255, delay=112/255, chorus=132/255, shimmer=196/255,
         fenv_oct=.89, fenv_s=1.23, vel_oct=188/255*1.8, penv_st=0, penv_ms=20),
    # 3 — FM Bells (4 tubular/celesta/carillon/bronze profiles via w2&3 bijection {3,4,6,1})
    dict(engine=2, wave1=[0, 6, 0, 0], wave2=[3, 4, 6, 1], detune_c=9.4, mix=168/255, sub=30/255,
         noise=12/255, cutoff_hz=10700, q=0.79, ftype=[0, 1, 0, 1], drive=24/255, attack_s=.004,
         decay_s=5.15, sustain=72/255, release_s=3.85, lfo_hz=.94, lfo_depth=28/255,
         lfo_shape=[0, 1, 0, 1], glide=32/255, reverb=196/255, delay=128/255, chorus=128/255, shimmer=176/255,
         fenv_oct=1.08, fenv_s=1.34, vel_oct=196/255*1.8, penv_st=0, penv_ms=20),
    # 4 — Sub Pulse (deep mono-centered foundation, tight dry room, dynamic H2/H3 warmth)
    dict(engine=5, wave1=[1, 0, 3, 2], wave2=[0, 1, 0, 2], detune_c=2.0, mix=58/255, sub=176/255,
         noise=4/255, cutoff_hz=450, q=0.85, ftype=[0, 1, 0, 0], drive=36/255, attack_s=.026,
         decay_s=1.62, sustain=178/255, release_s=.69, lfo_hz=1.78, lfo_depth=28/255,
         lfo_shape=[0, 1, 0, 0], glide=24/255, reverb=40/255, delay=14/255, chorus=10/255, shimmer=4/255,
         fenv_oct=.75, fenv_s=.31, vel_oct=104/255*1.8, penv_st=0, penv_ms=20),
    # 5 — Brass Swell (Fay-Poisson Cuivre + wave2=7 muted dark horn on 0373/0741 + 3-stage bell)
    dict(engine=0, wave1=[2, 2, 2, 2], wave2=[2, 2, 2, 7], detune_c=9.0, mix=124/255, sub=38/255,
         noise=22/255, cutoff_hz=3600, q=1.09, ftype=[0, 1, 0, 1], drive=60/255, attack_s=.29,
         decay_s=2.61, sustain=214/255, release_s=1.62, lfo_hz=4.05, lfo_depth=26/255,
         lfo_shape=[0, 1, 0, 1], glide=88/255, reverb=168/255, delay=44/255, chorus=136/255, shimmer=92/255,
         fenv_oct=1.69, fenv_s=1.77, vel_oct=192/255*1.8, penv_st=0, penv_ms=20),
    # 6 — Choir Pad (dynamic-OQ LF-Rosenberg + 5-formant SATB vocal tract + Singer's Formant)
    dict(engine=3, wave1=[2, 2, 2, 2], wave2=[2, 1, 0, 2], detune_c=15.7, mix=92/255, sub=24/255,
         noise=52/255, cutoff_hz=7200, q=0.92, ftype=[1, 0, 1, 0], drive=10/255, attack_s=.68,
         decay_s=3.62, sustain=224/255, release_s=3.48, lfo_hz=.38, lfo_depth=76/255,
         lfo_shape=[0, 1, 0, 1], glide=108/255, reverb=208/255, delay=68/255, chorus=200/255, shimmer=164/255,
         fenv_oct=.75, fenv_s=2.15, vel_oct=136/255*1.8, penv_st=0, penv_ms=20),
    # 7 — Plucked Harp (all 3 pluck tints 6/1/0, comb notch + 3-mode soundbox, zero saw clash)
    dict(engine=4, wave1=[6, 6, 1, 0], wave2=[1, 6, 6, 0], detune_c=5.5, mix=108/255, sub=24/255,
         noise=16/255, cutoff_hz=6500, q=0.79, ftype=[1, 0, 1, 0], drive=16/255, attack_s=.004,
         decay_s=4.55, sustain=78/255, release_s=2.62, lfo_hz=.64, lfo_depth=20/255,
         lfo_shape=[0, 1, 0, 1], glide=40/255, reverb=184/255, delay=96/255, chorus=104/255, shimmer=152/255,
         fenv_oct=1.98, fenv_s=.90, vel_oct=200/255*1.8, penv_st=0, penv_ms=20),
    # 8 — Breathy Flute (Chebyshev jet bore + 50ms H2 chiff + 2-mode embouchure resonators)
    dict(engine=0, wave1=[6, 6, 0, 6], wave2=[1, 6, 0, 1], detune_c=3.1, mix=68/255, sub=14/255,
         noise=96/255, cutoff_hz=4900, q=1.00, ftype=[0, 0, 0, 0], drive=10/255, attack_s=.13,
         decay_s=2.14, sustain=216/255, release_s=1.44, lfo_hz=4.60, lfo_depth=46/255,
         lfo_shape=[0, 1, 0, 0], glide=96/255, reverb=174/255, delay=76/255, chorus=116/255, shimmer=120/255,
         fenv_oct=1.04, fenv_s=1.34, vel_oct=168/255*1.8, penv_st=0, penv_ms=20),
    # 9 — Cathedral Organ (5 independent pipe ranks + wave1=3 reed roar on 2937 FURY!)
    dict(engine=6, wave1=[6, 6, 6, 3], wave2=[3, 2, 6, 2], detune_c=4.7, mix=72/255, sub=18/255,
         noise=10/255, cutoff_hz=9700, q=0.76, ftype=[0, 1, 0, 0], drive=24/255, attack_s=.033,
         decay_s=1.71, sustain=212/255, release_s=1.88, lfo_hz=.68, lfo_depth=34/255,
         lfo_shape=[0, 1, 2, 0], glide=44/255, reverb=200/255, delay=40/255, chorus=172/255, shimmer=136/255,
         fenv_oct=.24, fenv_s=.40, vel_oct=48/255*1.8, penv_st=0, penv_ms=20),
    # 10 — Supersaw (wide JP-8000 7-strand drift stack + 145 Hz Side HPF + radiant bloom)
    dict(engine=1, wave1=[5, 5, 5, 2], wave2=[2, 1, 2, 2], detune_c=25.5, mix=52/255, sub=36/255,
         noise=14/255, cutoff_hz=4600, q=0.96, ftype=[0, 1, 0, 1], drive=26/255, attack_s=.22,
         decay_s=2.74, sustain=196/255, release_s=2.31, lfo_hz=.61, lfo_depth=48/255,
         lfo_shape=[0, 1, 0, 1], glide=88/255, reverb=164/255, delay=76/255, chorus=180/255, shimmer=168/255,
         fenv_oct=1.55, fenv_s=1.51, vel_oct=160/255*1.8, penv_st=0, penv_ms=20),
    # 11 — Noise Texture (dual sweeping stereo wind formants + 85Hz sub-thunder, BP/HP only)
    dict(engine=7, wave1=[5, 6, 2, 7], wave2=[2, 6, 0, 2], detune_c=15.7, mix=72/255, sub=28/255,
         noise=204/255, cutoff_hz=1800, q=1.09, ftype=[2, 2, 2, 3], drive=38/255, attack_s=.33,
         decay_s=2.87, sustain=172/255, release_s=2.54, lfo_hz=.34, lfo_depth=116/255,
         lfo_shape=[0, 1, 4, 2], glide=116/255, reverb=192/255, delay=96/255, chorus=152/255, shimmer=116/255,
         fenv_oct=.47, fenv_s=1.25, vel_oct=96/255*1.8, penv_st=0, penv_ms=20),
    # 12 — Arp Pulse (C1 smoothstep 8-step accent groove, punchy pulse/sq/saw+sq, zero dip)
    dict(engine=4, wave1=[4, 3, 4, 7], wave2=[3, 4, 3, 4], detune_c=7.5, mix=128/255, sub=48/255,
         noise=8/255, cutoff_hz=3900, q=1.53, ftype=[0, 1, 0, 1], drive=44/255, attack_s=.005,
         decay_s=1.47, sustain=156/255, release_s=.57, lfo_hz=3.55, lfo_depth=64/255,
         lfo_shape=[0, 1, 2, 3], glide=22/255, reverb=124/255, delay=152/255, chorus=92/255, shimmer=104/255,
         fenv_oct=1.88, fenv_s=.43, vel_oct=168/255*1.8, penv_st=0, penv_ms=20),
    # 13 — Warm Bass (mono-locked cabinet warmth + dynamic H2-H4 presence, tight room)
    dict(engine=5, wave1=[1, 2, 3, 2], wave2=[0, 1, 0, 2], detune_c=3.9, mix=72/255, sub=144/255,
         noise=4/255, cutoff_hz=1200, q=1.04, ftype=[0, 1, 0, 1], drive=46/255, attack_s=.033,
         decay_s=1.71, sustain=182/255, release_s=.73, lfo_hz=.55, lfo_depth=20/255,
         lfo_shape=[0, 1, 0, 1], glide=44/255, reverb=52/255, delay=18/255, chorus=28/255, shimmer=10/255,
         fenv_oct=1.13, fenv_s=.43, vel_oct=140/255*1.8, penv_st=0, penv_ms=20),
    # 14 — Drone (6-partial C-inf overtone choir + sweeping stereo formant, covers Notch ftype=4)
    dict(engine=6, wave1=[6, 5, 0, 5], wave2=[0, 2, 6, 6], detune_c=16.1, mix=88/255, sub=68/255,
         noise=36/255, cutoff_hz=4100, q=1.14, ftype=[0, 1, 0, 4], drive=22/255, attack_s=.71,
         decay_s=4.23, sustain=232/255, release_s=4.67, lfo_hz=.18, lfo_depth=96/255,
         lfo_shape=[0, 1, 4, 2], glide=136/255, reverb=216/255, delay=68/255, chorus=188/255, shimmer=164/255,
         fenv_oct=.66, fenv_s=2.15, vel_oct=88/255*1.8, penv_st=0, penv_ms=20),
    # 15 — Hybrid Hit (mono 140->42Hz Taiko slam + 5-mode stereo anvil + blooming dust tail)
    dict(engine=7, wave1=[2, 5, 7, 5], wave2=[3, 2, 7, 2], detune_c=13.7, mix=152/255, sub=112/255,
         noise=84/255, cutoff_hz=8000, q=1.24, ftype=[0, 1, 0, 1], drive=92/255, attack_s=.005,
         decay_s=3.13, sustain=56/255, release_s=2.54, lfo_hz=.85, lfo_depth=64/255,
         lfo_shape=[0, 1, 4, 2], glide=52/255, reverb=180/255, delay=84/255, chorus=120/255, shimmer=168/255,
         fenv_oct=2.31, fenv_s=.64, vel_oct=184/255*1.8, penv_st=6, penv_ms=40),
]

def archetype_bytes(a: dict) -> dict:
    return dict(
        engine=a["engine"],
        wave1=a["wave1"], wave2=a["wave2"], ftype=a["ftype"], lfo_shape=a["lfo_shape"],
        fenv=b_fenv(a["fenv_oct"]),
        fenv_dec=b_fenv_s(a["fenv_s"]),
        vel=b_vel(a["vel_oct"]),
        penv=b_penv(a["penv_st"], a["penv_ms"]) if a["penv_st"] > 0 else 0,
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
# Exact 21 continuous integer targets per archetype.
# Acoustic archetypes (0-3, 5-9, 15) behave like the instrument, not like a synth pad:
# struck/plucked bodies have sustain 0 (a held note dies away), players' vibrato is 5-6 Hz,
# dampers and bows stop the note in well under a second and leave the tail to the room, and
# chorus/echo/octave shimmer/pitch drift start near 0 so only the feel (CAT_MODS) adds them.
_EXACT_ARCH_BYTE_OVERRIDES = [
    # 0 Felt Piano — 4.6kHz warm felt base -> strike bloom, full string decay, felt-damper release
    dict(cutoff=196, reso=24, drive=16, attack=7,  release=56, reverb=144, delay=0,  shimmer=12,
         detune=14,  mix=92,  sub=30, noise=20, decay=244, sustain=0,  lfo_rate=102, lfo_depth=0,
         chorus=0,  fenv=176, fenv_dec=178, glide=0,  vel=208),
    # 1 String Ensemble — bowed section: ~0.3 s bow bloom, ~5.8 Hz vibrato, room carries the release
    dict(cutoff=192, reso=32, drive=16, attack=48, release=60, reverb=172, delay=0,  shimmer=20,
         detune=96,  mix=68,  sub=20, noise=18, decay=196, sustain=204, lfo_rate=204, lfo_depth=104,
         chorus=44, fenv=104, fenv_dec=228, glide=40, vel=160),
    # 2 Glass Bells — free ring to silence, light octave halo only
    dict(cutoff=232, reso=20, drive=14, attack=4,  release=172, reverb=204, delay=16, shimmer=64,
         detune=30,  mix=128, sub=26, noise=12, decay=250, sustain=0,  lfo_rate=114, lfo_depth=0,
         chorus=0, fenv=76,  fenv_dec=178, glide=0,  vel=188),
    # 3 FM Bells — bronze/celesta, free ring to silence
    dict(cutoff=226, reso=26, drive=24, attack=4,  release=158, reverb=196, delay=16, shimmer=44,
         detune=48,  mix=168, sub=30, noise=12, decay=250, sustain=0,  lfo_rate=124, lfo_depth=0,
         chorus=0, fenv=92,  fenv_dec=186, glide=0,  vel=196),
    # 4 Sub Pulse — deep mono-locked foundation (~900 Hz, so dark feels still vary above the guard floor), tight dry room
    dict(cutoff=134, reso=30, drive=36, attack=14, release=66,  reverb=40,  delay=14,  shimmer=4,
         detune=10,  mix=58,  sub=176, noise=4, decay=132, sustain=178, lfo_rate=152, lfo_depth=28,
         chorus=10,  fenv=64,  fenv_dec=88,  glide=24,  vel=104),
    # 5 Brass Swell — 3.6kHz warm horn -> Cuivre peak, tongue-stopped release
    dict(cutoff=188, reso=42, drive=60, attack=48, release=50, reverb=168, delay=0,  shimmer=12,
         detune=46,  mix=124, sub=38, noise=22, decay=168, sustain=214, lfo_rate=196, lfo_depth=48,
         chorus=24, fenv=144, fenv_dec=214, glide=32,  vel=192),
    # 6 Choir Pad — 5-formant singers, ~5.8 Hz vibrato, breath-stopped release
    dict(cutoff=212, reso=34, drive=10, attack=58, release=84, reverb=208, delay=0,  shimmer=40,
         detune=80,  mix=92,  sub=24, noise=52, decay=198, sustain=224, lfo_rate=203,  lfo_depth=100,
         chorus=48, fenv=64,  fenv_dec=236, glide=44, vel=136),
    # 7 Plucked Harp — golden pluck, undamped ring to silence
    dict(cutoff=208, reso=26, drive=16, attack=4,  release=130, reverb=184, delay=0,  shimmer=20,
         detune=28,  mix=108, sub=24, noise=16, decay=214, sustain=0,  lfo_rate=108, lfo_depth=0,
         chorus=0, fenv=168, fenv_dec=152, glide=0,  vel=200),
    # 8 Breathy Flute — solo player: 70 ms onset, ~5.4 Hz vibrato, no ensemble chorus
    dict(cutoff=198, reso=38, drive=10, attack=24, release=44,  reverb=174, delay=0,  shimmer=16,
         detune=16,  mix=68,  sub=14, noise=96, decay=152, sustain=216, lfo_rate=200, lfo_depth=96,
         chorus=0, fenv=88,  fenv_dec=186, glide=24,  vel=168),
    # 9 Cathedral Organ — steady pipes, fuller upperwork (mix), valve-fast release into stone hall
    dict(cutoff=220, reso=24, drive=24, attack=16, release=36, reverb=200, delay=0,  shimmer=16,
         detune=24,  mix=168,  sub=18, noise=10, decay=136, sustain=212, lfo_rate=110, lfo_depth=34,
         chorus=0, fenv=20,  fenv_dec=100, glide=0,  vel=48),
    # 10 Supersaw — 4.6kHz wide JP-8000 stack -> 18.5kHz bloom (fenv=132, vel=160, bass-safe chorus=180)
    dict(cutoff=196, reso=36, drive=26, attack=42, release=122, reverb=164, delay=76,  shimmer=168,
         detune=130, mix=52,  sub=36, noise=14, decay=172, sustain=196, lfo_rate=106, lfo_depth=48,
         chorus=180, fenv=132, fenv_dec=198, glide=88,  vel=160),
    # 11 Noise Texture — 1.8kHz sweeping cinema wind/foley (BP/HP only -> zero Notch blast or screech)
    dict(cutoff=158, reso=42, drive=38, attack=52, release=128, reverb=192, delay=96,  shimmer=116,
         detune=80,  mix=72,  sub=28, noise=204, decay=176, sustain=172, lfo_rate=82,  lfo_depth=116,
         chorus=152, fenv=40,  fenv_dec=180, glide=116, vel=96),
    # 12 Arp Pulse — 3.9kHz -> 20kHz snappy filter pluck, solid sustain=156 & sub=48 (fixes MIRTH hole)
    dict(cutoff=190, reso=58, drive=44, attack=5,  release=60,  reverb=124, delay=152, shimmer=104,
         detune=38,  mix=128, sub=48, noise=8,  decay=126, sustain=156, lfo_rate=180, lfo_depth=64,
         chorus=92,  fenv=160, fenv_dec=104, glide=22,  vel=168),
    # 13 Warm Bass — 1.2kHz cabinet warmth -> 3.4kHz pluck presence, mono-centered sub=144
    dict(cutoff=152, reso=40, drive=46, attack=16, release=68,  reverb=52,  delay=18,  shimmer=10,
         detune=20,  mix=72,  sub=144, noise=4, decay=136, sustain=182, lfo_rate=102, lfo_depth=20,
         chorus=28,  fenv=96,  fenv_dec=104, glide=44,  vel=140),
    # 14 Drone — 4.1kHz evolving cathedral monolith, slow breath & drift (glide=136, reverb=216)
    dict(cutoff=188, reso=44, drive=22, attack=76, release=174, reverb=216, delay=68,  shimmer=164,
         detune=82,  mix=88,  sub=68, noise=36, decay=214, sustain=232, lfo_rate=56,  lfo_depth=96,
         chorus=188, fenv=56,  fenv_dec=236, glide=136, vel=88),
    # 15 Hybrid Hit — one-shot impact (+6st/40ms slam) that rings out
    dict(cutoff=218, reso=48, drive=92, attack=5,  release=128, reverb=180, delay=16,  shimmer=72,
         detune=70,  mix=152, sub=112, noise=84, decay=184, sustain=0, lfo_rate=120, lfo_depth=64,
         chorus=40, fenv=196, fenv_dec=128, glide=52,  vel=184),
]
for _ab, _ov in zip(ARCH_BYTES, _EXACT_ARCH_BYTE_OVERRIDES):
    _ab.update(_ov)
ARCH_BYTES[15]["penv"] = 108  # +6 st / 40 ms cinematic sub slam (matches (6<<4)|12)

# Sharp, unmistakably contrasted 16-feel mood deltas across ALL 21 continuous params (step 8: [-64..+56]).
CAT_MODS = [
    # 0 AWE — vast, luminous, cathedral wonder
    dict(cutoff=+32, reso=+0,  drive=-16, attack=+16, release=+32, reverb=+40, delay=+8,  shimmer=+48,
         detune=+8,  mix=+8,  sub=+16, noise=+0,  decay=+24, sustain=+8,  lfo_rate=-8,  lfo_depth=+8,
         chorus=+24, fenv_b=+24, fenvs_b=+24, glide=+8,  vel_b=+16),
    # 1 DREAD — brooding dark shadow, sub pressure, zero sparkle
    dict(cutoff=-48, reso=+24, drive=+24, attack=+16, release=+8,  reverb=+16, delay=+16, shimmer=-56,
         detune=+32, mix=+16, sub=+16, noise=+16, decay=+16, sustain=-8,  lfo_rate=-16, lfo_depth=+24,
         chorus=-8,  fenv_b=+8,  fenvs_b=+24, glide=+40, vel_b=+8),
    # 2 GRIEF — mournful, veiled, fragile, long sighing decay
    dict(cutoff=-32, reso=-16, drive=-40, attack=+24, release=+40, reverb=+32, delay=+16, shimmer=-24,
         detune=+16, mix=-8,  sub=+8,  noise=+8,  decay=+24, sustain=-16, lfo_rate=-24, lfo_depth=+16,
         chorus=+16, fenv_b=-24, fenvs_b=+24, glide=+24, vel_b=-16),
    # 3 TENDERNESS — intimate, warm wooden chamber, close & quiet
    dict(cutoff=-16, reso=-24, drive=-40, attack=+8,  release=+8,  reverb=-32, delay=-24, shimmer=+8,
         detune=+0,  mix=-8,  sub=+8,  noise=-8,  decay=+0,  sustain=+8,  lfo_rate=-16, lfo_depth=-16,
         chorus=+16, fenv_b=-24, fenvs_b=-8,  glide=+8,  vel_b=-16),
    # 4 NOSTALGIA — Super-8 cassette wobble, warm tape HF rolloff, lush echo
    dict(cutoff=-32, reso=-8,  drive=+16, attack=+8,  release=+8,  reverb=+16, delay=+40, shimmer=+0,
         detune=+32, mix=+0,  sub=+8,  noise=+24, decay=+0,  sustain=+0,  lfo_rate=-16, lfo_depth=+16,
         chorus=+40, fenv_b=-16, fenvs_b=+8,  glide=+56, vel_b=-8),
    # 5 HOPE — clear first light, sparkling uplift, buoyant bloom
    dict(cutoff=+32, reso=-8,  drive=-24, attack=-8,  release=+16, reverb=+16, delay=+16, shimmer=+40,
         detune=+8,  mix=+8,  sub=+8,  noise=-8,  decay=+8,  sustain=+16, lfo_rate=+8,  lfo_depth=+0,
         chorus=+16, fenv_b=+24, fenvs_b=+8,  glide=+0,  vel_b=+24),
    # 6 HEROISM — bold Cuivre brass, muscular drive, balanced sub
    dict(cutoff=+32, reso=+8,  drive=+32, attack=+0,  release=+16, reverb=+16, delay=-8,  shimmer=+24,
         detune=+8,  mix=+16, sub=+16, noise=+0,  decay=+8,  sustain=+16, lfo_rate=+8,  lfo_depth=+8,
         chorus=+16, fenv_b=+32, fenvs_b=+0,  glide=+0,  vel_b=+24),
    # 7 SUSPENSE — claustrophobic, taut, dry, nervous pulsing resonance
    dict(cutoff=-16, reso=+32, drive=+24, attack=-16, release=-24, reverb=-32, delay=+24, shimmer=-32,
         detune=+8,  mix=+8,  sub=+8,  noise=+16, decay=-16, sustain=-8,  lfo_rate=+32, lfo_depth=+32,
         chorus=+0,  fenv_b=+24, fenvs_b=-24, glide=+8,  vel_b=+8),
    # 8 ROMANCE — candlelit silk, lush chorus, warm shimmering devotion
    dict(cutoff=+8,  reso=-16, drive=-32, attack=+16, release=+24, reverb=+24, delay=+24, shimmer=+32,
         detune=+16, mix=+0,  sub=+0,  noise=-8,  decay=+8,  sustain=+16, lfo_rate=+0,  lfo_depth=+8,
         chorus=+40, fenv_b=-8,  fenvs_b=+16, glide=+16, vel_b=-8),
    # 9 MYSTERY — shadowy noir, veiled filter, cryptic ping-pong echoes
    dict(cutoff=-40, reso=+16, drive=+8,  attack=+8,  release=+16, reverb=+16, delay=+48, shimmer=-32,
         detune=+16, mix=+0,  sub=+8,  noise=+16, decay=+8,  sustain=-8,  lfo_rate=-16, lfo_depth=+24,
         chorus=+16, fenv_b=+8,  fenvs_b=+16, glide=+24, vel_b=+0),
    # 10 SOLITUDE — isolated, still, cool-veiled bare tone in a vast empty hall
    dict(cutoff=-24, reso=-16, drive=-40, attack=+24, release=+32, reverb=+40, delay=+16, shimmer=+8,
         detune=-8,  mix=-8,  sub=+0,  noise=+16, decay=+16, sustain=-16, lfo_rate=-32, lfo_depth=-16,
         chorus=-24, fenv_b=-16, fenvs_b=+16, glide=+8,  vel_b=-16),
    # 11 FURY — explosive, dry, overdriven, razor-bright transient slam
    dict(cutoff=+40, reso=+24, drive=+56, attack=-24, release=-24, reverb=-40, delay=-32, shimmer=-48,
         detune=+24, mix=+16, sub=+16, noise=+24, decay=-16, sustain=+8,  lfo_rate=+24, lfo_depth=+24,
         chorus=-16, fenv_b=+40, fenvs_b=-24, glide=+8,  vel_b=+32),
    # 12 REVERIE — weightless dream, ultra-slow bloom, widest chorus & max velvet shimmer
    dict(cutoff=+16, reso=-8,  drive=-32, attack=+32, release=+40, reverb=+40, delay=+32, shimmer=+56,
         detune=+24, mix=+0,  sub=-16, noise=+8,  decay=+24, sustain=+8,  lfo_rate=-24, lfo_depth=+16,
         chorus=+48, fenv_b=-8,  fenvs_b=+24, glide=+32, vel_b=-8),
    # 13 MIRTH — sparkling, nimble, bright bounce (sustain/decay preserved -> zero RMS collapse)
    dict(cutoff=+40, reso=-8,  drive=-8,  attack=-16, release=-24, reverb=-32, delay=+24, shimmer=+32,
         detune=+16, mix=+8,  sub=-8,  noise=+0,  decay=-16, sustain=-8,  lfo_rate=+40, lfo_depth=+24,
         chorus=+24, fenv_b=+24, fenvs_b=-24, glide=+8,  vel_b=+24),
    # 14 REVERENCE — sacred stone cathedral, pure intonation, massive hall tail
    dict(cutoff=+8,  reso=-24, drive=-8,  attack=+24, release=+40, reverb=+56, delay=-24, shimmer=+40,
         detune=-8,  mix=+0,  sub=+16, noise=-8,  decay=+16, sustain=+16, lfo_rate=-24, lfo_depth=+8,
         chorus=+24, fenv_b=-8,  fenvs_b=+16, glide=-16, vel_b=-8),
    # 15 TRIUMPH — radiant victory, wide open harmonic brilliance & soaring halo
    dict(cutoff=+40, reso=+8,  drive=+24, attack=-8,  release=+24, reverb=+32, delay=+16, shimmer=+48,
         detune=+8,  mix=+8,  sub=+16, noise=-8,  decay=+8,  sustain=+16, lfo_rate=+16, lfo_depth=+8,
         chorus=+32, fenv_b=+32, fenvs_b=+8,  glide=-8,  vel_b=+24),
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
# 6. EMIT PROCEDURAL src/presets.s (v3.1, Chunk 0, 100% single-source parity)
# ---------------------------------------------------------------------------
PARAM_KEYS = [
    "cutoff", "reso", "drive", "attack", "release", "reverb", "delay", "shimmer",
    "detune", "mix", "sub", "noise", "decay", "sustain", "lfo_rate", "lfo_depth",
    "chorus", "fenv", "fenv_dec", "glide", "vel",
]
PARAM_PR_OFFS = [
    12, 13, 15, 16, 19, 24, 25, 27,
    8, 9, 10, 11, 17, 18, 20, 21,
    26, 36, 37, 23, 38,
]
MOD_ALIAS = {"fenv": "fenv_b", "fenv_dec": "fenvs_b", "vel": "vel_b"}

# Smooth coherent scene-character variation (16-step triangle ±9, pure integer)
TRI16 = [0, 3, 6, 8, 9, 8, 6, 3, 0, -3, -6, -8, -9, -8, -6, -3]
# Sub, harp and bass have few audible controls, so their scenes swing twice as far.
WIDE_SCENE_TEX = 1 << 4 | 1 << 7 | 1 << 13
SCN_AX = [0, 2, 2, 4, 4, 4, 4, 0, 9, 0, 12, 2, 4, 12, 9, 9, 9, 0, 4, 9, 2]
SCN_MULT = [14, 10, 12, 10, 14, 16, 14, 14, 8, 10, 10, 8, 12, 10, 12, 14, 14, 14, 14, 12, 10]

# Calibrated 3-term Timbre DNA display readouts (recentered for balanced [18..246] spread):
# raw = (2*v0 + v1 + v2) >> 2; out = clamp(128 + (((raw - ctr) * gain_q4) >> 4), 18, 246)
# Bit 7 (0x80) on off means (255 - rec[off & 0x7F]).
MACRO_CFG = [
    (0x80 | 12, 10, 15,  54, 28),  # 0 Warmth  (recentered for 182-220 acoustic cutoffs)
    (12,        27, 11, 136, 26),  # 1 Air     (recentered for 48k shimmer + calibrated cutoffs)
    (15,        13, 11,  36, 36),  # 2 Grit
    (26,         8, 27, 112, 22),  # 3 Width
    (21,        20, 25,  86, 30),  # 4 Motion
    (13,        15, 36,  52, 30),  # 5 Tension (recentered for stronger expressive fenv)
    (24,        25, 19, 140, 22),  # 6 Space
    (16,        19, 18,  90, 26),  # 7 Bloom
]

# Table-driven acoustic safety guards: (tex_mask, pr_off, lo, hi) — 110 entries (<=127 disp8/imm8!)
GUARDS = [
    (0xFFFF, 13,   0, 148),  # Global: musical resonance cap
    (0xFFFF, 16,   3, 240),  # Global: min 3.1ms RC attack (zero att==0 clicks)
    (0xFFFF, 24,   0, 238),  # Global: leave dry attack headroom vs reverb
    (0xFFFF, 25,   0, 192),  # Global: keep tape delay clear of wash
    (0xFFFF, 27,   0, 228),  # Global: shimmer ceiling
    # Acoustic instruments: a feel may tint them, never turn them into a chorused, echoing pad
    (0x03AF, 25,   0,  48),
    (0x03AF, 27,   0,  72),
    (0x038D, 26,   0,  40),
    (0x008D, 21,   0,   8),  # struck/plucked strings and bells have no vibrato
    # Tex 0 Felt Piano: expressive wool-felt attack, guaranteed low anchor, singing harmonics
    (1 << 0, 16,   5,  16),
    (1 << 0, 18,   0,   0),  # struck string: never holds
    (1 << 0, 12, 160, 236),  # hammer softness; only cues that say "muted" go below
    (1 << 0, 10,  18,  48),  # floor=18 fixes vanishing sub on ROMANCE 2192 & MIRTH 3328
    (1 << 0, 11,   0,  34),
    (1 << 0, 36,  80, 240),
    (1 << 0, 37, 128, 230),
    (1 << 0, 38, 140, 245),
    (1 << 0, 13,   0,  72),
    (1 << 0, 24,   0, 184),
    (1 << 0, 19,  40,  84),  # felt damper
    # Tex 2 & 3 Glass & FM Bells
    (0x000C, 16,   3,  10),
    (0x000C, 19, 120, 255),
    (0x000C, 18,   0,   0),  # struck metal/glass: never holds
    (0x000C, 12, 184, 255),
    (0x000C, 11,   0,  32),
    (0x000C, 13,   0,  72),
    (0x000C, 37, 128, 236),
    # Tex 4 Sub Pulse: mono-clean tight bass
    (1 << 4, 16,  10,  34),  # VCA opens in tens of ms, never a pad fade
    (1 << 4, 10, 156, 255),
    (1 << 4, 12, 116, 172),  # floor keeps high notes audible (C6 was near -45 dBFS)
    (1 << 4, 11,   0,  20),
    (1 << 4, 24,   0,  72),
    (1 << 4, 25,   0,  32),
    (1 << 4, 26,   0,  20),
    (1 << 4, 27,   0,  12),
    # Tex 13 Warm Bass
    (1 << 13, 16, 10,  30),  # analog bass speaks at once
    (1 << 13, 10, 132, 255),
    (1 << 13, 12, 112, 184),  # floor keeps high notes audible
    (1 << 13, 11,  0,  20),
    (1 << 13, 24,  0,  80),
    (1 << 13, 25,  0,  40),
    (1 << 13, 26,  0,  44),
    (1 << 13, 27,  0,  20),
    # Tex 1 Strings
    (1 << 1, 16,  32, 104),
    (1 << 1, 18, 180, 255),
    (1 << 1, 19,  44, 100),
    (1 << 1, 12, 165, 236),  # below this a violin section stops reading as strings
    (1 << 1, 26,   0,  88),
    (1 << 1, 20, 197, 209),  # 5.2-6.9 Hz
    (1 << 1, 36,   0, 136),
    (1 << 1, 37, 184, 250),
    # Tex 5 Brass Swell
    (1 << 5, 16,  28, 124),
    (1 << 5, 18, 232, 255),  # real players hold a note within 1 dB; only cues that say "clipped" let go
    (1 << 5, 19,  36,  84),
    (1 << 5, 12, 124, 232),
    (1 << 5, 20, 190, 202),  # 4.3-5.8 Hz
    (1 << 5, 13,   0,  96),
    (1 << 5, 26,   0,  64),
    (1 << 5, 36,  72, 224),
    (1 << 5, 37, 168, 248),
    (1 << 5, 38, 132, 245),
    # Tex 6 Choir Pad
    (1 << 6, 16,  44, 120),
    (1 << 6, 18, 196, 255),
    (1 << 6, 19,  64, 132),
    (1 << 6, 12, 156, 240),
    (1 << 6, 26,   0,  96),
    (1 << 6, 20, 196, 208),  # 5.0-6.6 Hz
    (1 << 6, 36,   0, 104),
    (1 << 6, 13,   0,  92),
    # Tex 7 Plucked Harp
    (1 << 7, 16,   3,  12),
    (1 << 7, 18,   0,   0),  # plucked string: never holds
    (1 << 7, 12, 100, 240),
    (1 << 7, 10,  14,  44),
    (1 << 7, 11,   0,  28),
    (1 << 7, 13,   0,  76),
    (1 << 7, 36,  88, 240),
    (1 << 7, 37, 112, 216),
    (1 << 7, 38, 140, 245),
    # Tex 8 Breathy Flute
    (1 << 8, 16,  18,  72),
    (1 << 8, 19,  28,  80),
    (1 << 8, 18, 240, 255),  # a breath holds its level
    (1 << 8, 12, 136, 152),  # a flute loses its upper partials above C5
    (1 << 8, 13,  40,  84),
    (1 << 8, 11,  60, 136),
    (1 << 8, 20, 194, 205),  # 4.8-6.2 Hz
    (1 << 8, 37, 136, 236),
    # Tex 9 Cathedral Organ (no attack click)
    (1 << 9, 16,  12,  40),
    (1 << 9, 18, 255, 255),  # wind pressure holds a pipe steady
    (1 << 9, 36,   0,  56),
    (1 << 9, 19,  28,  64),  # pipe stops, hall carries the tail
    # Tex 10 Supersaw
    (1 << 10, 16, 24, 140),
    (1 << 10, 18, 172, 255),
    (1 << 10, 19, 112, 255),
    (1 << 10, 12, 128, 240),
    (1 << 10, 26, 164, 255),
    (1 << 10,  8, 112, 255),
    (1 << 10, 36,  0, 168),
    # Tex 11 Noise Texture (zero screech or muffled box)
    (1 << 11, 16, 24, 160),
    (1 << 11, 11, 224, 255),  # even bed level across cues
    (1 << 11, 13,  0,  72),
    (1 << 11, 12, 128, 160),  # ~1.7 kHz; higher cues were thin and quiet
    # Tex 12 Arp Pulse (fixed sustain/sub floors -> no MIRTH RMS collapse!)
    (1 << 12, 16,  3,  10),
    (1 << 12, 18, 112, 210),
    (1 << 12, 10,  28,  88),
    (1 << 12, 19, 44,  96),
    (1 << 12, 20, 128, 196),
    (1 << 12, 12, 136, 236),
    # Tex 14 Drone
    (1 << 14, 16, 64, 180),
    (1 << 14, 18, 204, 255),
    (1 << 14, 19, 140, 255),
    (1 << 14, 26, 156, 255),
    (1 << 14, 36,  0,  96),
    (1 << 14, 13,  0,  96),
    # Tex 15 Hybrid Hit
    (1 << 15, 16,  3,  10),
    (1 << 15, 18,   0,   0),  # one-shot impact
    (1 << 15, 11,  0, 168),
    (1 << 15, 15,  0, 168),
    (1 << 15, 24,  0, 204),
    (1 << 15, 13,  0,  96),
]

# Per-phrase voicing: FEELS[cat]["textures"][tex] names a specific articulation, so the cue
# must play it. (cat, tex): {param: (lo, hi)} clamps applied after GUARDS; scenes still vary.
# Only parameters that audibly change that engine are listed (e.g. brass and harp ignore cutoff).
_HUM = dict(cutoff=(108, 122))
_SOLO = dict(detune=(0, 24), chorus=(0, 0))
_PLUCKED_BASS = dict(attack=(6, 12), decay=(110, 140), sustain=(0, 0))  # fingered string dies away
_TREMOLO = dict(lfo_shape=(3, 3), lfo_rate=(216, 233), lfo_depth=(80, 100))  # 8-12 Hz bow strokes
def _weather(ftype, cutoff, **kw):
    """Weather has no pitch: drop the second oscillator and sub, keep the noise bed full."""
    return {**dict(ftype=(ftype, ftype), cutoff=cutoff, mix=(0, 16), sub=(0, 0), noise=(225, 255)), **kw}
_GUSTS = dict(lfo_shape=(0, 0), lfo_rate=(36, 56), lfo_depth=(140, 158))  # 0.17-0.27 Hz swells
_STEADY = dict(lfo_depth=(0, 24))
_HARMONICS = dict(cutoff=(90, 104))  # touched at the node: nearly a pure tone
# Drive and detune fitted to recorded horns and trumpets; wider detune beats up to 10 dB deep
_HORN = dict(wave1=(2, 2), wave2=(2, 2), detune=(5, 5), drive=(100, 120))
# Trumpet fitted to recordings: a hold a little under full pressure; lower sustain turns the note into a stab
_TRUMPET = dict(wave1=(3, 3), wave2=(2, 2), detune=(2, 2), drive=(50, 65), cutoff=(136, 146), sustain=(218, 228))
_MUTED_TRUMPET = dict(wave1=(3, 3), wave2=(7, 7), detune=(2, 2), drive=(115, 130), attack=(40, 48))
_WIDE = dict(detune=(0, 255))  # a wide section keeps its spread
CUE_VOICES = {
    # Felt piano: hammer brightness (cutoff), string tuning (detune), damping (decay) and room set the feels
    # apart; below cutoff ~160 the hammer is duller than any recorded piano, so only damp and muted go there
    (0, 0): dict(cutoff=(220, 232), detune=(8, 20)),  # upper harmonics rise
    (1, 0): dict(cutoff=(150, 162), detune=(96, 124)),  # detuned, damp
    (2, 0): dict(cutoff=(160, 172), detune=(56, 76)),  # broken
    (3, 0): dict(cutoff=(168, 180), reverb=(20, 50), decay=(196, 214)),  # intimate wood
    (4, 0): dict(cutoff=(164, 176), detune=(80, 104)),  # tape wobble, dust
    (5, 0): dict(cutoff=(238, 248), detune=(0, 10)),  # open
    (6, 0): dict(cutoff=(230, 242), noise=(90, 120)),  # bold
    (7, 0): dict(cutoff=(170, 182), decay=(150, 168)),  # careful footsteps, soon damped
    (8, 0): dict(cutoff=(180, 192)),  # warm, candlelit
    (9, 0): dict(cutoff=(140, 150)),  # muted
    (10, 0): dict(cutoff=(206, 218), detune=(0, 6)),  # bare
    (11, 0): dict(cutoff=(250, 255), noise=(150, 190), reverb=(20, 70)),  # hammered
    (12, 0): dict(cutoff=(172, 184), detune=(44, 60), reverb=(210, 220)),  # out of focus; reverb 200 rings on middle C
    (13, 0): dict(cutoff=(242, 252), decay=(132, 152)),  # bouncy
    (14, 0): dict(cutoff=(196, 208), detune=(6, 16)),  # solemn
    (15, 0): dict(cutoff=(248, 255), detune=(12, 24)),  # bright
    # Strings (lfo_shape 3 = bow tremolo at the LFO rate)
    (1, 1): _TREMOLO, (7, 1): _TREMOLO,
    (0, 1): dict(attack=(84, 104)), (12, 1): dict(attack=(100, 124)),
    (2, 1): _SOLO, (10, 1): _SOLO,
    (4, 1): dict(cutoff=(165, 172)), (9, 1): dict(cutoff=(165, 176)),
    (13, 1): dict(attack=(3, 4), decay=(110, 126), mix=(220, 240), sustain=(0, 0), chorus=(0, 20)),  # pizzicato
    # Glass / FM bells
    (4, 2): dict(decay=(140, 176)),  # worn music box
    (3, 2): dict(decay=(176, 200), reverb=(100, 130)),  # tiny, in an afternoon room
    (13, 2): dict(decay=(128, 150), reverb=(70, 110)),  # giggles
    (1, 2): dict(cutoff=(118, 128)), (9, 2): dict(cutoff=(112, 122)),  # struck slowly; clues in the dark
    (8, 2): dict(chorus=(100, 140)), (12, 2): dict(chorus=(130, 170)),  # champagne; light through water
    (11, 2): dict(drive=(130, 170), decay=(110, 150), reverb=(190, 215)),
    (3, 3): dict(decay=(140, 176)),  # music box
    (4, 3): dict(cutoff=(186, 200)),  # car radio: the dullest bells, but still struck metal
    **{(c, 3): dict(cutoff=(208, 224)) for c in (1, 2, 10)},
    (7, 3): dict(decay=(64, 90), reverb=(16, 50)),
    (9, 3): dict(cutoff=(208, 224), delay=(100, 140)),
    (11, 3): dict(drive=(190, 230), mix=(235, 250)),
    # Sub pulse
    (6, 4): dict(wave1=(0, 0), noise=(75, 100), cutoff=(190, 210), decay=(84, 104), sustain=(0, 40)),  # war drum
    (0, 4): dict(attack=(80, 100)),  # breathing
    (1, 4): dict(wave1=(0, 0), wave2=(5, 5), mix=(110, 150)),  # just below hearing: an octave under
    (2, 4): dict(wave1=(0, 1), decay=(128, 164), sustain=(20, 50)),  # heartbeat
    (3, 4): dict(wave1=(1, 1), wave2=(4, 4), decay=(118, 134), sustain=(60, 90)),  # warm
    (4, 4): dict(wave1=(2, 2), wave2=(3, 3), noise=(70, 100), cutoff=(136, 150)),  # vinyl bassline
    (5, 4): dict(attack=(50, 66), wave2=(4, 4)),  # rising
    (7, 4): dict(wave1=(4, 4), decay=(70, 100), sustain=(0, 40)),  # quick, never resting
    (8, 4): dict(wave2=(4, 4), mix=(110, 150), detune=(110, 140)),  # two hearts, slightly apart
    (9, 4): dict(wave1=(7, 7), cutoff=(100, 124)),  # under floorboards
    (12, 4): dict(attack=(60, 80), wave2=(6, 6), mix=(120, 160)),  # rocking
    (13, 4): dict(wave1=(3, 4), cutoff=(182, 200)), (15, 4): dict(wave1=(3, 3), cutoff=(180, 196)),  # bopping; huge
    (10, 4): dict(wave1=(0, 0)),  # a settling room: bare sine
    (14, 4): dict(mix=(110, 140), attack=(100, 116)),  # the earth: fuller octave
    (11, 4): dict(wave1=(3, 4), cutoff=(236, 255), reso=(80, 110), decay=(100, 116), sustain=(50, 80)),  # fists on a door
    # Brass: wave1 picks the instrument (2 horn, 3 trumpet), wave2 7 = muted; only cues that say so are
    (0, 5): dict(_HORN, detune=(18, 26)),  # a wide section
    (3, 5): dict(_HORN, attack=(28, 38)), (5, 5): dict(_HORN, attack=(28, 38)),
    (8, 5): dict(_HORN, attack=(48, 64)), (10, 5): dict(_HORN, attack=(40, 54)),
    (1, 5): dict(_HORN, wave2=(7, 7), attack=(40, 54)), (2, 5): {**_HORN, **_WIDE, 'wave2': (7, 7), 'attack': (40, 54)},  # a stopped-horn sigh
    (12, 5): dict(_HORN, attack=(96, 120)),  # veiled
    (14, 5): dict(_HORN, reverb=(220, 240)),
    (6, 5): {**_TRUMPET, **_WIDE}, (13, 5): dict(_TRUMPET, drive=(60, 75), cutoff=(140, 152), attack=(46, 54)),
    (15, 5): dict(_TRUMPET, drive=(60, 75), cutoff=(140, 152), attack=(50, 60)),
    (4, 5): dict(_MUTED_TRUMPET, reverb=(205, 235)),  # marching, two streets away
    (9, 5): _MUTED_TRUMPET,  # sly, tongued
    (7, 5): dict(_TRUMPET, attack=(30, 34), decay=(76, 96), sustain=(140, 165)),  # clipped
    (11, 5): dict(_TRUMPET, attack=(38, 46), drive=(70, 84), cutoff=(152, 162)),
    # Choir
    (1, 6): dict(cutoff=(172, 186), mix=(20, 40), reso=(112, 136)), (4, 6): dict(cutoff=(124, 142)),
    (2, 6): {**_HUM, **_SOLO}, (10, 6): {**_HUM, **_SOLO},
    (3, 6): dict(_HUM, reverb=(40, 90)),
    (7, 6): dict(noise=(190, 220), reso=(112, 136)),  # whispering
    (11, 6): dict(drive=(180, 230)),
    (13, 6): dict(attack=(28, 38), decay=(76, 96), sustain=(140, 165)),
    (14, 6): dict(wave2=(2, 2)), (15, 6): dict(wave2=(2, 2)),  # sung 'ah'
    # Harp
    (11, 7): dict(decay=(100, 130), reverb=(30, 140)),
    (1, 7): _HARMONICS, (7, 7): dict(_HARMONICS, decay=(150, 172)), (9, 7): _HARMONICS,
    (3, 7): dict(cutoff=(112, 126), decay=(176, 196)),  # lullaby
    (10, 7): dict(cutoff=(108, 122)),  # snow
    (2, 7): dict(cutoff=(104, 126)),  # quiet tears
    (8, 7): dict(cutoff=(118, 136), detune=(70, 110)),  # silk
    (12, 7): dict(cutoff=(100, 126), attack=(16, 24)),  # feathers: soft finger pads
    (13, 7): dict(decay=(144, 168)),  # quick runs, damped
    # Flute
    # Flute: resonance and breath (noise) push it towards overblowing, a low cutoff makes it hollow
    (2, 8): dict(lfo_depth=(10, 40), cutoff=(118, 130), noise=(130, 150)), (14, 8): dict(lfo_depth=(10, 40), cutoff=(138, 152)),  # straight tone
    (11, 8): dict(drive=(120, 170), reso=(132, 148), noise=(160, 190)),  # overblown shriek
    (9, 8): dict(cutoff=(136, 150), noise=(150, 180)),  # smoky
    (0, 8): dict(noise=(108, 126)), (1, 8): dict(cutoff=(128, 142), noise=(150, 180)),  # breathy; into cold air
    (10, 8): dict(noise=(140, 170)), (4, 8): dict(noise=(140, 170)),
    (7, 8): dict(noise=(150, 180), reso=(90, 120), sub=(0, 0)),  # thin
    (3, 8): dict(cutoff=(146, 160)),  # airy, caring
    (13, 8): dict(reso=(80, 110)), (15, 8): dict(reso=(90, 120), noise=(130, 150)), (6, 8): dict(reso=(90, 120)),  # perky, soaring, bold
    # Organ (mix = upperwork, sub = 16' stop, lfo_shape 3 = tremulant): only large organs draw the 16'.
    # Small pipes speak at once (attack 12-18 = 20-42 ms); the organ that drifts (12) and those that bloom keep their swell.
    **{(c, 9): dict(sub=(28, 60)) for c in (0, 1, 5, 6, 7, 9)},
    (2, 9): dict(attack=(12, 18), sub=(0, 0), mix=(40, 80), reverb=(80, 130)), (10, 9): dict(attack=(12, 18), sub=(0, 0), mix=(40, 80), reverb=(80, 130)),
    (3, 9): dict(attack=(12, 18), sub=(0, 0), mix=(30, 70), reverb=(40, 90), lfo_shape=(3, 3), lfo_rate=(196, 204), lfo_depth=(50, 70)),
    (4, 9): dict(attack=(12, 18), sub=(0, 0), mix=(60, 100), reverb=(70, 120)), (8, 9): dict(attack=(12, 18), sub=(0, 0), mix=(60, 100)),
    (12, 9): dict(sub=(0, 0), mix=(50, 90)),
    (11, 9): dict(sub=(28, 60), wave1=(3, 3), mix=(220, 235)),  # every stop out
    (13, 9): dict(sub=(0, 0), reverb=(30, 80), lfo_shape=(3, 3), lfo_rate=(200, 208), lfo_depth=(105, 130)),  # calliope
    (14, 9): dict(sub=(28, 60), mix=(200, 230)), (15, 9): dict(sub=(28, 60), mix=(200, 230)),
    # Supersaw
    (2, 10): dict(cutoff=(120, 144)), (3, 10): dict(cutoff=(130, 150)),
    (7, 10): dict(cutoff=(112, 140)), (9, 10): dict(cutoff=(120, 144)),
    (1, 10): dict(cutoff=(110, 126)), (12, 10): dict(cutoff=(130, 150)),
    (10, 10): dict(mix=(0, 10), sub=(0, 0), cutoff=(186, 204)),  # thin shimmer
    (14, 10): dict(sub=(190, 220)),  # pedal weight
    (0, 10): dict(cutoff=(236, 248), sub=(16, 40)), (6, 10): dict(cutoff=(238, 250), reso=(56, 76)),
    (5, 10): dict(cutoff=(244, 255), reso=(56, 76), sub=(8, 32), attack=(72, 92)),  # wide-open filters, rising
    (0, 6): dict(attack=(112, 132)),  # rising through cathedral air
    (11, 10): dict(cutoff=(246, 255), reso=(100, 130), drive=(150, 200), noise=(70, 100)),  # wall of fire
    (15, 10): dict(cutoff=(246, 255), reso=(70, 92)),
    # Noise texture (ftype 0/1 low-pass, 2 band, 3 high-pass)
    (0, 11): _weather(1, (132, 146), **_GUSTS),  # wind and distant thunder
    (1, 11): _weather(2, (160, 176)),  # scraping
    (2, 11): _weather(3, (134, 146), **_STEADY), (8, 11): _weather(2, (162, 174), **_STEADY),  # rain
    (4, 11): _weather(3, (126, 138), **_STEADY),  # crackle and rain
    (3, 11): _weather(0, (116, 128), **_STEADY),  # blanket
    (5, 11): _weather(2, (150, 162), **_GUSTS), (15, 11): _weather(2, (168, 182), **_GUSTS),  # bright, open air
    (6, 11): _weather(1, (118, 130), **_GUSTS),  # smoke and thunder
    (7, 11): _weather(3, (142, 154)), (11, 11): _weather(3, (134, 146)), (13, 11): _weather(3, (142, 154)),
    (10, 11): _weather(2, (144, 154), reso=(60, 72), **_GUSTS),  # cold wind
    (14, 11): _weather(2, (138, 148), reso=(60, 72), **_GUSTS),  # wind through high windows
    (12, 11): _weather(1, (136, 148), **_GUSTS),  # surf
    # Arp pulse (lfo_rate = step tempo)
    (2, 12): dict(lfo_rate=(6, 20), cutoff=(134, 146)), (10, 12): dict(lfo_rate=(6, 20), wave1=(1, 1)),
    (9, 12): dict(lfo_rate=(40, 60), cutoff=(124, 136), reso=(80, 110)),  # prowling
    (1, 12): dict(cutoff=(120, 132)), (3, 12): dict(wave1=(6, 6), cutoff=(150, 166)), (8, 12): dict(wave1=(6, 6)),  # approaching; tender
    (4, 12): dict(wave1=(3, 3), cutoff=(144, 158), reso=(100, 130)),  # between two radio stations
    (15, 12): dict(reso=(100, 130)), (0, 12): dict(reso=(80, 104)),  # bright waves; rippling
    (14, 12): dict(lfo_rate=(60, 80)), (6, 12): dict(lfo_rate=(212, 228)),
    (7, 12): dict(lfo_rate=(232, 250)),
    (11, 12): dict(lfo_rate=(240, 255), wave1=(3, 4), reso=(124, 148), noise=(110, 150)),  # slamming
    # Warm bass: walking lines are fingered, not held
    (5, 13): _PLUCKED_BASS, (9, 13): _PLUCKED_BASS, (13, 13): dict(_PLUCKED_BASS, decay=(76, 140)),  # on tiptoe: some scenes damp the string sooner
    (7, 13): dict(decay=(88, 104), sustain=(0, 0)),  # ticking
    (11, 13): dict(drive=(170, 215)),
    # Drone: sine, triangle and hollow waves (0, 1, 6) are nearly pure tones; saw, square, pulse and the
    # stereo stack (2-5) carry overtones for the filter to shape.
    # Filter type 4 lets a metallic edge through, so the soft feels leave it out.
    (0, 14): dict(ftype=(0, 1), wave1=(5, 5), wave2=(0, 2), cutoff=(168, 184)),  # faint overtone choirs
    (1, 14): dict(wave1=(5, 5), wave2=(3, 4), cutoff=(140, 154)),  # slow metallic breathing
    (2, 14): dict(ftype=(0, 1), wave1=(1, 5), wave2=(1, 2), cutoff=(138, 154)),
    (3, 14): dict(wave1=(0, 1), wave2=(0, 2), cutoff=(134, 148)),  # night-light
    (4, 14): dict(ftype=(0, 1), wave1=(1, 2), wave2=(2, 3), cutoff=(144, 160)),
    (5, 14): dict(wave1=(5, 5), wave2=(2, 3), cutoff=(188, 206)),  # lifting
    (6, 14): dict(ftype=(0, 1), wave1=(2, 2), wave2=(2, 3), cutoff=(172, 188), sub=(200, 230)),  # deep heroic
    (7, 14): dict(wave1=(3, 5), wave2=(1, 3), cutoff=(166, 182)),  # nervous
    (8, 14): dict(ftype=(0, 1), wave1=(5, 5), wave2=(0, 2), cutoff=(162, 178)),  # soft upper fifths
    (9, 14): dict(wave1=(0, 3), wave2=(3, 4), cutoff=(148, 164)),  # cryptic, shifting
    (10, 14): dict(ftype=(0, 1), wave1=(1, 5), wave2=(0, 2), cutoff=(150, 166)),
    (11, 14): dict(wave1=(3, 4), wave2=(2, 4), cutoff=(226, 244), reso=(110, 140), drive=(130, 180)),  # howling, grinding
    (12, 14): dict(ftype=(0, 1), wave1=(5, 5), wave2=(0, 1), cutoff=(164, 180), sub=(0, 20)),  # weightless
    (13, 14): dict(wave1=(2, 2), wave2=(1, 3), cutoff=(180, 198), lfo_rate=(190, 204)),  # rubbery wobble
    (14, 14): dict(ftype=(0, 1), wave1=(5, 5), wave2=(0, 2), cutoff=(158, 174)),  # halo
    (15, 14): dict(wave1=(4, 5), wave2=(2, 4), cutoff=(200, 218)),  # glowing
    # Hybrid hit
    # mix here also evens the level between moods (0.2 s RMS within about 1 dB)
    (0, 15): dict(shimmer=(120, 150), decay=(210, 235)),  # shimmering dust
    (1, 15): dict(noise=(215, 240), wave2=(0, 1)),  # static
    (2, 15): dict(reverb=(215, 235), wave2=(0, 4), decay=(210, 245)),
    (3, 15): dict(cutoff=(140, 176), wave2=(0, 4), attack=(22, 34)),  # soft
    (4, 15): dict(noise=(200, 225), cutoff=(222, 240)),  # locker slam
    (5, 15): dict(mix=(60, 82), wave2=(4, 7), reso=(90, 120), decay=(210, 230)),  # bright ring
    (6, 15): dict(wave1=(3, 6), wave2=(5, 7), reso=(125, 145)),  # anvil
    (7, 15): dict(reverb=(0, 24), decay=(96, 156), release=(0, 16)),  # silenced room
    (8, 15): dict(shimmer=(80, 110), chorus=(120, 160), reverb=(215, 235)),  # haze
    (9, 15): dict(decay=(124, 190), delay=(110, 150)),  # the lock answers
    (10, 15): dict(mix=(70, 90), reverb=(210, 230), wave1=(2, 4), wave2=(0, 1), attack=(14, 22)),
    (11, 15): dict(drive=(180, 210)),  # into the red
    (12, 15): dict(mix=(225, 240), cutoff=(140, 160), attack=(44, 60), chorus=(110, 150)),  # slow halo
    (13, 15): dict(mix=(174, 190), decay=(100, 124), reso=(110, 140), delay=(90, 125)),  # woodblock
    (14, 15): dict(cutoff=(118, 138), sub=(200, 240)),  # great door
    (15, 15): dict(mix=(60, 82), wave1=(3, 7), wave2=(4, 7), decay=(204, 235)),  # brass and bells
}
CUE_OFFS = {**dict(zip(PARAM_KEYS, PARAM_PR_OFFS)), "wave1": 6, "wave2": 7, "ftype": 14, "lfo_shape": 22}
CUE_ROWS = [((c << 4) | t, CUE_OFFS[k], lo, hi)
            for (c, t), d in CUE_VOICES.items() for k, (lo, hi) in d.items()]

def _sar32(v: int, n: int) -> int:
    v &= 0xFFFFFFFF
    if v & 0x80000000:
        v -= 0x100000000
    return v >> n

def simulate_preset(idx: int, cat_quad: list[int]) -> list[int]:
    """Bit-exact Python mirror of runtime preset_get() in src/presets.s."""
    rec = [0] * 40
    idx = max(0, min(4095, idx))
    cat = idx >> 8
    scene = (idx >> 4) & 15
    tex = idx & 15
    r15 = (((idx * 0x85EBCA6B) & 0xFFFFFFFF) ^ 0x9E3779B9) & 0xFFFFFFFF
    rec[2], rec[3], rec[4] = cat, scene, tex
    q = cat_quad[cat]
    nid = ((q & 0xF0) | ((tex + scene) & 15)) | ((((q & 15) << 4) | ((tex + 2 * scene) & 15)) << 6)
    rec[0], rec[1] = nid & 0xFF, (nid >> 8) & 0xFF
    a = ARCH_BYTES[tex]
    ph = (cat * 5 + tex * 7) & 15
    for r9, k in enumerate(PARAM_KEYS):
        r15 = (r15 * 1664525 + 1013904223) & 0xFFFFFFFF
        jit = (_sar32(r15, 24) * 4) >> 7
        val = a[k] + jit
        c_delta = CAT_MODS[cat].get(MOD_ALIAS.get(k, k), 0)
        nib = max(0, min(15, round(c_delta / 8.0) + 8))
        val += (nib - 8) * 8
        tri = TRI16[(scene + ph + SCN_AX[r9]) & 15]
        val += ((tri * SCN_MULT[r9]) >> 3) << (WIDE_SCENE_TEX >> tex & 1)
        rec[PARAM_PR_OFFS[r9]] = max(0, min(255, val))
    rec[5] = a["engine"]
    rec[39] = a["penv"]
    v = scene & 3
    rec[6] = a["wave1"][v]
    rec[7] = a["wave2"][(v + ((0x4210 >> scene) & 1)) & 3]
    v2 = (v + (scene >> 2)) & 3
    rec[14] = a["ftype"][v2]
    rec[22] = a["lfo_shape"][v2]
    bit = 1 << tex
    for mask, off, lo, hi in GUARDS:
        if mask & bit:
            rec[off] = max(lo, min(hi, rec[off]))
    if (0x0606 >> cat) & 1:
        cap = 224 if ((0x000C >> tex) & 1) else 208
        if rec[12] > cap:
            rec[12] = cap
    for cue, off, lo, hi in CUE_ROWS:
        if cue == (cat << 4 | tex):
            rec[off] = max(lo, min(hi, rec[off]))
    for mi, (p0, p1, p2, ctr, gain) in enumerate(MACRO_CFG):
        def _rd(p: int) -> int:
            val = rec[p & 0x7F]
            return 255 - val if (p & 0x80) else val
        raw = (_rd(p0) * 2 + _rd(p1) + _rd(p2)) >> 2
        mv = 128 + (((raw - ctr) * gain) >> 4)
        rec[28 + mi] = max(18, min(246, mv))
    return rec

def validate_generated(cat_quad: list[int]) -> None:
    recs = [simulate_preset(i, cat_quad) for i in range(4096)]
    errs = []
    for name, off, expected in [
        ("engine", 5, set(range(8))),
        ("wave1", 6, set(range(8))),
        ("wave2", 7, set(range(8))),
        ("ftype", 14, set(range(5))),
        ("lfo_shape", 22, set(range(5))),
    ]:
        got = {r[off] for r in recs}
        if got != expected:
            errs.append(f"{name} coverage {sorted(got)} != {sorted(expected)}")
    if any(r[16] < 3 for r in recs):
        errs.append("attack < 3 found")
    if any(r[13] > 148 for r in recs):
        errs.append("reso > 148 found")
    if any(r[22] > 4 for r in recs):
        errs.append("invalid lfo_shape > 4 found")
    if any(r[4] == 11 and r[13] > 72 for r in recs):
        errs.append("noise reso > 72 found")
    if any(r[4] in (4, 13) and r[24] > 80 for r in recs):
        errs.append("sub/bass reverb > 80 found")
    if any(r[2] in (1, 2, 9, 10) and r[4] not in (2, 3) and r[12] > 208 for r in recs):
        errs.append("dark feel non-bell cutoff > 208 found")
    if any(r[4] in (10, 14) and r[26] < 144 for r in recs):
        errs.append("synth pad texture chorus < 144 found")
    if any(r[4] in (0, 2, 3, 7, 15) and r[18] != 0 for r in recs):
        errs.append("struck/plucked texture holds instead of decaying")
    if any(r[4] in (1, 5, 6, 8) and r[22] != 3 and not 190 <= r[20] <= 209 for r in recs):
        errs.append("bowed/blown/sung vibrato rate outside 4.3-6.9 Hz")
    if any(r[4] in (2, 3) and r[7] not in (1, 3, 4, 5, 6) for r in recs):
        errs.append("bell FM ratio missing inharmonic/fifth set")
    # Stricter v4 physical-model, loudness-parity, and packing invariants:
    if len(GUARDS) > 127:
        errs.append(f"len(GUARDS)={len(GUARDS)} exceeds 127 (disp8/imm8 limit)")
    for c, m in enumerate(CAT_MODS):
        for k in PARAM_KEYS:
            d = m.get(MOD_ALIAS.get(k, k), 0)
            if d < -64 or d > 56 or (d % 8) != 0:
                errs.append(f"CAT_MODS[{c}][{k}]={d} not lossless step-8 in [-64..+56]")
                break
    for t in (2, 3):
        if {r[7] & 3 for r in recs if r[4] == t} != {0, 1, 2, 3}:
            errs.append(f"bell tex {t} wave2&3 does not cover all 4 physical profiles")
    if recs[373][7] != 7 or recs[741][7] != 7:
        errs.append("dark brass cues 0373/0741 lost wave2==7 muted Fay-Poisson kernel")
    if recs[2937][6] != 3:
        errs.append("FURY organ cue 2937 lost wave1==3 reed roar stop")
    if any(r[4] != 15 and r[39] != 0 for r in recs) or any(r[4] == 15 and r[39] != 108 for r in recs):
        errs.append("PR_PENV contract violated (must be 0 on tex 0..14, 108 on tex 15)")
    if any(r[4] == 11 and (r[14] == 4 or r[12] > 186) for r in recs):
        errs.append("noise texture has Notch blast or cutoff > 186 screech")
    if any(r[4] == 0 and r[10] < 18 for r in recs):
        errs.append("felt piano sub < 18 found")
    if any(r[4] == 7 and r[10] < 14 for r in recs):
        errs.append("plucked harp sub < 14 found")
    if any(r[4] == 12 and (r[18] < 112 or r[10] < 28) for r in recs):
        errs.append("arp pulse sustain < 112 or sub < 28 found")
    if any(r[4] == 1 and r[37] < 184 for r in recs):
        errs.append("strings fenv_dec < 184 found")
    if any(r[4] == 5 and r[37] < 168 for r in recs):
        errs.append("brass fenv_dec < 168 found")
    if any(r[4] == 4 and (r[26] > 20 or r[27] > 12) for r in recs):
        errs.append("sub pulse chorus > 20 or shimmer > 12 found")
    if any(r[4] == 13 and (r[26] > 44 or r[27] > 20) for r in recs):
        errs.append("warm bass chorus > 44 or shimmer > 20 found")
    for r in recs:
        if any(not (0 <= b <= 255) for b in r):
            errs.append("record byte outside 0..255")
            break
    if errs:
        print("GENERATED PRESET VALIDATION FAILED:", file=sys.stderr)
        for e in errs:
            print("  -", e, file=sys.stderr)
        raise SystemExit(1)

def emit_presets(cat_quad) -> str:
    o = []
    A = o.append
    A("/* CELLULOID 86 v4.0 - Pure-Integer Procedural 4,096-Preset Generator (Chunk 0). */")
    A("/* GENERATED by tools/gen_presets.py -- do not hand-edit; verify with --check.  */")
    A(".intel_syntax noprefix")
    A('.include "celluloid.inc"')
    A("")
    A(".section .rodata")
    # Rows 0..20: exact 0..255 continuous params (21 cols x 16 archetypes)
    # Row 21: PR_ENGINE; Row 22: PR_PENV
    # Rows 23..24: PR_WAVE1, 25..26: PR_WAVE2, 27..28: PR_FTYPE, 29..30: PR_LFO_SHAPE (4x4b/arch)
    arch_rows = []
    for a in ARCH_BYTES:
        row = [a[k] for k in PARAM_KEYS] + [a["engine"], a["penv"]]
        for field in ("wave1", "wave2", "ftype", "lfo_shape"):
            vs = a[field]
            row += [vs[0] | (vs[1] << 4), vs[2] | (vs[3] << 4)]
        assert len(row) == 31
        arch_rows.append(row)
    A("pr_arch_tbl:")
    for col in range(31):
        A("  .byte " + ", ".join(str(arch_rows[t][col]) for t in range(16)))

    # 21 rows x 8 packed nibble bytes (lo=2c, hi=2c+1), step 8 biased +8 -> [-64..+56]
    cat_nibs = []
    for m in CAT_MODS:
        row = [m.get(MOD_ALIAS.get(k, k), 0) for k in PARAM_KEYS]
        cat_nibs.append([max(0, min(15, round(b / 8.0) + 8)) for b in row])
    A("pr_cat_tbl:")
    for col in range(21):
        packed = [cat_nibs[2 * c][col] | (cat_nibs[2 * c + 1][col] << 4) for c in range(8)]
        A("  .byte " + ", ".join(str(x) for x in packed))

    A("pr_param_off:")
    A("  .byte " + ", ".join(str(x) for x in PARAM_PR_OFFS))
    A("pr_tri16:")
    A("  .byte " + ", ".join(str(x & 0xFF) for x in TRI16))
    A("pr_scn_ax:")
    A("  .byte " + ", ".join(str(x) for x in SCN_AX))
    A("pr_scn_mult:")
    A("  .byte " + ", ".join(str(x) for x in SCN_MULT))
    A("pr_macro_cfg:")
    for ci in range(5):
        A("  .byte " + ", ".join(str(m[ci]) for m in MACRO_CFG))
    A("pr_cat_quad:")
    A("  .byte " + ", ".join(str(x) for x in cat_quad))
    A(f".equ N_GRD, {len(GUARDS)}")
    A("pr_guard_off:")
    A("  .byte " + ", ".join(str(g[1]) for g in GUARDS))
    A("pr_guard_lo:")
    A("  .byte " + ", ".join(str(g[2]) for g in GUARDS))
    A("pr_guard_hi:")
    A("  .byte " + ", ".join(str(g[3]) for g in GUARDS))
    A(".balign 2")
    A("pr_guard_mask:")
    A("  .word " + ", ".join(f"0x{g[0]:04X}" for g in GUARDS))
    A(f".equ N_CUE, {len(CUE_ROWS)}")
    A("pr_cue_tbl:  /* (feel<<4 | texture), record offset, lo, hi */")
    for r in CUE_ROWS:
        A("  .byte " + ", ".join(str(x) for x in r))
    A("")
    A(".section .bss")
    A(".balign 16")
    A("pr_cache:     .zero 4 * PRESET_SIZE")
    A("pr_cache_idx: .zero 4")
    A("pr_c2_ok:     .zero 1")
    A("")
    A(".section .text")
    A("")
    A(".weak loader_load_chunk")
    A("loader_load_chunk:")
    A("    ret")
    A("")
    A("/* .Lnib(rbp=pr_arch_tbl, r14d=arch, eax=base_row, edx=var 0..3) -> al */")
    A(".Lnib:")
    A("    mov ecx, edx ; shr ecx, 1 ; add eax, ecx ; shl eax, 4 ; add eax, r14d")
    A("    movzx eax, BYTE PTR [rbp + rax]")
    A("    test dl, 1 ; jz .Lnib_lo ; shr eax, 4")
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
    A("    lea edx, [r14 + r13] ; and edx, 15 ; or ecx, edx")
    A("    lea edx, [r14 + r13*2] ; and edx, 15 ; or eax, edx")
    A("    shl eax, 6 ; or eax, ecx ; mov [rbx + PR_NAME_ID], ax")
    A("    imul r8d, r12d, 5 ; imul ecx, r14d, 7 ; add r8d, ecx ; and r8d, 15")
    A("    lea rsi, [rbp + (pr_param_off - pr_arch_tbl)] ; xor r9d, r9d")
    A(".Lpg_p:")
    A("    imul r15d, r15d, 1664525 ; add r15d, 1013904223")
    A("    mov eax, r15d ; sar eax, 24 ; imul eax, eax, 4 ; sar eax, 7")
    A("    mov ecx, r9d ; shl ecx, 4 ; add rcx, rbp")
    A("    movzx edx, BYTE PTR [rcx + r14] ; add eax, edx")
    A("    mov ecx, r12d ; shr ecx, 1 ; lea rdx, [rcx + r9*8]")
    A("    movzx edx, BYTE PTR [rbp + (pr_cat_tbl - pr_arch_tbl) + rdx]")
    A("    test r12b, 1 ; jz .Lpg_cn ; shr edx, 4")
    A(".Lpg_cn: and edx, 15 ; sub edx, 8 ; shl edx, 3 ; add eax, edx")
    A("    movzx edx, BYTE PTR [rbp + (pr_scn_ax - pr_arch_tbl) + r9]")
    A("    add edx, r13d ; add edx, r8d ; and edx, 15")
    A("    movsx edx, BYTE PTR [rbp + (pr_tri16 - pr_arch_tbl) + rdx]")
    A("    movzx ecx, BYTE PTR [rbp + (pr_scn_mult - pr_arch_tbl) + r9]")
    A("    imul edx, ecx ; sar edx, 3")
    A(f"    mov ecx, {WIDE_SCENE_TEX:#x} ; bt ecx, r14d ; jnc .Lpg_sc ; add edx, edx")
    A(".Lpg_sc: add eax, edx")
    A("    xor ecx, ecx ; mov edx, 255 ; call io_clamp")
    A("    movzx ecx, BYTE PTR [rsi + r9] ; mov [rbx + rcx], al")
    A("    inc r9d ; cmp r9d, 21 ; jb .Lpg_p")
    A("    mov al, [rbp + 21*16 + r14] ; mov [rbx + PR_ENGINE], al")
    A("    mov al, [rbp + 22*16 + r14] ; mov [rbx + PR_PENV], al")
    A("    mov r9d, r13d ; and r9d, 3")
    A("    mov eax, 23 ; mov edx, r9d ; call .Lnib ; mov [rbx + PR_WAVE1], al")
    A("    mov eax, 0x4210 ; bt eax, r13d ; setc al ; movzx edx, al")
    A("    add edx, r9d ; and edx, 3 ; mov eax, 25 ; call .Lnib ; mov [rbx + PR_WAVE2], al")
    A("    mov r8d, r13d ; shr r8d, 2 ; add r8d, r9d ; and r8d, 3")
    A("    mov eax, 27 ; mov edx, r8d ; call .Lnib ; mov [rbx + PR_FTYPE], al")
    A("    mov eax, 29 ; mov edx, r8d ; call .Lnib ; mov [rbx + PR_LFO_SHAPE], al")
    A("    /* Table-driven acoustic guards + dark-feel cutoff ceiling */")
    A("    mov r8d, 1 ; mov ecx, r14d ; shl r8d, cl ; xor r9d, r9d")
    A("    lea rsi, [rbp + (pr_guard_off - pr_arch_tbl)]")
    A("    lea rdi, [rbp + (pr_guard_mask - pr_arch_tbl)]")
    A(".Lg_lp:")
    A("    movzx edx, WORD PTR [rdi + r9*2] ; test edx, r8d ; jz .Lg_nx")
    A("    movzx r10d, BYTE PTR [rsi + r9] ; movzx eax, BYTE PTR [rbx + r10]")
    A("    movzx ecx, BYTE PTR [rsi + r9 + N_GRD]")
    A("    movzx edx, BYTE PTR [rsi + r9 + 2*N_GRD]")
    A("    call io_clamp ; mov [rbx + r10], al")
    A(".Lg_nx: inc r9d ; cmp r9d, N_GRD ; jb .Lg_lp")
    A("    mov eax, 0x0606 ; bt eax, r12d ; jnc .Ldk_ok")
    A("    mov edx, 208 ; mov eax, 0x000C ; bt eax, r14d ; jnc .Ldk_c ; mov edx, 224")
    A(".Ldk_c: cmp BYTE PTR [rbx + PR_CUTOFF], dl ; jbe .Ldk_ok ; mov [rbx + PR_CUTOFF], dl")
    A(".Ldk_ok:")
    A("    /* Per-phrase voicing clamps */")
    A("    mov r8d, r12d ; shl r8d, 4 ; or r8d, r14d")
    A("    lea rsi, [rip + pr_cue_tbl] ; mov r9d, N_CUE")
    A(".Lcv_lp:")
    A("    cmp BYTE PTR [rsi], r8b ; jne .Lcv_nx")
    A("    movzx r10d, BYTE PTR [rsi + 1] ; movzx eax, BYTE PTR [rbx + r10]")
    A("    movzx ecx, BYTE PTR [rsi + 2] ; movzx edx, BYTE PTR [rsi + 3]")
    A("    call io_clamp ; mov [rbx + r10], al")
    A(".Lcv_nx: add rsi, 4 ; dec r9d ; jnz .Lcv_lp")
    A("    /* Calibrated 3-term Timbre DNA display readouts (18..246) */")
    A("    lea rsi, [rbp + (pr_macro_cfg - pr_arch_tbl)] ; xor r9d, r9d")
    A(".Lpg_m:")
    A("    movzx eax, BYTE PTR [rsi + r9]      ; call .Lmac_rd ; lea r10d, [rax + rax]")
    A("    movzx eax, BYTE PTR [rsi + r9 + 8]  ; call .Lmac_rd ; add r10d, eax")
    A("    movzx eax, BYTE PTR [rsi + r9 + 16] ; call .Lmac_rd ; add eax, r10d ; shr eax, 2")
    A("    movzx ecx, BYTE PTR [rsi + r9 + 24] ; sub eax, ecx")
    A("    movzx ecx, BYTE PTR [rsi + r9 + 32] ; imul eax, ecx ; sar eax, 4 ; add eax, 128")
    A("    mov ecx, 18 ; mov edx, 246 ; call io_clamp ; mov [rbx + PR_M_WARMTH + r9], al")
    A("    inc r9d ; cmp r9d, 8 ; jb .Lpg_m")
    A("    mov rax, rbx ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret")
    A("")
    A(".Lget_str:")
    A("    mov esi, edi")
    A("    cmp BYTE PTR [rip + pr_c2_ok], 0 ; jnz .Lgs_ok")
    A("    push rsi ; mov edi, 2 ; call loader_load_chunk ; mov BYTE PTR [rip + pr_c2_ok], 1 ; pop rsi")
    A(".Lgs_ok:")
    A("    lea rdi, [rip + preset_text_base] ; jmp io_str_idx")
    A("")
    A(".Lcopy_idx:")
    A("    push rsi ; call .Lget_str ; pop rdi ; mov rsi, rax ; mov rdx, rdi")
    A(".Lcn_lp: lodsb ; stosb ; test al, al ; jnz .Lcn_lp ; lea rax, [rdi - 1] ; sub rax, rdx ; ret")
    A("")
    A(".globl preset_category_name")
    A("preset_category_name: and edi, 15 ; jmp .Lget_str")
    A(".globl preset_category_sub")
    A("preset_category_sub:  and edi, 15 ; add edi, 16 ; jmp .Lget_str")
    A(".globl preset_build_scene")
    A("preset_build_scene:")
    A("    movzx eax, BYTE PTR [rdi + PR_CAT] ; and eax, 15 ; shl eax, 4")
    A("    movzx ecx, BYTE PTR [rdi + PR_SCENE] ; and ecx, 15 ; lea edi, [rax + rcx + 160] ; jmp .Lcopy_idx")
    A(".globl preset_build_texture")
    A("preset_build_texture:")
    A("    movzx eax, BYTE PTR [rdi + PR_TEXTURE] ; and eax, 15 ; shl eax, 4")
    A("    movzx ecx, BYTE PTR [rdi + PR_CAT] ; and ecx, 15 ; lea edi, [rax + rcx + 416] ; jmp .Lcopy_idx")
    A(".globl preset_build_name")
    A("preset_build_name:")
    A("    push rbx ; push r12 ; push r13 ; movzx ebx, WORD PTR [rdi + PR_NAME_ID] ; mov r12, rsi")
    A("    mov edi, ebx ; and edi, 63 ; add edi, 32")
    A("    call .Lcopy_idx ; lea r13, [rax + 1] ; mov BYTE PTR [r12 + rax], ' '")
    A("    mov edi, ebx ; shr edi, 6 ; and edi, 63 ; add edi, 96")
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

def main(argv=None) -> int:
    args = sys.argv[1:] if argv is None else list(argv)
    check_only = "--check" in args
    emit_text_flag = "--emit-text" in args
    unknown = [a for a in args if a not in ("--check", "--emit-text")]
    if unknown:
        print(f"usage: {sys.argv[0]} [--check] [--emit-text]", file=sys.stderr)
        return 2

    validate_content()
    cat_quad, adj_perm, noun_perm = build_quadrant_perms()
    validate_generated(cat_quad)

    names = set()
    for idx in range(4096):
        c, s, t = idx >> 8, (idx >> 4) & 15, idx & 15
        q = cat_quad[c]
        ai = adj_perm[(q & 0xF0) | ((t + s) & 15)]
        ni = noun_perm[((q & 15) << 4) | ((t + 2 * s) & 15)]
        names.add((ADJECTIVES[ai], NOUNS[ni]))
    assert len(names) == 4096, len(names)
    for idx, want in ((0, "Amber Aperture"), (173, "Pearl Tapestry"),
                      (741, "Winter Requiem"), (2937, "Broken Pulse")):
        c, s, t = idx >> 8, (idx >> 4) & 15, idx & 15
        q = cat_quad[c]
        got = f"{ADJECTIVES[adj_perm[(q & 0xF0) | ((t + s) & 15)]]} {NOUNS[noun_perm[((q & 15) << 4) | ((t + 2 * s) & 15)]]}"
        assert got == want, f"locked showcase {idx:04d} got {got!r} != {want!r}"

    presets_asm = emit_presets(cat_quad)
    text_asm = emit_text(adj_perm, noun_perm)
    presets_path = ROOT / "src" / "presets.s"
    text_path = ROOT / "src" / "preset_text.s"

    if check_only:
        ok = True
        if not presets_path.is_file() or presets_path.read_text(encoding="ascii") != presets_asm:
            print("FAIL  src/presets.s out of sync with tools/gen_presets.py", file=sys.stderr)
            ok = False
        if not text_path.is_file() or text_path.read_text(encoding="ascii") != text_asm:
            print("FAIL  src/preset_text.s out of sync with tools/gen_presets.py", file=sys.stderr)
            ok = False
        if not ok:
            return 1
        print(f"PASS  gen_presets --check: 4,096 cues validated, src/presets.s & src/preset_text.s in exact parity ({len(GUARDS)} guards)")
        return 0

    (ROOT / "src").mkdir(exist_ok=True)
    presets_path.write_text(presets_asm, encoding="ascii")
    wrote_text = False
    if emit_text_flag or not text_path.is_file():
        text_path.write_text(text_asm, encoding="ascii")
        wrote_text = True

    print(f"presets: v4.0 procedural Pure-ASM generator emitted (src/presets.s={len(presets_asm)} B, guards={len(GUARDS)}, preset_text={'written' if wrote_text else 'unchanged'})")
    for idx in (0, 173, 741, 2937, 4095):
        c, s, t = idx >> 8, (idx >> 4) & 15, idx & 15
        q = cat_quad[c]
        ai = adj_perm[(q & 0xF0) | ((t + s) & 15)]
        ni = noun_perm[((q & 15) << 4) | ((t + 2 * s) & 15)]
        print(f"  [{idx:04d}] {ADJECTIVES[ai]} {NOUNS[ni]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())



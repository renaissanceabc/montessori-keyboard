/** The keyboard as the site draws it: the same rows, colors and words as the app. */

export type Order = "qwerty" | "abc";
export type Letters = "print" | "cursive";

const VOWELS = new Set(["a", "e", "i", "o", "u"]);

/** Vowels are blue and consonants red, as in a moveable alphabet. y counts as a consonant there. */
export const isVowel = (letter: string) => VOWELS.has(letter);

/** The letter rows, top to bottom, in each order. */
export const ROWS: Record<Order, string[][]> = {
  qwerty: [[..."qwertyuiop"], [..."asdfghjkl"], [..."zxcvbnm"]],
  abc: [[..."abcdefghij"], [..."klmnopqrs"], [..."tuvwxyz"]],
};

/** The letter teams a long press offers, by the tile that holds them (Phonograms.swift). */
export const PHONOGRAMS: Record<string, string[]> = {
  a: ["ai", "ay", "ar", "au", "aw"],
  c: ["ch", "ck"],
  d: ["dge"],
  e: ["ee", "ea", "er", "ew", "ey"],
  g: ["gh"],
  i: ["igh", "ir", "ie"],
  k: ["kn"],
  n: ["ng", "nk"],
  o: ["oa", "oo", "or", "ou", "ow", "oi", "oy"],
  p: ["ph"],
  q: ["qu"],
  s: ["sh"],
  t: ["th", "tch"],
  u: ["ur", "ue"],
  w: ["wh", "wr"],
};

/** Word families whose ending always says the same sound (WordFamilies.swift's `families`). */
export const FAMILIES: Record<string, string[]> = {
  ab: ["cab", "crab", "lab", "grab", "tab", "dab", "jab"],
  ad: ["bad", "dad", "had", "mad", "pad", "sad"],
  ag: ["bag", "rag", "tag", "wag"],
  am: ["ham", "jam", "yam", "clam", "ram", "swam"],
  an: ["can", "fan", "man", "pan", "ran", "van"],
  ap: ["cap", "lap", "map", "nap", "tap"],
  at: ["bat", "cat", "hat", "mat", "rat", "sat"],
  aw: ["saw", "paw", "draw", "straw", "claw", "jaw"],
  ax: ["wax", "ax", "tax"],
  ay: ["day", "play", "say", "way", "hay", "may", "pay", "stay", "gray"],
  ea: ["sea", "tea", "pea", "flea"],
  ed: ["bed", "red", "fed", "sled", "led", "wed"],
  ee: ["bee", "see", "tree", "three", "knee", "glee"],
  eg: ["leg", "peg", "beg"],
  em: ["them", "stem", "gem", "hem"],
  en: ["hen", "men", "pen", "ten"],
  et: ["jet", "net", "pet", "vet", "wet"],
  ew: ["new", "few", "grew", "blew", "chew", "drew"],
  ib: ["bib", "crib", "rib", "fib"],
  id: ["bid", "did", "hid", "kid", "lid"],
  ie: ["pie", "tie", "lie"],
  ig: ["big", "dig", "fig", "pig", "wig"],
  im: ["him", "swim", "trim", "rim"],
  in: ["bin", "fin", "pin", "tin", "win"],
  ip: ["dip", "hip", "lip", "rip", "sip", "tip", "zip"],
  it: ["bit", "fit", "hit", "kit", "pit", "sit"],
  ix: ["six", "mix", "fix"],
  ob: ["job", "cob", "sob", "rob", "mob"],
  og: ["dog", "fog", "hog", "jog", "log"],
  oo: ["zoo", "moo", "boo", "too"],
  op: ["hop", "mop", "pop", "top"],
  ot: ["cot", "dot", "got", "hot", "lot", "pot"],
  ox: ["box", "fox", "ox"],
  oy: ["boy", "toy", "joy", "soy"],
  ub: ["tub", "cub", "rub", "scrub", "club"],
  ud: ["mud", "bud", "thud"],
  ue: ["blue", "true", "glue", "clue"],
  ug: ["bug", "dug", "hug", "jug", "mug", "rug"],
  um: ["drum", "gum", "hum", "yum", "plum"],
  un: ["bun", "fun", "run", "sun"],
  up: ["up", "cup", "pup"],
  us: ["us", "bus", "plus"],
  ut: ["cut", "nut", "hut", "shut", "rut"],
  ace: ["face", "race", "place", "space", "lace", "trace"],
  ack: ["back", "pack", "sack", "snack", "black", "track", "stack"],
  ade: ["made", "shade", "grade", "wade", "blade", "trade"],
  age: ["page", "cage", "stage", "age"],
  aid: ["paid", "maid", "braid"],
  ail: ["mail", "nail", "pail", "sail", "tail", "snail", "trail"],
  ain: ["rain", "pain", "main", "train", "brain", "chain", "drain"],
  air: ["hair", "chair", "pair", "fair", "air", "stair"],
  ake: ["cake", "bake", "lake", "make", "take", "snake", "shake"],
  ale: ["whale", "tale", "pale", "scale", "sale"],
  alk: ["walk", "talk", "chalk", "stalk"],
  all: ["ball", "call", "fall", "hall", "tall", "wall", "small"],
  ame: ["game", "came", "name", "same", "tame", "flame", "frame"],
  amp: ["lamp", "camp", "stamp", "damp", "ramp"],
  ance: ["dance", "chance", "glance", "prance"],
  and: ["hand", "sand", "land", "band", "stand", "and"],
  ane: ["plane", "crane", "cane", "lane", "mane"],
  ang: ["sang", "rang", "bang", "hang"],
  ank: ["bank", "tank", "thank", "blank", "plank", "drank"],
  ant: ["ant", "plant", "chant", "grant"],
  ape: ["tape", "grape", "cape", "shape", "ape"],
  ard: ["card", "hard", "yard"],
  are: ["care", "share", "square", "scare", "hare"],
  ark: ["park", "bark", "dark", "mark", "shark", "spark"],
  arm: ["arm", "farm", "charm", "harm"],
  art: ["art", "cart", "part", "start", "smart", "chart"],
  ase: ["case", "chase", "base", "vase"],
  ask: ["ask", "mask", "task"],
  ass: ["grass", "glass", "class", "pass", "brass"],
  ast: ["fast", "last", "past", "blast", "cast"],
  atch: ["catch", "match", "patch", "hatch", "scratch"],
  ate: ["gate", "late", "date", "plate", "skate", "crate"],
  ath: ["bath", "math", "path"],
  awn: ["lawn", "yawn", "dawn", "fawn"],
  each: ["beach", "peach", "reach", "teach", "each"],
  eak: ["beak", "squeak", "speak", "leak", "peak"],
  eal: ["meal", "seal", "real", "deal", "heal"],
  eam: ["team", "dream", "cream", "steam", "stream"],
  ean: ["bean", "mean", "clean", "lean"],
  east: ["east", "beast", "feast", "least"],
  eck: ["neck", "check", "peck", "deck"],
  edge: ["edge", "hedge", "ledge", "wedge"],
  eed: ["seed", "need", "feed", "speed", "weed"],
  eek: ["week", "peek", "seek", "creek", "cheek"],
  eel: ["feel", "wheel", "heel", "peel", "steel"],
  een: ["green", "queen", "seen", "teen"],
  eep: ["sleep", "sheep", "keep", "deep", "jeep"],
  eer: ["deer", "cheer", "steer", "peer"],
  eet: ["feet", "sweet", "meet", "street"],
  eeze: ["sneeze", "squeeze", "breeze", "freeze"],
  elf: ["elf", "shelf", "self"],
  ell: ["bell", "fell", "sell", "tell", "well", "yell", "shell", "smell", "spell"],
  elt: ["belt", "felt", "melt"],
  end: ["end", "bend", "send", "lend", "mend", "spend"],
  ent: ["went", "tent", "sent", "bent", "spent"],
  ess: ["dress", "less", "mess", "press"],
  est: ["best", "nest", "rest", "test", "vest", "west", "chest"],
  ice: ["ice", "mice", "nice", "rice", "dice", "slice", "twice"],
  ick: ["kick", "lick", "pick", "sick", "chick", "stick", "brick", "trick"],
  ide: ["hide", "ride", "side", "wide", "tide", "slide"],
  ife: ["life", "wife", "knife"],
  iff: ["cliff", "sniff", "stiff"],
  ift: ["gift", "lift", "swift", "shift"],
  ight: ["light", "night", "right", "sight", "tight", "bright", "fight"],
  ike: ["bike", "like", "hike", "spike"],
  ile: ["smile", "while", "mile", "pile"],
  ill: ["hill", "fill", "will", "pill", "still", "spill", "chill", "grill"],
  ime: ["time", "dime", "lime", "chime"],
  inch: ["inch", "pinch", "finch"],
  ind: ["find", "kind", "mind", "blind", "grind"],
  ine: ["line", "nine", "fine", "mine", "pine", "vine", "shine"],
  ing: ["king", "ring", "sing", "wing", "swing", "thing", "bring", "spring", "string"],
  ink: ["ink", "pink", "sink", "wink", "drink", "think", "blink"],
  int: ["mint", "hint", "print", "sprint"],
  ipe: ["pipe", "wipe", "ripe", "stripe"],
  ire: ["fire", "wire", "tire", "hire"],
  irl: ["girl", "twirl", "swirl", "whirl"],
  irt: ["shirt", "dirt", "skirt", "squirt"],
  ish: ["dish", "fish", "wish", "swish"],
  iss: ["kiss", "miss", "hiss", "bliss"],
  ist: ["list", "fist", "twist", "wrist", "mist"],
  itch: ["itch", "witch", "switch", "stitch", "pitch"],
  ite: ["bite", "kite", "white", "write", "site"],
  itten: ["kitten", "mitten", "bitten", "written"],
  oad: ["road", "toad", "load"],
  oak: ["oak", "soak", "cloak", "croak"],
  oast: ["toast", "roast", "coast", "boast"],
  oat: ["boat", "coat", "goat", "float"],
  ock: ["lock", "rock", "sock", "dock", "block", "clock", "knock"],
  oil: ["oil", "boil", "soil", "spoil", "coil"],
  oke: ["joke", "poke", "woke", "broke", "spoke", "smoke"],
  old: ["old", "cold", "gold", "hold", "told", "bold", "fold"],
  ole: ["hole", "mole", "pole", "whole", "stole"],
  ong: ["song", "long", "strong", "wrong"],
  ook: ["book", "cook", "look", "hook", "took", "shook"],
  ool: ["cool", "pool", "tool", "school", "drool"],
  oom: ["room", "broom", "zoom", "bloom"],
  oon: ["moon", "soon", "noon", "spoon"],
  oop: ["hoop", "scoop", "loop", "swoop"],
  oose: ["goose", "moose", "loose"],
  oot: ["boot", "root", "hoot", "toot", "scoot"],
  ope: ["hope", "rope", "slope", "scope"],
  ore: ["store", "more", "snore", "score", "shore", "wore"],
  ork: ["fork", "cork", "pork", "stork"],
  orn: ["corn", "horn", "born", "thorn"],
  ort: ["short", "sport", "sort", "fort"],
  oss: ["cross", "toss", "moss", "boss"],
  ote: ["note", "vote", "wrote", "quote"],
  ouch: ["couch", "ouch", "pouch", "grouch"],
  oud: ["cloud", "loud", "proud"],
  ound: ["round", "sound", "found", "ground", "pound", "hound"],
  ouse: ["house", "mouse", "blouse"],
  out: ["out", "shout", "scout", "spout", "trout", "snout"],
  uck: ["duck", "luck", "tuck", "truck", "stuck", "cluck"],
  umb: ["thumb", "crumb", "numb"],
  ummy: ["tummy", "yummy", "mummy", "gummy"],
  ump: ["jump", "bump", "dump", "lump", "pump", "stump"],
  unch: ["lunch", "munch", "crunch", "bunch", "punch"],
  unk: ["trunk", "skunk", "junk", "bunk"],
  unny: ["funny", "bunny", "sunny", "runny"],
  urn: ["turn", "burn", "churn"],
  ust: ["dust", "must", "rust", "just", "trust"],
  y: ["my", "by", "fly", "cry", "dry", "sky", "try", "why", "shy", "spy"],
};

/** Endings that say different sounds in different words, so only these words belong (`listed`). */
export const LISTED: Record<string, string[]> = {
  ar: ["car", "star", "far", "jar", "bar", "tar", "scar"],
  ash: [
    "splash",
    "crash",
    "cash",
    "dash",
    "flash",
    "trash",
    "rash",
    "smash",
    "mash",
    "bash",
    "stash",
  ],
  ave: ["cave", "gave", "save", "wave", "brave", "shave"],
  e: ["he", "she", "we", "me", "be"],
  ead: ["head", "bread", "spread", "thread", "dead", "instead"],
  ear: ["ear", "hear", "dear", "near", "year", "clear", "fear", "gear", "spear"],
  ear_bear: ["bear", "pear", "wear", "swear"],
  eat: ["eat", "seat", "meat", "treat", "heat", "neat", "wheat", "beat", "cheat"],
  eight: ["eight", "weight", "freight"],
  ever: ["never", "ever", "clever", "forever"],
  ey: ["they", "hey", "grey"],
  ive: ["five", "dive", "drive", "hive", "alive", "arrive"],
  o_go: ["go", "no", "so"],
  o_to: ["to", "do", "who", "two"],
  oe: ["toe", "doe", "foe", "woe", "hoe"],
  ome: ["home", "dome", "gnome"],
  one_bone: ["bone", "cone", "stone", "phone", "zone", "tone", "throne", "alone"],
  one_done: ["one", "done", "none"],
  ood: ["good", "wood", "hood", "stood"],
  ose: ["nose", "rose", "those", "hose", "chose"],
  ost_lost: ["lost", "cost", "frost"],
  ost_most: ["most", "ghost", "post", "host"],
  other: ["mother", "brother", "other", "another"],
  ould: ["could", "would", "should"],
  our_four: ["four", "your", "pour"],
  our_hour: ["hour", "our", "sour", "flour"],
  ove: ["love", "glove", "above", "dove", "shove"],
  ow_cow: ["cow", "how", "now", "wow", "bow", "brow", "plow", "chow", "meow", "ow"],
  ow_snow: [
    "snow",
    "grow",
    "show",
    "low",
    "row",
    "slow",
    "blow",
    "glow",
    "flow",
    "crow",
    "throw",
    "know",
  ],
  own_down: ["down", "town", "brown", "clown", "crown", "gown", "frown", "drown"],
  own_grown: ["grown", "own", "known", "shown", "thrown"],
  ull: ["full", "pull", "bull"],
  ush: ["rush", "brush", "crush", "hush", "mush", "blush", "flush", "slush"],
};

/** Words spelled like a family word that don't rhyme with it (`unlike`). */
export const UNLIKE = new Set([
  "are",
  "been",
  "break",
  "breast",
  "brie",
  "broad",
  "chile",
  "choose",
  "christ",
  "foot",
  "gross",
  "phase",
  "phrase",
  "pint",
  "plaid",
  "put",
  "quad",
  "quark",
  "quart",
  "quay",
  "said",
  "sean",
  "sew",
  "shall",
  "soot",
  "squad",
  "squat",
  "steak",
  "swab",
  "swamp",
  "swan",
  "swap",
  "swarm",
  "swat",
  "swatch",
  "touch",
  "wad",
  "wand",
  "want",
  "ward",
  "warm",
  "wart",
  "watch",
  "what",
  "wind",
  "wool",
  "work",
  "yea",
]);

const ALL = { ...FAMILIES, ...LISTED };
const MEMBER = new Map(
  Object.entries(ALL).flatMap(([family, words]) => words.map((word) => [word, family] as const)),
);

/** Consonants only: "qu" is one sound, and y is a consonant only at the front ("yes", not "typing"). */
const isOnset = (letters: string) => /^[^aeiou]?[^aeiouy]*$/.test(letters.replaceAll("qu", "q"));

/** The family a word belongs to, found the way the app does (WordFamilies.family). */
function familyOf(word: string): string | undefined {
  if (word.length < 2 || UNLIKE.has(word)) return undefined;
  const listed = MEMBER.get(word);

  if (listed) return listed;
  for (let start = 0; start < word.length && isOnset(word.slice(0, start)); start++) {
    const ending = word.slice(start);

    if (Object.hasOwn(FAMILIES, ending)) return ending;
  }

  return undefined;
}

/**
 * The strip's words for the word being typed: up to three from its family, leaving out the word
 * itself, so "cat" offers bat, hat and mat. None when the word has no family: the strip stays blank.
 */
export function rhymesFor(word: string): string[] {
  const lower = word.toLowerCase();
  const family = familyOf(lower);

  return family ? ALL[family].filter((w) => w !== lower).slice(0, 3) : [];
}

/**
 * The bead stair's colors, one per number from 1 to 10 (10 is the golden bead bar).
 * The number keys on the 123 layer wear them.
 */
export const BEADS: { n: number; name: string; color: string }[] = [
  { n: 1, name: "red", color: "#D2232A" },
  { n: 2, name: "green", color: "#2E9B45" },
  { n: 3, name: "pink", color: "#EE86AE" },
  { n: 4, name: "yellow", color: "#F2C318" },
  { n: 5, name: "light blue", color: "#6DBFE8" },
  { n: 6, name: "purple", color: "#8E5BB5" },
  { n: 7, name: "white", color: "#E9E2D2" },
  { n: 8, name: "brown", color: "#8A5A2E" },
  { n: 9, name: "dark blue", color: "#1E3A8A" },
  { n: 10, name: "gold", color: "#C9A227" },
];

/** Each digit's bead color, 1 to 9, for the beads under the number keys. */
export const BEADS_BY_DIGIT: Record<number, string> = Object.fromEntries(
  BEADS.filter((b) => b.n < 10).map((b) => [b.n, b.color]),
);

/** What a screen reader says for each mark on 123, as the app names them (MarkNames.swift). */
export const MARK_NAMES: Record<string, string> = {
  "-": "hyphen",
  "/": "slash",
  ":": "colon",
  ";": "semicolon",
  "(": "left parenthesis",
  ")": "right parenthesis",
  $: "dollar sign",
  "&": "ampersand",
  "@": "at sign",
  ".": "period",
  ",": "comma",
  "?": "question mark",
  "!": "exclamation mark",
  "'": "apostrophe",
};

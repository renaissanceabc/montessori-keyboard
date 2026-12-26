import Foundation

/// Rhyming words that share an ending ("-at": bat, cat, hat). The strip offers them to swap in for the word just typed.
///
/// Two tables. In the first, the ending always says the same sound, so any word made of consonants and that ending
/// belongs, listed or not ("spat" finds "-at"). In the second the same letters say different sounds in different
/// words (cow and snow, eat and great, cash and wash), so only the words listed belong. Its keys are the ending, with
/// a word after an underscore where two groups share one ("ow_cow", "ow_snow").
///
/// The strip shows the first three, so each family starts with the words a young child is likeliest to know.
public enum WordFamilies {
    public static let families: [String: [String]] = [
        "ab": ["cab", "crab", "lab", "grab", "tab", "dab", "jab"],
        "ad": ["bad", "dad", "had", "mad", "pad", "sad"],
        "ag": ["bag", "rag", "tag", "wag"],
        "am": ["ham", "jam", "yam", "clam", "ram", "swam"],
        "an": ["can", "fan", "man", "pan", "ran", "van"],
        "ap": ["cap", "lap", "map", "nap", "tap"],
        "at": ["bat", "cat", "hat", "mat", "rat", "sat"],
        "aw": ["saw", "paw", "draw", "straw", "claw", "jaw"],
        "ax": ["wax", "ax", "tax"],
        "ay": ["day", "play", "say", "way", "hay", "may", "pay", "stay", "gray"],
        "ea": ["sea", "tea", "pea", "flea"],
        "ed": ["bed", "red", "fed", "sled", "led", "wed"],
        "ee": ["bee", "see", "tree", "three", "knee", "glee"],
        "eg": ["leg", "peg", "beg"],
        "em": ["them", "stem", "gem", "hem"],
        "en": ["hen", "men", "pen", "ten"],
        "et": ["jet", "net", "pet", "vet", "wet"],
        "ew": ["new", "few", "grew", "blew", "chew", "drew"],
        "ib": ["bib", "crib", "rib", "fib"],
        "id": ["bid", "did", "hid", "kid", "lid"],
        "ie": ["pie", "tie", "lie"],
        "ig": ["big", "dig", "fig", "pig", "wig"],
        "im": ["him", "swim", "trim", "rim"],
        "in": ["bin", "fin", "pin", "tin", "win"],
        "ip": ["dip", "hip", "lip", "rip", "sip", "tip", "zip"],
        "it": ["bit", "fit", "hit", "kit", "pit", "sit"],
        "ix": ["six", "mix", "fix"],
        "ob": ["job", "cob", "sob", "rob", "mob"],
        "og": ["dog", "fog", "hog", "jog", "log"],
        "oo": ["zoo", "moo", "boo", "too"],
        "op": ["hop", "mop", "pop", "top"],
        "ot": ["cot", "dot", "got", "hot", "lot", "pot"],
        "ox": ["box", "fox", "ox"],
        "oy": ["boy", "toy", "joy", "soy"],
        "ub": ["tub", "cub", "rub", "scrub", "club"],
        "ud": ["mud", "bud", "thud"],
        "ue": ["blue", "true", "glue", "clue"],
        "ug": ["bug", "dug", "hug", "jug", "mug", "rug"],
        "um": ["drum", "gum", "hum", "yum", "plum"],
        "un": ["bun", "fun", "run", "sun"],
        "up": ["up", "cup", "pup"],
        "us": ["us", "bus", "plus"],
        "ut": ["cut", "nut", "hut", "shut", "rut"],
        "ace": ["face", "race", "place", "space", "lace", "trace"],
        "ack": ["back", "pack", "sack", "snack", "black", "track", "stack"],
        "ade": ["made", "shade", "grade", "wade", "blade", "trade"],
        "age": ["page", "cage", "stage", "age"],
        "aid": ["paid", "maid", "braid"],
        "ail": ["mail", "nail", "pail", "sail", "tail", "snail", "trail"],
        "ain": ["rain", "pain", "main", "train", "brain", "chain", "drain"],
        "air": ["hair", "chair", "pair", "fair", "air", "stair"],
        "ake": ["cake", "bake", "lake", "make", "take", "snake", "shake"],
        "ale": ["whale", "tale", "pale", "scale", "sale"],
        "alk": ["walk", "talk", "chalk", "stalk"],
        "all": ["ball", "call", "fall", "hall", "tall", "wall", "small"],
        "ame": ["game", "came", "name", "same", "tame", "flame", "frame"],
        "amp": ["lamp", "camp", "stamp", "damp", "ramp"],
        "ance": ["dance", "chance", "glance", "prance"],
        "and": ["hand", "sand", "land", "band", "stand", "and"],
        "ane": ["plane", "crane", "cane", "lane", "mane"],
        "ang": ["sang", "rang", "bang", "hang"],
        "ank": ["bank", "tank", "thank", "blank", "plank", "drank"],
        "ant": ["ant", "plant", "chant", "grant"],
        "ape": ["tape", "grape", "cape", "shape", "ape"],
        "ard": ["card", "hard", "yard"],
        "are": ["care", "share", "square", "scare", "hare"],
        "ark": ["park", "bark", "dark", "mark", "shark", "spark"],
        "arm": ["arm", "farm", "charm", "harm"],
        "art": ["art", "cart", "part", "start", "smart", "chart"],
        "ase": ["case", "chase", "base", "vase"],
        "ask": ["ask", "mask", "task"],
        "ass": ["grass", "glass", "class", "pass", "brass"],
        "ast": ["fast", "last", "past", "blast", "cast"],
        "atch": ["catch", "match", "patch", "hatch", "scratch"],
        "ate": ["gate", "late", "date", "plate", "skate", "crate"],
        "ath": ["bath", "math", "path"],
        "awn": ["lawn", "yawn", "dawn", "fawn"],
        "each": ["beach", "peach", "reach", "teach", "each"],
        "eak": ["beak", "squeak", "speak", "leak", "peak"],
        "eal": ["meal", "seal", "real", "deal", "heal"],
        "eam": ["team", "dream", "cream", "steam", "stream"],
        "ean": ["bean", "mean", "clean", "lean"],
        "east": ["east", "beast", "feast", "least"],
        "eck": ["neck", "check", "peck", "deck"],
        "edge": ["edge", "hedge", "ledge", "wedge"],
        "eed": ["seed", "need", "feed", "speed", "weed"],
        "eek": ["week", "peek", "seek", "creek", "cheek"],
        "eel": ["feel", "wheel", "heel", "peel", "steel"],
        "een": ["green", "queen", "seen", "teen"],
        "eep": ["sleep", "sheep", "keep", "deep", "jeep"],
        "eer": ["deer", "cheer", "steer", "peer"],
        "eet": ["feet", "sweet", "meet", "street"],
        "eeze": ["sneeze", "squeeze", "breeze", "freeze"],
        "elf": ["elf", "shelf", "self"],
        "ell": ["bell", "fell", "sell", "tell", "well", "yell", "shell", "smell", "spell"],
        "elt": ["belt", "felt", "melt"],
        "end": ["end", "bend", "send", "lend", "mend", "spend"],
        "ent": ["went", "tent", "sent", "bent", "spent"],
        "ess": ["dress", "less", "mess", "press"],
        "est": ["best", "nest", "rest", "test", "vest", "west", "chest"],
        "ice": ["ice", "mice", "nice", "rice", "dice", "slice", "twice"],
        "ick": ["kick", "lick", "pick", "sick", "chick", "stick", "brick", "trick"],
        "ide": ["hide", "ride", "side", "wide", "tide", "slide"],
        "ife": ["life", "wife", "knife"],
        "iff": ["cliff", "sniff", "stiff"],
        "ift": ["gift", "lift", "swift", "shift"],
        "ight": ["light", "night", "right", "sight", "tight", "bright", "fight"],
        "ike": ["bike", "like", "hike", "spike"],
        "ile": ["smile", "while", "mile", "pile"],
        "ill": ["hill", "fill", "will", "pill", "still", "spill", "chill", "grill"],
        "ime": ["time", "dime", "lime", "chime"],
        "inch": ["inch", "pinch", "finch"],
        "ind": ["find", "kind", "mind", "blind", "grind"],
        "ine": ["line", "nine", "fine", "mine", "pine", "vine", "shine"],
        "ing": ["king", "ring", "sing", "wing", "swing", "thing", "bring", "spring", "string"],
        "ink": ["ink", "pink", "sink", "wink", "drink", "think", "blink"],
        "int": ["mint", "hint", "print", "sprint"],
        "ipe": ["pipe", "wipe", "ripe", "stripe"],
        "ire": ["fire", "wire", "tire", "hire"],
        "irl": ["girl", "twirl", "swirl", "whirl"],
        "irt": ["shirt", "dirt", "skirt", "squirt"],
        "ish": ["dish", "fish", "wish", "swish"],
        "iss": ["kiss", "miss", "hiss", "bliss"],
        "ist": ["list", "fist", "twist", "wrist", "mist"],
        "itch": ["itch", "witch", "switch", "stitch", "pitch"],
        "ite": ["bite", "kite", "white", "write", "site"],
        "itten": ["kitten", "mitten", "bitten", "written"],
        "oad": ["road", "toad", "load"],
        "oak": ["oak", "soak", "cloak", "croak"],
        "oast": ["toast", "roast", "coast", "boast"],
        "oat": ["boat", "coat", "goat", "float"],
        "ock": ["lock", "rock", "sock", "dock", "block", "clock", "knock"],
        "oil": ["oil", "boil", "soil", "spoil", "coil"],
        "oke": ["joke", "poke", "woke", "broke", "spoke", "smoke"],
        "old": ["old", "cold", "gold", "hold", "told", "bold", "fold"],
        "ole": ["hole", "mole", "pole", "whole", "stole"],
        "ong": ["song", "long", "strong", "wrong"],
        "ook": ["book", "cook", "look", "hook", "took", "shook"],
        "ool": ["cool", "pool", "tool", "school", "drool"],
        "oom": ["room", "broom", "zoom", "bloom"],
        "oon": ["moon", "soon", "noon", "spoon"],
        "oop": ["hoop", "scoop", "loop", "swoop"],
        "oose": ["goose", "moose", "loose"],
        "oot": ["boot", "root", "hoot", "toot", "scoot"],
        "ope": ["hope", "rope", "slope", "scope"],
        "ore": ["store", "more", "snore", "score", "shore", "wore"],
        "ork": ["fork", "cork", "pork", "stork"],
        "orn": ["corn", "horn", "born", "thorn"],
        "ort": ["short", "sport", "sort", "fort"],
        "oss": ["cross", "toss", "moss", "boss"],
        "ote": ["note", "vote", "wrote", "quote"],
        "ouch": ["couch", "ouch", "pouch", "grouch"],
        "oud": ["cloud", "loud", "proud"],
        "ound": ["round", "sound", "found", "ground", "pound", "hound"],
        "ouse": ["house", "mouse", "blouse"],
        "out": ["out", "shout", "scout", "spout", "trout", "snout"],
        "uck": ["duck", "luck", "tuck", "truck", "stuck", "cluck"],
        "umb": ["thumb", "crumb", "numb"],
        "ummy": ["tummy", "yummy", "mummy", "gummy"],
        "ump": ["jump", "bump", "dump", "lump", "pump", "stump"],
        "unch": ["lunch", "munch", "crunch", "bunch", "punch"],
        "unk": ["trunk", "skunk", "junk", "bunk"],
        "unny": ["funny", "bunny", "sunny", "runny"],
        "urn": ["turn", "burn", "churn"],
        "ust": ["dust", "must", "rust", "just", "trust"],
        "y": ["my", "by", "fly", "cry", "dry", "sky", "try", "why", "shy", "spy"],
    ]

    /// Families whose ending says different sounds in different words, so only these words belong.
    public static let listed: [String: [String]] = [
        "ar": ["car", "star", "far", "jar", "bar", "tar", "scar"],
        "ash": ["splash", "crash", "cash", "dash", "flash", "trash", "rash", "smash", "mash", "bash", "stash"],
        "ave": ["cave", "gave", "save", "wave", "brave", "shave"],
        "e": ["he", "she", "we", "me", "be"],
        "ead": ["head", "bread", "spread", "thread", "dead", "instead"],
        "ear": ["ear", "hear", "dear", "near", "year", "clear", "fear", "gear", "spear"],
        "ear_bear": ["bear", "pear", "wear", "swear"],
        "eat": ["eat", "seat", "meat", "treat", "heat", "neat", "wheat", "beat", "cheat"],
        "eight": ["eight", "weight", "freight"],
        "ever": ["never", "ever", "clever", "forever"],
        "ey": ["they", "hey", "grey"],
        "ive": ["five", "dive", "drive", "hive", "alive", "arrive"],
        "o_go": ["go", "no", "so"],
        "o_to": ["to", "do", "who", "two"],
        "oe": ["toe", "doe", "foe", "woe", "hoe"],
        "ome": ["home", "dome", "gnome"],
        "one_bone": ["bone", "cone", "stone", "phone", "zone", "tone", "throne", "alone"],
        "one_done": ["one", "done", "none"],
        "ood": ["good", "wood", "hood", "stood"],
        "ose": ["nose", "rose", "those", "hose", "chose"],
        "ost_lost": ["lost", "cost", "frost"],
        "ost_most": ["most", "ghost", "post", "host"],
        "other": ["mother", "brother", "other", "another"],
        "ould": ["could", "would", "should"],
        "our_four": ["four", "your", "pour"],
        "our_hour": ["hour", "our", "sour", "flour"],
        "ove": ["love", "glove", "above", "dove", "shove"],
        "ow_cow": ["cow", "how", "now", "wow", "bow", "brow", "plow", "chow", "meow", "ow"],
        "ow_snow": ["snow", "grow", "show", "low", "row", "slow", "blow", "glow", "flow", "crow", "throw", "know"],
        "own_down": ["down", "town", "brown", "clown", "crown", "gown", "frown", "drown"],
        "own_grown": ["grown", "own", "known", "shown", "thrown"],
        "ull": ["full", "pull", "bull"],
        "ush": ["rush", "brush", "crush", "hush", "mush", "blush", "flush", "slush"],
    ]

    /// Words spelled like a family word that don't rhyme with it: "what" isn't "cat", "put" isn't "cut".
    static let unlike: Set<String> = [
        "are", "been", "break", "breast", "brie", "broad", "chile", "choose", "christ", "foot", "gross", "phase",
        "phrase", "pint", "plaid", "put", "quad", "quark", "quart", "quay", "said", "sean", "sew", "shall", "soot",
        "squad", "squat", "steak", "swab", "swamp", "swan", "swap", "swarm", "swat", "swatch", "touch", "wad", "wand",
        "want", "ward", "warm", "wart", "watch", "what", "wind", "wool", "work", "yea",
    ]

    /// Every family in both tables, by key.
    static let all: [String: [String]] = families.merging(listed) { first, _ in first }

    /// Each family word's family. Read before the endings, so listed words find their own group.
    static let member: [String: String] = all.reduce(into: [:]) { table, family in
        for word in family.value where table[word] == nil { table[word] = family.key }
    }

    /// The ending a key stands for: "ow_cow" is "-ow".
    public static func ending(of family: String) -> String {
        String(family.prefix { $0 != "_" })
    }

    /// The family the word belongs to, if any. "Cat" and "cat" both give "at".
    /// A listed word gives its own family. Any other word needs a family's ending after only consonants, as in a word
    /// family ("c-at", "fl-at"): "great" ends in "at" but doesn't rhyme with cat, so it gets none.
    public static func family(of word: String) -> String? {
        let lower = word.lowercased()
        guard lower.count >= 2, !unlike.contains(lower) else { return nil }
        if let family = member[lower] { return family }
        // Longest ending first, so a word goes to the family that shares the most of it.
        for start in lower.indices {
            guard isOnset(lower[..<start]) else { return nil }
            let ending = String(lower[start...])
            if families[ending] != nil { return ending }
        }
        return nil
    }

    /// Letters that can start a family word: consonants only. The "u" of "qu" is part of its sound ("quick"), and
    /// "y" is a consonant only at the front ("yes"). In "flying" and "typing" it is a vowel, so they get no rhymes
    /// rather than "king".
    static func isOnset(_ letters: Substring) -> Bool {
        letters.replacing("qu", with: "q").enumerated().allSatisfy { index, letter in
            letter.isLetter && LetterKind(letter) == .consonant && (letter != "y" || index == 0)
        }
    }

    /// Other words in the family, without the word itself. Empty when it has no family.
    public static func rhymes(for word: String, limit: Int = 5) -> [String] {
        guard let family = family(of: word) else { return [] }
        let lower = word.lowercased()
        return Array(all[family, default: []].filter { $0 != lower }.prefix(limit))
    }
}

/// The word just before the cursor, and whether a space follows it.
public struct TrailingWord: Equatable, Sendable {
    public let word: String
    public let trailingSpaces: Int

    /// Reads the last run of letters in the text before the cursor, allowing spaces after it.
    public init?(before text: String) {
        let trimmed = text.reversed().prefix { $0 == " " }
        let rest = text.dropLast(trimmed.count)
        let letters = rest.reversed().prefix { $0.isLetter }
        guard !letters.isEmpty else { return nil }
        word = String(letters.reversed())
        trailingSpaces = trimmed.count
    }

    /// How many characters to delete to remove the word (and the spaces after it).
    public var deleteCount: Int { word.count + trailingSpaces }

    /// `other` with this word's capitals: Cat gives Bat, and CAT, typed with caps lock, gives BAT.
    public func matchingCase(_ other: String) -> String {
        if word.count > 1, word.allSatisfy(\.isUppercase) { return other.uppercased() }
        guard word.first?.isUppercase == true else { return other }
        return other.prefix(1).uppercased() + other.dropFirst()
    }
}

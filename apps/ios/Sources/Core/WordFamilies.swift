import Foundation

/// Rhyming words that share an ending ("-at": bat, cat, hat). The strip offers them to swap in for the word just typed.
///
/// Two tables. In the first, the ending always says the same sound, so any word made of consonants and that ending
/// belongs, listed or not ("spat" finds "-at"). In the second the same letters say different sounds in different
/// words (cow and snow, eat and great, cash and wash), so only the words listed belong. Its keys are the ending, with
/// a word after an underscore where two groups share one ("ow_cow", "ow_snow").
public enum WordFamilies {
    public static let families: [String: [String]] = [
        "ab": ["cab", "dab", "jab", "lab", "tab"],
        "ad": ["bad", "dad", "had", "mad", "pad", "sad"],
        "ag": ["bag", "rag", "tag", "wag"],
        "am": ["ham", "jam", "ram", "yam"],
        "an": ["can", "fan", "man", "pan", "ran", "van"],
        "ap": ["cap", "lap", "map", "nap", "tap"],
        "at": ["bat", "cat", "hat", "mat", "rat", "sat"],
        "ed": ["bed", "fed", "led", "red", "wed"],
        "eg": ["beg", "keg", "leg", "peg"],
        "en": ["hen", "men", "pen", "ten"],
        "et": ["jet", "net", "pet", "vet", "wet"],
        "ib": ["bib", "fib", "rib"],
        "id": ["bid", "did", "hid", "kid", "lid"],
        "ig": ["big", "dig", "fig", "pig", "wig"],
        "in": ["bin", "fin", "pin", "tin", "win"],
        "ip": ["dip", "hip", "lip", "rip", "sip", "tip", "zip"],
        "it": ["bit", "fit", "hit", "kit", "pit", "sit"],
        "ob": ["cob", "job", "mob", "rob", "sob"],
        "og": ["dog", "fog", "hog", "jog", "log"],
        "op": ["hop", "mop", "pop", "top"],
        "ot": ["cot", "dot", "got", "hot", "lot", "pot"],
        "ug": ["bug", "dug", "hug", "jug", "mug", "rug"],
        "un": ["bun", "fun", "run", "sun"],
        "ut": ["cut", "hut", "nut", "rut"],
        "ack": ["back", "pack", "sack", "snack", "black", "track", "stack"],
        "ail": ["mail", "nail", "pail", "sail", "tail", "snail", "trail"],
        "ain": ["rain", "pain", "main", "train", "brain", "chain", "drain"],
        "ake": ["cake", "bake", "lake", "make", "take", "snake", "shake"],
        "all": ["ball", "call", "fall", "hall", "tall", "wall", "small"],
        "ame": ["game", "came", "name", "same", "tame", "flame", "frame"],
        "ank": ["bank", "tank", "thank", "drank", "blank", "plank"],
        "ark": ["park", "bark", "dark", "mark", "shark", "spark"],
        "ate": ["gate", "late", "date", "plate", "skate", "crate"],
        "ay": ["day", "play", "say", "way", "hay", "may", "pay", "stay", "gray"],
        "ee": ["bee", "see", "tree", "three", "knee", "glee"],
        "ell": ["bell", "fell", "sell", "tell", "well", "yell", "shell", "smell", "spell"],
        "est": ["best", "nest", "rest", "test", "vest", "west", "chest"],
        "ice": ["ice", "mice", "nice", "rice", "dice", "slice", "twice"],
        "ick": ["kick", "lick", "pick", "sick", "chick", "stick", "brick", "trick"],
        "ide": ["hide", "ride", "side", "wide", "tide", "slide"],
        "ight": ["light", "night", "right", "sight", "tight", "bright", "fight"],
        "ike": ["bike", "like", "hike", "spike"],
        "ill": ["hill", "fill", "will", "pill", "still", "spill", "chill", "grill"],
        "ine": ["line", "nine", "fine", "mine", "pine", "vine", "shine"],
        "ing": ["king", "ring", "sing", "wing", "swing", "thing", "bring", "spring", "string"],
        "ink": ["ink", "pink", "sink", "wink", "drink", "think", "blink"],
        "ish": ["dish", "fish", "wish", "swish"],
        "ite": ["bite", "kite", "white", "write", "site"],
        "ock": ["lock", "rock", "sock", "dock", "block", "clock", "knock"],
        "oke": ["joke", "poke", "woke", "smoke", "broke", "spoke"],
        "old": ["old", "cold", "gold", "hold", "told", "bold", "fold"],
        "oo": ["zoo", "moo", "boo", "too"],
        "ook": ["book", "cook", "look", "hook", "took", "shook"],
        "ool": ["cool", "pool", "tool", "school", "drool"],
        "oon": ["moon", "soon", "noon", "spoon"],
        "oat": ["boat", "coat", "goat", "float"],
        "ope": ["hope", "rope", "slope", "scope"],
        "ound": ["round", "sound", "found", "ground", "pound", "hound"],
        "out": ["out", "shout", "scout", "spout", "trout", "snout"],
        "oy": ["boy", "toy", "joy", "soy"],
        "uck": ["duck", "luck", "tuck", "truck", "stuck", "cluck"],
        "ump": ["jump", "bump", "dump", "lump", "pump", "stump"],
        "ust": ["dust", "must", "rust", "just", "trust"],
        "y": ["my", "by", "fly", "cry", "dry", "sky", "try", "why", "shy", "spy"],
    ]

    /// Families whose ending says different sounds in different words, so only these words belong.
    public static let listed: [String: [String]] = [
        "ar": ["car", "bar", "far", "jar", "star", "tar"],
        "ash": ["cash", "dash", "rash", "crash", "flash", "splash", "trash"],
        "ave": ["cave", "gave", "save", "wave", "brave"],
        "ear": ["ear", "dear", "fear", "hear", "near", "year", "gear", "clear"],
        "eat": ["eat", "beat", "heat", "meat", "neat", "seat", "treat", "wheat"],
        "o": ["go", "no", "so"],
        "oe": ["toe", "doe", "hoe", "foe", "woe"],
        "one": ["bone", "cone", "zone", "tone", "stone", "phone"],
        "ow_cow": ["cow", "how", "now", "wow", "bow", "brow", "plow", "chow"],
        "ow_snow": ["snow", "grow", "show", "low", "row", "slow", "blow", "glow", "flow", "crow", "throw", "know"],
        "own": ["down", "town", "gown", "brown", "clown", "crown", "frown"],
        "ush": ["rush", "hush", "mush", "brush", "crush", "blush"],
    ]

    /// Words spelled like a family word that don't rhyme with it: "what" isn't "cat", "put" isn't "cut".
    static let unlike: Set<String> = ["what", "put", "shall", "swan", "swap", "swat", "wool"]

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
        return families.keys.filter { lower.hasSuffix($0) && isOnset(lower.dropLast($0.count)) }
            .max { $0.count < $1.count }
    }

    /// Letters that can start a family word: consonants only. "y" counts as one, as on the tiles.
    static func isOnset(_ letters: Substring) -> Bool {
        letters.allSatisfy { $0.isLetter && LetterKind($0) == .consonant }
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

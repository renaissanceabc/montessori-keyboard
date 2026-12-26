import Foundation

/// What sits in the strip above the tiles.
public enum StripMode: String, Codable, CaseIterable, Sendable {
    /// Rhyming words to swap in for the word just typed.
    case rhymes
    /// Puzzle words (the, was, said) that start like the word being typed, and its rhymes once it has some.
    case puzzleWords
    /// The word just typed, one tile per letter. Tap a letter, then a tile, to change it.
    case letters
    /// Nothing. Just the tiles.
    case off
}

/// Every choice a grown-up makes in the app. The app writes it; the keyboard reads it.
public struct KeyboardSettings: Codable, Equatable, Sendable {
    public var order: KeyOrder = .abc
    public var cursive = false
    public var capitalsWithShift = false
    /// Turns shift on by itself at the start of a sentence. Only with `capitalsWithShift`.
    public var sentenceCapitals = false
    public var phonograms = true
    public var strip: StripMode = .rhymes
    public var numbers: NumberStyle = .beads
    /// Shows the number just typed in the strip, its units green, tens blue and hundreds red.
    public var placeValueColors = false
    public var letterSounds = true
    public var keyClicks = true

    public init() {}

    /// Decodes leniently, so a setting added later never wipes the ones already saved.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = KeyboardSettings()
        order = (try? c.decode(KeyOrder.self, forKey: .order)) ?? d.order
        cursive = (try? c.decode(Bool.self, forKey: .cursive)) ?? d.cursive
        capitalsWithShift = (try? c.decode(Bool.self, forKey: .capitalsWithShift)) ?? d.capitalsWithShift
        sentenceCapitals = (try? c.decode(Bool.self, forKey: .sentenceCapitals)) ?? d.sentenceCapitals
        phonograms = (try? c.decode(Bool.self, forKey: .phonograms)) ?? d.phonograms
        strip = (try? c.decode(StripMode.self, forKey: .strip)) ?? d.strip
        numbers = (try? c.decode(NumberStyle.self, forKey: .numbers)) ?? d.numbers
        placeValueColors = (try? c.decode(Bool.self, forKey: .placeValueColors)) ?? d.placeValueColors
        letterSounds = (try? c.decode(Bool.self, forKey: .letterSounds)) ?? d.letterSounds
        keyClicks = (try? c.decode(Bool.self, forKey: .keyClicks)) ?? d.keyClicks
    }
}

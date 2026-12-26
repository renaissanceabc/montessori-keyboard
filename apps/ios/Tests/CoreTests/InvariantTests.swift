import Foundation
import Testing

@testable import MontessoriCore

/// The rules the core data relies on without stating them, checked over every value they can take.
/// `docs/invariants.md` says where each one is relied on and what breaks without it.
struct InvariantTests {
    static let alphabet = Array("abcdefghijklmnopqrstuvwxyz")

    // MARK: Layouts

    @Test(arguments: KeyOrder.allCases)
    func `every order holds each letter once, in rows of at most ten`(order: KeyOrder) {
        #expect(order.rows.flatMap { $0 }.sorted() == Self.alphabet)
        #expect(order.rows.count == 3)
        // KeyRow sizes a tile from a ten-tile grid.
        #expect(order.rows.allSatisfy { $0.count <= 10 })
    }

    @Test func `every letter capitalizes to one character`() {
        // KeyboardModel.hold makes a Character from the shifted label, which traps on more than one.
        for letter in Self.alphabet {
            #expect(letter.uppercased().count == 1)
            #expect(Character(letter.uppercased()).lowercased() == String(letter))
        }
    }

    // MARK: Phonograms and sounds

    @Test func `each letter's teams start with it, once each, and have a sound`() {
        for (letter, teams) in Phonograms.byLetter {
            #expect(Self.alphabet.contains(letter))
            #expect(!teams.isEmpty)
            #expect(Set(teams).count == teams.count, "VoiceOver lists teams by id, so a repeat would collide")
            for team in teams {
                #expect(team.first == letter)
                #expect(team.count >= 2)
                #expect(LetterSounds.ipa(for: team) != nil, "\(team) would be read as letters, not its sound")
            }
        }
    }

    @Test func `capital teams are the same teams, capitalized`() {
        for letter in Self.alphabet {
            let lower = Phonograms.teams(for: letter)
            let upper = Phonograms.teams(for: Character(letter.uppercased()))
            #expect(upper.map { $0.lowercased() } == lower)
            #expect(upper.allSatisfy { $0.first?.isUppercase == true })
            #expect(upper.allSatisfy { LetterSounds.ipa(for: $0) != nil })
        }
    }

    @Test func `every letter has a sound, in either case`() {
        for letter in Self.alphabet {
            #expect(LetterSounds.ipa(for: String(letter)) != nil)
            #expect(LetterSounds.ipa(for: letter.uppercased()) != nil)
        }
        // And no sound is kept for a team nobody can type.
        let typeable = Set(Phonograms.byLetter.values.joined())
        #expect(Set(LetterSounds.teams.keys) == typeable)
    }

    // MARK: Word families

    @Test func `every family word is its family's ending after consonants, in one family only`() {
        var seen: [String: String] = [:]
        for (family, words) in WordFamilies.families {
            for word in words {
                #expect(WordFamilies.isOnset(word.dropLast(family.count)), "\(word) must be consonants and -\(family)")
            }
        }
        for (family, words) in WordFamilies.all {
            #expect(!family.isEmpty)
            for word in words {
                #expect(!WordFamilies.unlike.contains(word), "\(word) is listed and also marked as not rhyming")
                #expect(WordFamilies.family(of: word) == family, "\(word) must stay in \(family) after a swap")
                #expect(seen[word] == nil, "\(word) is in \(seen[word] ?? "") and \(family)")
                seen[word] = family
            }
        }
    }

    @Test func `a swap stays in the family and never offers the word itself`() {
        for (family, words) in WordFamilies.all {
            for word in words + words.map(\.capitalized) {
                let rhymes = WordFamilies.rhymes(for: word, limit: 3)
                #expect(rhymes.count == min(3, words.count - 1))
                #expect(!rhymes.contains(word.lowercased()))
                #expect(rhymes.allSatisfy { WordFamilies.family(of: $0) == family })
            }
        }
    }

    @Test(arguments: [
        "great", "sweat", "break", "robin", "began", "cabin", "about", "what", "Put", "shall", "wash", "shoe",
        "scow", "happy", "squat", "quart", "want", "watch", "warm", "broad", "touch", "said",
    ])
    func `a word that only ends in a family's letters gets no rhymes`(word: String) {
        #expect(WordFamilies.family(of: word) == nil)
        #expect(WordFamilies.rhymes(for: word).isEmpty)
    }

    @Test(arguments: [
        ("chat", "at"), ("flat", "at"), ("Spin", "in"), ("shop", "op"), ("at", "at"), ("yet", "et"), ("rain", "ain"),
        ("boat", "oat"), ("stay", "ay"), ("toy", "oy"), ("cow", "ow_cow"), ("bow", "ow_cow"), ("snow", "ow_snow"),
        ("toe", "oe"), ("Meat", "eat"), ("fright", "ight"), ("quick", "ick"), ("squeak", "eak"),
        ("yard", "ard"), ("wear", "ear_bear"), ("alone", "one_bone"),
    ])
    func `a word built on a family's ending finds it`(word: String, family: String) {
        #expect(WordFamilies.family(of: word) == family)
    }

    // MARK: The word before the cursor

    /// Every string up to five characters from letters (both cases), a space, a full stop and a new line.
    static let texts: [String] = {
        let pieces: [Character] = ["a", "B", " ", ".", "\n"]
        var all = [""]
        var level = [""]
        for _ in 0..<5 {
            level = level.flatMap { text in pieces.map { text + String($0) } }
            all += level
        }
        return all
    }()

    @Test func `deleting deleteCount characters removes exactly the word and its spaces`() {
        for sample in Self.texts {
            guard let trailing = TrailingWord(before: sample) else {
                // No word: the text doesn't end in letters, spaces aside.
                #expect(sample.reversed().drop { $0 == " " }.first?.isLetter != true)
                continue
            }
            let kept = String(sample.dropLast(trailing.deleteCount))
            let spaces = String(repeating: " ", count: trailing.trailingSpaces)
            let rebuilt = kept + trailing.word + spaces
            #expect(rebuilt == sample)
            #expect(trailing.word.allSatisfy { $0.isLetter })
            // The word is the whole run: nothing kept just before it is a letter.
            #expect(kept.last?.isLetter != true)
        }
    }

    // MARK: Numbers

    @Test func `spelling is one to one, so the gate has a single answer`() {
        var spelled: [String: Int] = [:]
        for number in 0...999 {
            let words = NumberWords.spell(number)
            #expect(spelled[words] == nil, "\(number) and \(spelled[words] ?? -1) spell alike")
            spelled[words] = number
            #expect(!words.contains { $0.isNumber }, "the gate must not show a digit")
        }
    }

    @Test func `challenges are three digits with no zero`() {
        var generator = Seeded(seed: 7)
        for _ in 0..<5_000 {
            let n = NumberWords.randomChallenge(using: &generator)
            #expect((111...999).contains(n))
            #expect(!String(n).contains("0"))
        }
    }

    @Test func `a digit key's spoken word is in range`() {
        // KeyboardModel.tap(symbol:) spells any symbol that parses as an Int; spell traps outside 0 to 999.
        let symbols = (0...9).map(String.init) + "-/:;()$&@.,?!'".map(String.init)
        for symbol in symbols {
            if let digit = Int(symbol) { #expect((0...999).contains(digit)) }
        }
    }

    @Test func `only 1 to 9 have beads`() {
        for digit in -1...10 {
            #expect((BeadStair.color(for: digit) != nil) == (1...9).contains(digit))
        }
        #expect(BeadStair.colors.count == 10)
    }

    // MARK: Settings

    static let allSettings: [KeyboardSettings] = {
        var all: [KeyboardSettings] = []
        for order in KeyOrder.allCases {
            for strip in StripMode.allCases {
                for numbers in NumberStyle.allCases {
                    for flags in 0..<128 {
                        var s = KeyboardSettings()
                        s.order = order
                        s.strip = strip
                        s.numbers = numbers
                        s.cursive = flags & 1 != 0
                        s.capitalsWithShift = flags & 2 != 0
                        s.phonograms = flags & 4 != 0
                        s.letterSounds = flags & 8 != 0
                        s.keyClicks = flags & 16 != 0
                        s.sentenceCapitals = flags & 32 != 0
                        s.placeValueColors = flags & 64 != 0
                        all.append(s)
                    }
                }
            }
        }
        return all
    }()

    @Test func `every combination of settings survives the trip to the keyboard`() throws {
        #expect(Self.allSettings.count == 3072)
        for settings in Self.allSettings {
            let data = try JSONEncoder().encode(settings)
            #expect(try JSONDecoder().decode(KeyboardSettings.self, from: data) == settings)
        }
    }

    @Test func `a missing or garbled setting never wipes the others`() throws {
        let keys = [
            "order", "cursive", "capitalsWithShift", "phonograms", "strip", "numbers", "letterSounds", "keyClicks",
            "sentenceCapitals", "placeValueColors",
        ]
        let defaults =
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(KeyboardSettings())) as? [String: Any]
        for settings in [Self.allSettings[0], Self.allSettings[300], Self.allSettings[3071]] {
            let full = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
            #expect(Set(full.keys) == Set(keys), "a new setting needs a line in the lenient decoder")
            for mask in 0..<(1 << keys.count) {
                var json = full
                for (bit, key) in keys.enumerated() where mask & (1 << bit) != 0 {
                    json[key] = bit.isMultiple(of: 2) ? nil : "garbled"
                }
                let decoded = try JSONDecoder().decode(
                    KeyboardSettings.self, from: JSONSerialization.data(withJSONObject: json))
                let back = try #require(
                    JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any])
                for (bit, key) in keys.enumerated() {
                    let expected = mask & (1 << bit) != 0 ? defaults?[key] : full[key]
                    #expect("\(back[key] ?? "")" == "\(expected ?? "")", "\(key) with mask \(mask)")
                }
            }
        }
    }
}

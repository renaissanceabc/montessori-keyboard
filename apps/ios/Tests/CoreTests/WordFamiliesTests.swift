import Testing

@testable import MontessoriCore

struct WordFamiliesTests {
    @Test func `rhymes leave out the word itself`() {
        let rhymes = WordFamilies.rhymes(for: "cat")
        #expect(!rhymes.contains("cat"))
        #expect(rhymes.allSatisfy { $0.hasSuffix("at") })
        #expect(rhymes.count == 5)
    }

    @Test func `capitals still find the family`() {
        #expect(WordFamilies.family(of: "Sun") == "un")
    }

    @Test func `a word outside every family gets nothing`() {
        #expect(WordFamilies.rhymes(for: "zebra").isEmpty)
        #expect(WordFamilies.rhymes(for: "a").isEmpty)
    }

    @Test func `every family word ends in its family's ending`() {
        for (family, words) in WordFamilies.all {
            for word in words { #expect(word.hasSuffix(WordFamilies.ending(of: family)), "\(word) in \(family)") }
        }
    }

    @Test(arguments: [
        "cow", "bow", "how", "now", "toe", "snow", "grow", "ball", "call", "day", "play", "see", "tree", "boy",
        "fly", "my", "ice", "nice", "cake", "night", "king", "jump", "duck", "book", "moon", "boat", "eat", "car",
        "down", "go", "he", "we", "me", "to", "do", "who", "one", "green", "sleep", "street", "house", "home", "bear",
        "pear", "hair", "sand", "hand", "girl", "shirt", "good", "could", "love", "mother", "never", "funny", "kitten",
        "quick", "quack", "queen", "quit",
    ])
    func `common words a child types have rhymes`(word: String) {
        #expect(WordFamilies.rhymes(for: word, limit: 3).count >= 2, "\(word)")
    }

    @Test func `cow and snow end alike but rhyme apart`() {
        #expect(WordFamilies.rhymes(for: "cow", limit: 3) == ["how", "now", "wow"])
        #expect(WordFamilies.rhymes(for: "snow", limit: 3) == ["grow", "show", "low"])
        #expect(WordFamilies.family(of: "brow") != WordFamilies.family(of: "blow"))
    }

    @Test func `an unlisted word with a mixed ending gets nothing rather than a wrong rhyme`() {
        // "-ow" says /aʊ/ in cow and /oʊ/ in snow, so a word missing from both lists gets no guess.
        #expect(WordFamilies.family(of: "scow") == nil)
        // "-ea" in great and sweat isn't the "-eat" in seat.
        #expect(WordFamilies.family(of: "great") == nil)
        #expect(WordFamilies.family(of: "sweat") == nil)
    }

    /// "ing" and "ed" on the end of a word with y for its vowel aren't the "-ing" in king or the "-ed" in bed.
    @Test(arguments: ["flying", "trying", "crying", "typing", "stylish", "typed", "Ryan", "Dylan"])
    func `y inside a word is a vowel, so the letters after it are not a family`(word: String) {
        #expect(WordFamilies.family(of: word) == nil)
    }

    @Test func `bear and near end alike but rhyme apart`() {
        #expect(WordFamilies.rhymes(for: "bear", limit: 3) == ["pear", "wear", "swear"])
        #expect(WordFamilies.rhymes(for: "near", limit: 3) == ["ear", "hear", "dear"])
        #expect(WordFamilies.rhymes(for: "stone", limit: 3) == ["bone", "cone", "phone"])
        #expect(WordFamilies.rhymes(for: "one", limit: 3) == ["done", "none"])
    }

    @Test func `every family has at least two rhymes to offer`() {
        for (family, words) in WordFamilies.all { #expect(words.count >= 3, "\(family)") }
    }

    @Test(arguments: [
        ("the cat", "cat", 0),
        ("the cat ", "cat", 1),
        ("hi, sun  ", "sun", 2),
    ])
    func `the trailing word is the last letters before the cursor`(text: String, word: String, spaces: Int) throws {
        let trailing = try #require(TrailingWord(before: text))
        #expect(trailing.word == word)
        #expect(trailing.trailingSpaces == spaces)
        #expect(trailing.deleteCount == word.count + spaces)
    }

    @Test func `no word before punctuation or nothing`() {
        #expect(TrailingWord(before: "") == nil)
        #expect(TrailingWord(before: "cat.") == nil)
        #expect(TrailingWord(before: "   ") == nil)
    }
}

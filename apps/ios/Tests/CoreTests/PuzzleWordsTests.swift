import Testing

@testable import MontessoriCore

struct PuzzleWordsTests {
    @Test func `every puzzle word is lowercase, once, and can be reached`() {
        #expect(Set(PuzzleWords.words).count == PuzzleWords.words.count)
        for word in PuzzleWords.words {
            #expect(word.count > 1 && word.allSatisfy { $0.isLetter && $0.isLowercase }, "\(word)")
            // Some start of it, short of the whole word, puts it in one of the strip's three slots.
            let starts = (1..<word.count).map { String(word.prefix($0)) }
            #expect(starts.contains { PuzzleWords.starting(with: $0).contains(word) }, "\(word) never shows")
        }
    }

    @Test func `only longer words with the same start are offered, most common first`() {
        #expect(PuzzleWords.starting(with: "s") == ["she", "said", "some"])
        #expect(PuzzleWords.starting(with: "Sa") == ["said"])
        #expect(PuzzleWords.starting(with: "the") == ["they", "there", "their"])
        #expect(PuzzleWords.starting(with: "said").isEmpty)
        #expect(PuzzleWords.starting(with: "zz").isEmpty)
        #expect(PuzzleWords.starting(with: "").isEmpty)
    }
}

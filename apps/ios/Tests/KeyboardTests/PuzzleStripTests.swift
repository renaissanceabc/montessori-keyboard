import MontessoriCore
import Testing

@testable import MontessoriUI

/// The strip in Puzzle words: puzzle words while a word is being typed, rhymes once it has some.
@MainActor
struct PuzzleStripTests {
    static func model(_ text: String, strip: StripMode = .puzzleWords) -> (KeyboardModel, ModelTests.Page) {
        let page = ModelTests.Page(text)
        var settings = ModelTests.settings()
        settings.strip = strip
        return (KeyboardModel(settings: settings, host: .page(page)), page)
    }

    @Test func `the strip offers puzzle words until the word has rhymes`() {
        #expect(Self.model("").0.stripWords.isEmpty)
        #expect(Self.model("i s").0.stripWords == ["she", "said", "some"])
        #expect(Self.model("cu").0.stripWords.isEmpty)
        let (cat, _) = Self.model("cat")
        #expect(!cat.stripWords.isEmpty && cat.stripWords == cat.rhymes)
    }

    @Test func `a word finished with a space gets no puzzle words`() {
        #expect(Self.model("the ").0.stripWords.isEmpty)
    }

    @Test func `picking one finishes the word and keeps its capital`() {
        let (model, page) = Self.model("and Sa")
        model.swap(to: "said")
        #expect(page.text == "and Said")
    }

    @Test func `the rhymes strip never shows puzzle words`() {
        #expect(Self.model("sa", strip: .rhymes).0.stripWords.isEmpty)
    }
}

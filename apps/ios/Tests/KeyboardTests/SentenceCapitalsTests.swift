import MontessoriCore
import Testing

@testable import MontessoriUI

/// The automatic capital at the start of a sentence, off unless a grown-up turns it on.
@MainActor
struct SentenceCapitalsTests {
    static func model(_ text: String = "", on: Bool = true, capitals: Bool = true) -> (KeyboardModel, ModelTests.Page) {
        let page = ModelTests.Page(text)
        var settings = ModelTests.settings()
        settings.capitalsWithShift = capitals
        settings.sentenceCapitals = on
        return (KeyboardModel(settings: settings, host: .page(page)), page)
    }

    static func type(_ text: String, on model: KeyboardModel) {
        for character in text {
            switch character {
            case " ": model.tapSpace()
            case "\n": model.tapReturn()
            case ".", "!", "?":
                model.toggleLayer()
                model.tap(symbol: String(character))
                model.toggleLayer()
            default: model.tap(letter: character)
            }
        }
    }

    @Test func `each sentence and line starts with a capital`() {
        let (model, page) = Self.model()
        Self.type("the cat sat. it ran\nwhy? ok", on: model)
        #expect(page.text == "The cat sat. It ran\nWhy? Ok")
    }

    @Test func `it stays off by default, and without shift`() {
        #expect(!KeyboardSettings().sentenceCapitals)
        for (on, capitals) in [(false, true), (true, false)] {
            let (model, page) = Self.model(on: on, capitals: capitals)
            Self.type("hi. yes", on: model)
            #expect(page.text == "hi. yes")
        }
    }

    @Test func `shift tapped at the start types a small letter`() {
        let (model, page) = Self.model()
        #expect(model.shifted)
        model.tapShift(at: 10)
        #expect(!model.shifted)
        Self.type("hi", on: model)
        #expect(page.text == "hi")
    }

    @Test func `deleting back to the start brings the capital back`() {
        let (model, page) = Self.model()
        Self.type("a", on: model)
        #expect(!model.shifted)
        model.tapDelete()
        #expect(page.text.isEmpty && model.shifted)
    }

    @Test func `moving the cursor away from the start turns it off, but not a shift that was tapped`() {
        let (model, page) = Self.model()
        page.text = "the ca"
        model.refresh()
        #expect(!model.shifted)
        model.tapShift(at: 10)
        page.text = "the "
        model.refresh()
        #expect(model.shifted)
    }

    @Test func `caps lock stays on through a sentence`() {
        let (model, page) = Self.model("a")
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        Self.type("b. c d", on: model)
        #expect(page.text == "aB. C D" && model.capsLock)
    }

    @Test func `a capital from the popup is a capital team`() {
        let (model, page) = Self.model()
        model.hold(letter: "s")
        model.pick(1)
        #expect(page.text == "Sh" && !model.shifted)
    }

    @Test func `email, web and fields that turn capitals off get none`() {
        let (model, _) = Self.model()
        for field in [
            FieldTraits(kind: .email), FieldTraits(kind: .web), FieldTraits(kind: .text, sentenceCapitals: false),
        ] {
            model.fit(to: FieldTraits())
            #expect(model.shifted)
            model.fit(to: field)
            #expect(!model.shifted, "\(field)")
        }
    }

    @Test func `turning the setting on or off takes effect at once`() {
        let (model, _) = Self.model(on: false)
        #expect(!model.shifted)
        model.settings.sentenceCapitals = true
        #expect(model.shifted)
        model.settings.sentenceCapitals = false
        #expect(!model.shifted)
        model.settings.sentenceCapitals = true
        model.settings.capitalsWithShift = false
        #expect(!model.shifted)
    }

    @Test func `selecting a word mid-sentence doesn't turn shift on`() {
        let page = ModelTests.Page("The ")
        var selected = false
        var settings = ModelTests.settings()
        settings.sentenceCapitals = true
        var host = KeyboardHost.page(page)
        host.hasSelection = { selected }
        let model = KeyboardModel(settings: settings, host: host)
        selected = true
        model.refresh()
        #expect(!model.shifted)
        model.open(on: FieldTraits())
        #expect(!model.shifted)
    }

    @Test func `the keyboard opens with shift on at the start of a sentence`() {
        let page = ModelTests.Page("")
        var settings = ModelTests.settings()
        settings.sentenceCapitals = true
        let model = KeyboardModel(settings: settings, host: .page(page))
        model.open(on: FieldTraits())
        #expect(model.shifted && !model.capsLock)
    }
}

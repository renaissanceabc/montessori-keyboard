import MontessoriCore
import Testing

@testable import MontessoriUI

/// The phonogram box: a layer of letter teams behind a key beside space, off unless a grown-up turns it on.
@MainActor
struct PhonogramBoxTests {
    static func model(on: Bool = true) -> (KeyboardModel, ModelTests.Page) {
        let page = ModelTests.Page("")
        var settings = ModelTests.settings()
        settings.phonogramBox = on
        return (KeyboardModel(settings: settings, host: .page(page)), page)
    }

    @Test func `a team types whole, stays one tile and goes back to the letters`() {
        let (model, page) = Self.model()
        model.togglePhonogramBox()
        #expect(model.layer == .phonograms)
        model.tap(team: "sh")
        #expect(model.layer == .letters)
        for letter in "ip" { model.tap(letter: letter) }
        #expect(page.text == "ship" && model.pieces == ["sh", "i", "p"])
    }

    @Test func `shift carries into the box`() {
        let (model, page) = Self.model()
        model.tapShift()
        model.togglePhonogramBox()
        #expect(model.label(for: "ch") == "Ch")
        model.tap(team: model.label(for: "ch"))
        #expect(page.text == "Ch" && !model.shifted)
    }

    @Test func `the box closes from its own key, from abc, and when it's turned off`() {
        let (model, _) = Self.model()
        model.togglePhonogramBox()
        model.togglePhonogramBox()
        #expect(model.layer == .letters)
        model.togglePhonogramBox()
        model.toggleLayer()
        #expect(model.layer == .letters)
        model.togglePhonogramBox()
        model.settings.phonogramBox = false
        #expect(model.layer == .letters)
    }

    @Test func `it's off by default`() {
        #expect(!KeyboardSettings().phonogramBox)
        let (model, _) = Self.model(on: false)
        model.togglePhonogramBox()
        #expect(model.layer == .letters)
    }
}

import MontessoriCore
import Testing
import UIKit

@testable import MontessoriUI

/// The behaviors borrowed from Apple's keyboard (ENG-3418): caps lock on a double tap of shift, and fitting the
/// keyboard to the field it types into.
@MainActor
struct AppleKeyboardTests {
    final class Page {
        var text = ""
        /// Selected after `text`: the next delete takes it, as in a real field.
        var selected = ""
    }

    static func model(capitals: Bool = true, cursor: ((Int) -> Void)? = nil) -> (KeyboardModel, Page) {
        let page = Page()
        var settings = KeyboardSettings()
        settings.capitalsWithShift = capitals
        settings.letterSounds = false
        let host = KeyboardHost(
            insert: { page.text += $0 },
            deleteBackward: {
                if !page.selected.isEmpty {
                    page.selected = ""
                } else if !page.text.isEmpty {
                    page.text.removeLast()
                }
            },
            textBeforeCursor: { page.text },
            hasSelection: { !page.selected.isEmpty },
            moveCursor: cursor,
            canSpeak: false
        )
        return (KeyboardModel(settings: settings, host: host), page)
    }

    // MARK: Caps lock

    @Test func `two quick taps on shift lock capitals until shift is tapped again`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.tapShift(at: 10.2)
        #expect(model.capsLock && model.shifted)
        for letter in "mom" { model.tap(letter: letter) }
        model.toggleLayer()
        model.toggleLayer()
        model.tap(letter: "s")
        #expect(page.text == "MOMS")
        model.tapShift(at: 12)
        #expect(!model.capsLock && !model.shifted)
        model.tap(letter: "a")
        #expect(page.text == "MOMSa")
    }

    @Test func `a slow second tap turns shift off instead of locking it`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.tapShift(at: 10 + KeyboardModel.capsLockWindow + 0.05)
        #expect(!model.capsLock && !model.shifted)
        model.tap(letter: "a")
        #expect(page.text == "a")
    }

    @Test func `one tap still capitalizes one letter`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.tap(letter: "c")
        model.tap(letter: "a")
        #expect(page.text == "Ca")
        // A tap after a letter starts over, rather than locking with the first tap.
        model.tapShift(at: 10.1)
        #expect(model.shifted && !model.capsLock)
    }

    @Test func `turning capitals off lets go of caps lock`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        model.settings.capitalsWithShift = false
        #expect(!model.capsLock && !model.shifted)
        model.tap(letter: "a")
        #expect(page.text == "a")
    }

    @Test func `without capitals shift never locks`() {
        let (model, _) = Self.model(capitals: false)
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        #expect(!model.capsLock && !model.shifted)
    }

    @Test func `caps lock holds for teams and rhymes`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        for letter in "fi" { model.tap(letter: letter) }
        model.hold(letter: "s")
        #expect(model.trayChoices == ["S", "SH"])
        model.pick(1)
        #expect(page.text == "FISH")
        model.swap(to: "dish")
        #expect(page.text == "DISH")
    }

    @Test func `one shift still gives a team one capital`() {
        let (model, page) = Self.model()
        model.tapShift(at: 10)
        model.hold(letter: "s")
        #expect(model.trayChoices == ["S", "Sh"])
        model.pick(1)
        for letter in "ip" { model.tap(letter: letter) }
        model.swap(to: "tip")
        #expect(page.text == "Tip")
    }

    @Test func `turning capitals off closes a popup of capitals`() {
        let (model, _) = Self.model()
        model.tapShift(at: 10)
        model.hold(letter: "s")
        model.settings.capitalsWithShift = false
        #expect(model.trayLetter == nil)
    }

    // MARK: Selected text

    @Test func `with text selected the strip lets go of the word before it`() {
        let (model, page) = Self.model()
        page.text = "big "
        model.refresh()
        #expect(!model.rhymes.isEmpty)
        page.selected = "cat"
        model.refresh()
        #expect(model.rhymes.isEmpty && model.trailing == nil)
        model.swap(to: "dig")
        #expect(page.text == "big " && page.selected == "cat")
        page.selected = ""
        model.refresh()
        #expect(model.trailing?.word == "big")
    }

    // MARK: Fitting the field

    @Test func `showing again opens fresh, on the layer the field asks for`() {
        let (model, _) = Self.model(cursor: { _ in })
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        model.hold(letter: "s")
        model.open(on: FieldTraits())
        #expect(!model.shifted && !model.capsLock && model.trayLetter == nil)
        model.toggleLayer()
        model.beginTrackpad()
        model.open(on: FieldTraits())
        #expect(model.layer == .letters && !model.trackpad)
        model.open(on: FieldTraits(kind: .number))
        #expect(model.layer == .numbers)
    }

    @Test func `a number field opens on 123 and a text field on the letters`() {
        let (model, _) = Self.model()
        model.fit(to: FieldTraits(kind: .number))
        #expect(model.layer == .numbers)
        model.fit(to: FieldTraits(kind: .text))
        #expect(model.layer == .letters)
    }

    @Test func `the same kind of field leaves the layer where the child put it`() {
        let (model, _) = Self.model()
        model.toggleLayer()
        model.fit(to: FieldTraits(kind: .text, returnLook: .search))
        #expect(model.layer == .numbers)
        #expect(model.field.returnLook == .search)
    }

    @Test func `a new kind of field lets go of shift and closes the popup`() {
        let (model, _) = Self.model()
        model.tapShift(at: 10)
        model.tapShift(at: 10.1)
        model.hold(letter: "s")
        model.fit(to: FieldTraits(kind: .email))
        #expect(!model.shifted && !model.capsLock && model.trayLetter == nil)
    }

    @Test func `field traits read from UIKit`() {
        #expect(FieldTraits(keyboardType: nil, returnKeyType: nil) == FieldTraits())
        #expect(FieldTraits(keyboardType: .numberPad, returnKeyType: .default).kind == .number)
        #expect(FieldTraits(keyboardType: .decimalPad, returnKeyType: .default).kind == .number)
        #expect(FieldTraits(keyboardType: .phonePad, returnKeyType: .default).kind == .number)
        #expect(FieldTraits(keyboardType: .numbersAndPunctuation, returnKeyType: .default).kind == .number)
        #expect(FieldTraits(keyboardType: .emailAddress, returnKeyType: .default).kind == .email)
        #expect(FieldTraits(keyboardType: .URL, returnKeyType: .go).kind == .web)
        #expect(FieldTraits(keyboardType: .webSearch, returnKeyType: .default).kind == .web)
        #expect(FieldTraits(keyboardType: .twitter, returnKeyType: .default).kind == .text)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .search).returnLook == .search)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .google).returnLook == .search)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .send).returnLook == .send)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .go).returnLook == .go)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .done).returnLook == .done)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .next).returnLook == .done)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: .default).returnLook == .newline)
    }

    @Test func `sentence capitals read from UIKit`() {
        #expect(FieldTraits(keyboardType: nil, returnKeyType: nil).sentenceCapitals)
        #expect(
            FieldTraits(keyboardType: .default, returnKeyType: .default, autocapitalizationType: .sentences)
                .sentenceCapitals)
        let off = UITextAutocapitalizationType.none
        #expect(
            !FieldTraits(keyboardType: .default, returnKeyType: .default, autocapitalizationType: off).sentenceCapitals)
        #expect(!FieldTraits(keyboardType: .emailAddress, returnKeyType: .default).sentenceCapitals)
    }

    // MARK: Smart quotes (ENG-3426)

    @Test func `apostrophes and quotes curl like Apple's`() {
        #expect(SmartQuotes.curl("'", after: "don") == "\u{2019}")
        #expect(SmartQuotes.curl("'", after: "") == "\u{2018}")
        #expect(SmartQuotes.curl("'", after: "say ") == "\u{2018}")
        #expect(SmartQuotes.curl("'", after: "(") == "\u{2018}")
        #expect(SmartQuotes.curl("\"", after: "") == "\u{201C}")
        #expect(SmartQuotes.curl("\"", after: "hi") == "\u{201D}")
        #expect(SmartQuotes.curl(".", after: "hi") == ".")
    }

    @Test func `the apostrophe key types a curly one unless the field says no`() {
        let (model, page) = Self.model()
        page.text = "don"
        model.tap(symbol: "'")
        #expect(page.text == "don\u{2019}")
        model.fit(to: FieldTraits(kind: .text, smartQuotes: false))
        model.tap(symbol: "'")
        #expect(page.text == "don\u{2019}'")
        model.fit(to: FieldTraits(kind: .email))
        model.tap(symbol: "'")
        #expect(page.text.hasSuffix("''"))
    }

    @Test func `smart quotes read from UIKit, and never in email, web or number fields`() {
        #expect(FieldTraits(keyboardType: .default, returnKeyType: nil, smartQuotesType: .no).smartQuotes == false)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: nil, smartQuotesType: .default).smartQuotes)
        #expect(FieldTraits(keyboardType: .default, returnKeyType: nil).smartQuotes)
        #expect(!FieldTraits(kind: .email).smartQuotes && !FieldTraits(kind: .web).smartQuotes)
        #expect(!FieldTraits(kind: .number).smartQuotes)
    }

    // MARK: Space as a trackpad (ENG-3426)

    @Test func `holding space moves the cursor and types nothing`() {
        var moves: [Int] = []
        let (model, page) = Self.model(cursor: { moves.append($0) })
        page.text = "cat"
        model.beginTrackpad()
        #expect(model.trackpad)
        model.moveCursor(by: -2)
        model.moveCursor(by: 0)
        model.moveCursor(by: 1)
        model.endTrackpad()
        #expect(moves == [-2, 1] && !model.trackpad && page.text == "cat")
    }

    @Test func `without a cursor to move, holding space stays a space`() {
        let (model, _) = Self.model()
        model.beginTrackpad()
        #expect(!model.trackpad)
        model.moveCursor(by: 3)
    }

    @Test func `the trackpad closes the popup`() {
        let (model, _) = Self.model(cursor: { _ in })
        model.hold(letter: "s")
        model.beginTrackpad()
        #expect(model.trayLetter == nil)
    }
}

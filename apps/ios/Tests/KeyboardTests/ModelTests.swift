import CoreGraphics
import MontessoriCore
import Testing

@testable import MontessoriUI

/// Drives KeyboardModel through every short run of keys, holds, strip taps, settings changes and cursor moves,
/// and checks the rules its views rely on after every step. `docs/invariants.md` lists them.
@MainActor
struct ModelTests {
    /// Text that the model types into, like the app's Pad.
    final class Page {
        var text: String
        init(_ text: String) { self.text = text }
    }

    enum Step: CaseIterable {
        case tapA, tapO, tapB, holdO, holdB, chooseFirst, chooseSecond, chooseNone, lift, pickTeam
        case shift, delete, space, layer, period, five, swap, selectFirst, selectSecond
        case stripRhymes, stripLetters, togglePhonograms, toggleCapitals, toggleOrder, moveCursor
    }

    /// The steps that change the most state, for the deeper runs.
    static let core: [Step] = [
        .tapA, .holdO, .holdB, .chooseSecond, .lift, .shift, .delete, .space, .swap, .selectFirst,
        .stripRhymes, .togglePhonograms, .moveCursor,
    ]

    static func settings() -> KeyboardSettings {
        var s = KeyboardSettings()
        s.letterSounds = false
        s.capitalsWithShift = true
        s.strip = .letters
        return s
    }

    @Test(arguments: ["", "cat", "the Cat "])
    func `every run of three steps keeps the model consistent`(start: String) {
        for a in Step.allCases {
            for b in Step.allCases {
                for c in Step.allCases { run([a, b, c], from: start) }
            }
        }
    }

    @Test(arguments: ["cat", "hi Sun "])
    func `every run of four core steps keeps the model consistent`(start: String) {
        var runs: [[Step]] = [[]]
        for _ in 0..<4 { runs = runs.flatMap { run in Self.core.map { run + [$0] } } }
        for steps in runs { run(steps, from: start) }
    }

    @Test func `holding a letter with no teams still types it`() {
        let page = Page("")
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        #expect(model.hold(letter: "b") == false)
        #expect(model.trayLetter == nil)
        #expect(model.hold(letter: "o") == true)
    }

    @Test func `a picked letter lets go when the cursor moves to another word`() {
        let page = Page("cat")
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        model.select(letterAt: 1)
        page.text = "cat dog"
        model.refresh()
        #expect(model.selectedLetter == nil)
        model.tap(letter: "x")
        #expect(page.text == "cat dogx")
    }

    @Test func `turning the word mat off lets go of the picked letter`() {
        let page = Page("cat")
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        model.select(letterAt: 0)
        model.settings.strip = .rhymes
        model.tap(letter: "b")
        #expect(page.text == "catb")
    }

    @Test func `a team picked from the popup stays one tile on the word mat`() {
        let page = Page("")
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        model.hold(letter: "s")
        model.pick(1)
        model.tap(letter: "i")
        model.tap(letter: "p")
        #expect(page.text == "ship")
        #expect(model.pieces == ["sh", "i", "p"])

        // Picking the team and typing a letter replaces the whole team.
        model.select(letterAt: 0)
        model.tap(letter: "d")
        #expect(page.text == "dip")
        #expect(model.pieces == ["d", "i", "p"])

        // A team typed over a picked letter becomes one tile there.
        model.select(letterAt: 2)
        model.hold(letter: "s")
        model.pick(1)
        #expect(page.text == "dish")
        #expect(model.pieces == ["d", "i", "sh"])

        // Deleting into a team breaks it back into letters.
        model.tapDelete()
        #expect(model.pieces == ["d", "i", "s"])
    }

    @Test func `typed letters that spell a team stay single tiles`() {
        let page = Page("")
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        for letter in "ship" { model.tap(letter: letter) }
        #expect(model.pieces == ["s", "h", "i", "p"])
    }

    // MARK: The checker

    private func run(_ steps: [Step], from start: String) {
        let page = Page(start)
        let model = KeyboardModel(settings: Self.settings(), host: .page(page))
        var pickedIn: String?
        for (index, step) in steps.enumerated() {
            let before = page.text
            let trailing = model.trailing
            let selected = model.selectedLetter
            let pieces = model.pieces
            let shifted = model.shifted
            let trayBefore = model.trayLetter
            let context = "\(start.debugDescription) then \(steps.prefix(index + 1))"
            switch step {
            case .tapA, .tapO, .tapB:
                let letter: Character = step == .tapA ? "a" : step == .tapO ? "o" : "b"
                let typed = shifted ? letter.uppercased() : String(letter)
                model.tap(letter: letter)
                if let selected, let trailing {
                    var word = pieces
                    word[selected] = typed
                    let spaces = String(repeating: " ", count: trailing.trailingSpaces)
                    let expected = String(before.dropLast(trailing.deleteCount)) + word.joined() + spaces
                    #expect(page.text == expected, "\(context)")
                } else {
                    let expected = before + typed
                    #expect(page.text == expected, "\(context)")
                }
            case .holdO, .holdB:
                let anchor = CGRect(x: 300, y: 100, width: 31, height: 46)
                let opened = model.hold(letter: step == .holdO ? "o" : "b", at: anchor)
                // A hold that opens nothing leaves an open popup as it was.
                let open = model.trayLetter != nil
                #expect(opened ? open : model.trayLetter == trayBefore, "\(context)")
                #expect(page.text == before, "\(context)")
            case .chooseFirst: model.choose(0)
            case .chooseSecond: model.choose(1)
            case .chooseNone: model.choose(nil)
            case .lift: model.liftFromTray()
            case .pickTeam: model.pick(1)
            case .shift: model.tapShift()
            case .delete: model.tapDelete()
            case .space: model.tapSpace()
            case .layer: model.toggleLayer()
            case .period: model.tap(symbol: ".")
            case .five: model.tap(symbol: "5")
            case .swap:
                if let rhyme = model.rhymes.first, let trailing {
                    model.swap(to: rhyme)
                    let capital = trailing.word.first?.isUppercase == true
                    let cased = capital ? rhyme.prefix(1).uppercased() + rhyme.dropFirst() : rhyme
                    let spaces = String(repeating: " ", count: trailing.trailingSpaces)
                    let expected = String(before.dropLast(trailing.deleteCount)) + cased + spaces
                    #expect(page.text == expected, "\(context)")
                    #expect(WordFamilies.family(of: cased) == WordFamilies.family(of: trailing.word), "\(context)")
                }
            case .selectFirst, .selectSecond:
                model.select(letterAt: step == .selectFirst ? 0 : 1)
                if model.selectedLetter != nil { pickedIn = model.trailing?.word }
            case .stripRhymes: model.settings.strip = .rhymes
            case .stripLetters: model.settings.strip = .letters
            case .togglePhonograms: model.settings.phonograms.toggle()
            case .toggleCapitals: model.settings.capitalsWithShift.toggle()
            case .toggleOrder: model.settings.order = model.settings.order == .abc ? .qwerty : .abc
            case .moveCursor:
                page.text = "the dog "
                model.refresh()
            }
            check(model, page: page, pickedIn: pickedIn, at: context)
        }
    }

    private func check(_ model: KeyboardModel, page: Page, pickedIn: String?, at context: String) {
        #expect(model.trailing == TrailingWord(before: page.text), "trailing word is stale: \(context)")
        if model.shifted { #expect(model.settings.capitalsWithShift, "shifted without capitals: \(context)") }
        if model.capsLock { #expect(model.shifted, "caps lock on with shift off: \(context)") }
        if let letter = model.trayLetter {
            #expect(model.settings.phonograms, "popup open with phonograms off: \(context)")
            #expect(model.layer == .letters, "popup open on 123: \(context)")
            #expect(!Phonograms.teams(for: letter).isEmpty, "popup open with nothing to offer: \(context)")
        }
        if let choice = model.trayChoice {
            #expect(model.trayChoices.indices.contains(choice), "choice out of range: \(context)")
        } else if model.trayLetter == nil {
            #expect(model.trayChoices.isEmpty, "\(context)")
        }
        if let index = model.selectedLetter {
            #expect(model.settings.strip == .letters, "a letter is picked with the word mat hidden: \(context)")
            #expect(index < model.pieces.count, "picked tile out of range: \(context)")
            #expect(model.trailing?.word == pickedIn, "picked letter moved to another word: \(context)")
        }
        #expect(model.pieces.joined() == (model.trailing?.word ?? ""), "tiles don't spell the word: \(context)")
        #expect(model.pieces.allSatisfy { !$0.isEmpty }, "an empty tile: \(context)")
        let rhymes = model.rhymes
        #expect(rhymes.count <= KeyboardModel.rhymeSlots, "\(context)")
        if let word = model.trailing?.word { #expect(!rhymes.contains(word.lowercased()), "\(context)") }
    }
}

extension KeyboardHost {
    @MainActor static func page(_ page: ModelTests.Page) -> KeyboardHost {
        KeyboardHost(
            insert: { page.text += $0 },
            deleteBackward: { if !page.text.isEmpty { page.text.removeLast() } },
            textBeforeCursor: { page.text }
        )
    }
}

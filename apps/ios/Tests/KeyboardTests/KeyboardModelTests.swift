import MontessoriCore
import Testing

@testable import MontessoriUI

/// Property tests for the keyboard's state, over random runs of key presses. Each guards a bug that shipped once:
/// - #15 ("keep the popup to tap"): lifting a finger away from every popup choice must leave the popup open to tap
///   one, and any other key must close it.
/// - #15 ("hide the shift tile when capitals are off"): with capitals off nothing may type a capital or leave shift
///   on, even when capitals are turned off while shift is lit.
@MainActor
struct KeyboardModelTests {
    /// The text the model types into.
    final class Page {
        var text = ""
    }

    enum Step: CaseIterable {
        case letter, hold, choose, lift, pick, shift, delete, space, returnKey, layer, symbol, capitals
    }

    static func model(_ random: inout Seeded) -> (KeyboardModel, Page) {
        let page = Page()
        var settings = KeyboardSettings()
        settings.order = KeyOrder.allCases.randomElement(using: &random)!
        settings.capitalsWithShift = Bool.random(using: &random)
        settings.phonograms = true
        settings.letterSounds = false
        let host = KeyboardHost(
            insert: { page.text += $0 },
            deleteBackward: { if !page.text.isEmpty { page.text.removeLast() } },
            textBeforeCursor: { page.text },
            canSpeak: false
        )
        return (KeyboardModel(settings: settings, host: host), page)
    }

    @Test func `the popup stays open after a lift away and closes on any other key`() {
        forAll { random, seed in
            let (model, _) = Self.model(&random)
            let letters = model.settings.order.rows.flatMap { $0 }
            for _ in 0..<Int.random(in: 1...30, using: &random) {
                let step = Step.allCases.randomElement(using: &random)!
                let wasOpen = model.trayLetter
                let choiceBefore = model.trayChoice
                switch step {
                case .letter: model.tap(letter: letters.randomElement(using: &random)!)
                case .hold: model.hold(letter: letters.randomElement(using: &random)!)
                case .choose: model.choose(Bool.random(using: &random) ? nil : Int.random(in: -1...4, using: &random))
                case .lift: model.liftFromTray()
                case .pick: model.pick(Int.random(in: -1...4, using: &random))
                case .shift: model.tapShift()
                case .delete: model.tapDelete()
                case .space: model.tapSpace()
                case .returnKey: model.tapReturn()
                case .layer: model.toggleLayer()
                case .symbol: model.tap(symbol: ["1", "0", ".", "?"].randomElement(using: &random)!)
                case .capitals: model.settings.capitalsWithShift.toggle()
                }
                switch step {
                case .hold, .choose, .capitals:
                    break
                case .lift:
                    if wasOpen != nil && choiceBefore == nil {
                        #expect(model.trayLetter == wasOpen, "seed \(seed): lifting away closed the popup")
                    }
                    if choiceBefore != nil { #expect(model.trayLetter == nil, "seed \(seed)") }
                default:
                    #expect(model.trayLetter == nil, "seed \(seed): \(step) left the popup open")
                }
                // The popup only opens over letters, and its choice is always one of its own.
                if model.trayLetter != nil { #expect(model.layer == .letters, "seed \(seed)") }
                if let choice = model.trayChoice {
                    #expect(model.trayChoices.indices.contains(choice), "seed \(seed)")
                }
            }
        }
    }

    /// VoiceOver and Voice Control can't tap shift twice in time, so they lock capitals with an action.
    @Test func `caps lock in one step holds until shift, and needs capitals on`() {
        var random = Seeded(seed: 1)
        let (model, page) = Self.model(&random)
        model.settings.capitalsWithShift = false
        model.lockCapitals()
        #expect(!model.capsLock && !model.shifted)
        model.settings.capitalsWithShift = true
        model.lockCapitals()
        model.tap(letter: "a")
        model.tap(letter: "b")
        #expect(model.capsLock && page.text == "AB")
        model.tapShift()
        model.tap(letter: "c")
        #expect(!model.capsLock && page.text == "ABc")
    }

    @Test func `without capitals shift never lights and nothing types a capital`() {
        forAll { random, seed in
            let (model, page) = Self.model(&random)
            let letters = model.settings.order.rows.flatMap { $0 }
            for _ in 0..<Int.random(in: 1...30, using: &random) {
                switch Int.random(in: 0..<4, using: &random) {
                case 0: model.tapShift()
                case 1: model.settings.capitalsWithShift.toggle()
                case 2: model.toggleLayer()
                default:
                    if model.layer == .numbers { model.toggleLayer() }
                    let capitals = model.settings.capitalsWithShift
                    model.tap(letter: letters.randomElement(using: &random)!)
                    if !capitals {
                        #expect(page.text.last?.isLowercase == true, "seed \(seed): typed \(page.text.last!)")
                    }
                }
                if !model.settings.capitalsWithShift {
                    #expect(!model.shifted, "seed \(seed): shift lit without capitals")
                }
            }
        }
    }
}

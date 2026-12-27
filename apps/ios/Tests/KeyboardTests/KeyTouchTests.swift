import MontessoriCore
import Testing
import UIKit

@testable import MontessoriUI

/// A key must hear of its finger the moment it lands, and click then, not when the finger lifts.
@MainActor
struct KeyTouchTests {
    /// What a recognizer told its key, in order.
    final class Log {
        var events: [String] = []
    }

    static func recognizer(_ log: Log) -> KeyTouchRecognizer {
        let recognizer = KeyTouchRecognizer()
        recognizer.onDown = { log.events.append("down") }
        recognizer.onUp = { log.events.append("up") }
        recognizer.onCancel = { log.events.append("cancel") }
        return recognizer
    }

    @Test func `a finger landing presses the key at once and lifting it ends the press`() {
        let log = Log()
        let recognizer = Self.recognizer(log)
        let finger = UITouch()
        recognizer.touchesBegan([finger], with: UIEvent())
        #expect(log.events == ["down"])
        recognizer.touchesEnded([finger], with: UIEvent())
        #expect(log.events == ["down", "up"])
        recognizer.reset()
        #expect(log.events == ["down", "up"])
    }

    @Test func `another finger's lift doesn't end the press`() {
        let log = Log()
        let recognizer = Self.recognizer(log)
        recognizer.touchesBegan([UITouch()], with: UIEvent())
        recognizer.touchesEnded([UITouch()], with: UIEvent())
        #expect(log.events == ["down"])
    }

    @Test func `a touch taken away cancels the press, once`() {
        let log = Log()
        let recognizer = Self.recognizer(log)
        let finger = UITouch()
        recognizer.touchesBegan([finger], with: UIEvent())
        recognizer.touchesCancelled([finger], with: UIEvent())
        recognizer.reset()
        #expect(log.events == ["down", "cancel"])

        // Taken without a word, too.
        recognizer.touchesBegan([UITouch()], with: UIEvent())
        recognizer.reset()
        #expect(log.events == ["down", "cancel", "down", "cancel"])
    }

    @Test func `a key clicks as the finger lands, and typing it adds no second click`() {
        var events: [String] = []
        let host = KeyboardHost(
            insert: { events.append($0) }, deleteBackward: { events.append("delete") }, textBeforeCursor: { "" },
            click: { events.append("click") }, canSpeak: false)
        let model = KeyboardModel(settings: KeyboardSettings(), host: host)
        model.host.click()
        model.afterKeyDown { model.tap(letter: "a") }
        #expect(events == ["click", "a"])

        // Held, delete clicks for every letter it takes.
        events = []
        model.host.click()
        model.afterKeyDown { model.tapDelete() }
        model.tapDelete()
        #expect(events == ["click", "delete", "click", "delete"])

        // VoiceOver types without a finger on the key.
        events = []
        model.tapSpace()
        #expect(events == ["click", " "])
    }

    @Test func `sliding uses the current letter frames and never crosses into a function key`() {
        let letters = LetterMap()
        let a = UUID()
        let b = UUID()
        let first = LetterTarget()
        let second = LetterTarget()
        let left = CGRect(x: 0, y: 0, width: 30, height: 40)
        let right = left.offsetBy(dx: 36, dy: 0)
        letters.update(a, geometry: LetterFrame(letter: "a", rect: left), target: first)
        letters.update(b, geometry: LetterFrame(letter: "b", rect: right), target: second)
        #expect(letters.letter(at: CGPoint(x: 10, y: 20))?.letter == "a")
        #expect(letters.letter(at: CGPoint(x: 33, y: 20)) == nil)
        #expect(letters.letter(at: CGPoint(x: 38, y: 20)) == nil)
        #expect(letters.letter(at: CGPoint(x: 42, y: 20))?.target === second)
        letters.update(b, geometry: LetterFrame(letter: nil, rect: right), target: second)
        #expect(letters.letter(at: CGPoint(x: 42, y: 20)) == nil)
        letters.remove(a)
        #expect(letters.letter(at: .zero) == nil)
    }
}

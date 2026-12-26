import Foundation
import Testing

@testable import MontessoriUI

/// #15 ("never leave a key stuck down"): a touch the system cancelled left the key down. Whatever happens to a touch,
/// a lifted or cancelled press is never left down, a cancelled press never types, and a press types at most once.
struct KeyPressTests {
    enum Event: CaseIterable { case begin, hold, end, cancel }

    @Test func `a key finished early types once, and not again when its finger lifts or moves`() {
        var press = KeyPress()
        _ = press.begin()
        let early = press.finishEarly(repeats: false)
        #expect(early == .tap && press.down)
        // The finger is still down: a wobble must not start a new press.
        let again = press.begin()
        #expect(!again)
        let lift = press.end(repeats: false)
        #expect(lift == .none && !press.down)
        let next = press.begin()
        #expect(next)
    }

    @Test func `finishing early leaves an open popup held and stops a repeating delete`() {
        var letter = KeyPress()
        _ = letter.begin()
        letter.hold()
        let early = letter.finishEarly(repeats: false)
        let lift = letter.end(repeats: false)
        #expect(early == .none && lift == .lift)

        var delete = KeyPress()
        _ = delete.begin()
        delete.hold()
        let stopped = delete.finishEarly(repeats: true)
        #expect(stopped == .none && !delete.active && !delete.held)
    }

    @Test func `a cancel after finishing early frees the key`() {
        var press = KeyPress()
        _ = press.begin()
        _ = press.finishEarly(repeats: false)
        press.cancel()
        #expect(!press.down)
    }

    @MainActor
    @Test func `a key going down finishes the one before it, once`() {
        let turn = KeyTurn()
        let (c, a, layer) = (UUID(), UUID(), UUID())
        var typed = ""
        turn.take(c) { typed += "c" }
        turn.take(a) { typed += "a" }
        #expect(typed == "c")
        // The first key's late lift must not take the turn from the second.
        turn.leave(c)
        turn.take(layer, finish: nil)
        #expect(typed == "ca")
        // 123 waits for its own lift.
        turn.take(c) { typed += "c" }
        #expect(typed == "ca")
        turn.leave(c)
        turn.take(a) { typed += "a" }
        #expect(typed == "ca")
    }

    @Test func `the cursor counts from where the finger was when space lit`() {
        var slide = CursorSlide(at: 100)
        var steps = [slide.move(to: 160, held: false)]
        slide.hold()
        for x in [161, 180, 159] as [CGFloat] { steps.append(slide.move(to: x, held: true)) }
        #expect(steps == [0, 0, 2, -2])
    }

    @Test func `the popout never crosses the keyboard's edges`() {
        // An iPad's top left key: 68 by 60pt, 7pt in and 52pt down.
        let key = CGSize(width: 68, height: 60)
        let keyboard = CGRect(x: -7, y: -52, width: 820, height: 341)
        let corner = LiftedTilePlace.frame(key: key, keyboard: keyboard)
        #expect(keyboard.contains(corner) && corner.minY == -52 && corner.minX == -7)
        let right = LiftedTilePlace.frame(key: key, keyboard: CGRect(x: -745, y: -52, width: 820, height: 341))
        #expect(right.maxX == 75)
        // With room all round it sits centered, just above the key.
        let middle = LiftedTilePlace.frame(key: key, keyboard: CGRect(x: -300, y: -200, width: 820, height: 341))
        #expect(near(middle.midX, 34) && near(middle.maxY, -6))
    }

    @Test func `no run of touches leaves a key down or types twice`() {
        forAll(500) { random, seed in
            let repeats = Bool.random(using: &random)
            var press = KeyPress()
            var pressing = false
            var cancelledThisPress = false
            var heldThisPress = false
            var releasesThisPress = 0
            for _ in 0..<Int.random(in: 1...40, using: &random) {
                switch Event.allCases.randomElement(using: &random)! {
                case .begin:
                    let began = press.begin()
                    #expect(began == !pressing, "seed \(seed)")
                    if began {
                        pressing = true
                        cancelledThisPress = false
                        heldThisPress = false
                        releasesThisPress = 0
                    }
                case .hold:
                    press.hold()
                    if pressing { heldThisPress = true }
                    #expect(press.held == pressing, "seed \(seed)")
                case .end:
                    let release = press.end(repeats: repeats)
                    if release != .none { releasesThisPress += 1 }
                    #expect(releasesThisPress <= 1, "seed \(seed): a press typed twice")
                    if !pressing || cancelledThisPress || repeats {
                        // Nothing down, a cancelled touch, or a repeating key that typed as it went down.
                        #expect(release == .none, "seed \(seed)")
                    } else {
                        #expect(release == (heldThisPress ? .lift : .tap), "seed \(seed)")
                    }
                    pressing = false
                    #expect(!press.active && !press.held, "seed \(seed): stuck down after lifting")
                case .cancel:
                    press.cancel()
                    if pressing { cancelledThisPress = true }
                    pressing = false
                    #expect(!press.active && !press.held, "seed \(seed): stuck down after a cancel")
                }
            }
        }
    }
}

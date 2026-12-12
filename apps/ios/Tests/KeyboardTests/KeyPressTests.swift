import Testing

@testable import MontessoriUI

/// #15 ("never leave a key stuck down"): a touch the system cancelled left the key down. Whatever happens to a touch,
/// a lifted or cancelled press is never left down, a cancelled press never types, and a press types at most once.
struct KeyPressTests {
    enum Event: CaseIterable { case begin, hold, end, cancel }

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

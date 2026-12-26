import CoreGraphics
import MontessoriCore
import Testing

@testable import MontessoriUI

/// A pressed key's lifted copy stays whole: a keyboard can't draw outside its own frame, so a copy that reaches past
/// it is cut off. It was, over the top row on iPad and with the strip off, and at the ends of a row of wide tiles.
struct LiftLayoutTests {
    /// The top and sides of the first row, for each strip height, inset and tile height the keyboard uses:
    /// iPhone, iPhone compact, iPad, and iPhone and iPad with the strip off.
    static let rows: [(top: Double, tile: Double)] = [(47, 43), (47, 33), (52, 60), (5, 43), (8, 60)]

    @Test(arguments: KeyOrder.allCases)
    func `the lifted copy never leaves the keyboard`(order: KeyOrder) {
        for (top, tile) in Self.rows {
            for width in stride(from: 320.0, through: 1400.0, by: 10) {
                for (index, row) in KeyboardRows.letters(order: order, capitals: true).enumerated() {
                    for span in RowLayout.spans(for: row, width: width - 14) {
                        let key = CGRect(
                            x: 7 + span.x, y: top + Double(index) * (tile + 9), width: span.width, height: tile)
                        let lift = LiftLayout.frame(over: key, keyboardWidth: width)
                        #expect(lift.minX >= 0 && lift.maxX <= width + 0.001 && lift.minY >= 0)
                        #expect(lift.height == key.height)
                    }
                }
            }
        }
    }

    @Test func `with room, the copy sits centered just above the key`() {
        let key = CGRect(x: 100, y: 100, width: 34, height: 43)
        let lift = LiftLayout.frame(over: key, keyboardWidth: 402)
        #expect(abs(lift.midX - key.midX) < 0.001)
        #expect(abs(lift.maxY - (key.minY - 4.3)) < 0.001)
    }
}

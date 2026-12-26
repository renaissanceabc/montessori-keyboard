import CoreGraphics
import MontessoriCore
import Testing

@testable import MontessoriUI

/// The phonogram popup's promises (PhonogramPopup.swift), for every letter with teams, at every point of width from
/// the narrowest iPhone to the widest iPad. `Proofs/layout.py` proves the same over every real width with Z3.
struct PopupLayoutTests {
    /// KeyboardView pads the rows 3pt inside a tray inset 4pt from each side.
    static let side: Double = 7
    static let tolerance: CGFloat = 0.001

    /// Every letter tile's frame in the keyboard's coordinate space, from the rows `KeyboardView` draws.
    static func tiles(_ order: KeyOrder, width: Double) -> [Character: CGRect] {
        var tiles: [Character: CGRect] = [:]
        for (index, row) in KeyboardRows.letters(order: order, capitals: true).enumerated() {
            let spans = RowLayout.spans(for: row, width: width - 2 * side)
            for (key, span) in zip(row, spans) {
                guard case .letter(let letter) = key.slot else { continue }
                let y = 44 + CGFloat(index) * 57
                tiles[letter] = CGRect(x: side + span.x, y: y, width: span.width, height: 46)
            }
        }
        return tiles
    }

    /// At iPhone's size and at iPad's, where the popup grows with the keys.
    @Test(arguments: KeyOrder.allCases, [1, 60.0 / 46])
    func `the held letter's chip is the one under the finger`(order: KeyOrder, scale: Double) {
        for width in stride(from: 320.0, through: 1400.0, by: 1) {
            for (letter, tile) in Self.tiles(order, width: width) {
                let count = Phonograms.teams(for: letter).count + 1
                guard count > 1 else { continue }
                let layout = PopupLayout(anchor: tile, count: count, width: CGFloat(width), scale: scale)
                #expect(layout.chips.count == count)
                #expect(layout.frame.minX >= PopupLayout.margin - Self.tolerance)
                #expect(layout.frame.maxX <= CGFloat(width) - PopupLayout.margin + Self.tolerance)
                #expect(layout.frame.minY >= 0)
                // Each choice has its own slot, inside the popup.
                let slots = Set(layout.chips.map { $0.minX })
                #expect(slots.count == count)
                #expect(layout.chips.allSatisfy { layout.frame.insetBy(dx: -0.01, dy: -0.01).contains($0) })
                // A finger that wobbles on the held key keeps the letter itself.
                let finger = CGPoint(x: tile.midX, y: tile.midY)
                if layout.choice(at: finger, anchor: tile) != 0 {
                    Issue.record("\(order) at \(width)pt: holding \(letter) and wobbling picks another choice")
                }
                let reach = (layout.chips[0].width + PopupLayout.gap) / 2 + 0.01
                #expect(abs(layout.chips[0].midX - tile.midX) <= reach)
            }
        }
    }
}

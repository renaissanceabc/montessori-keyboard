import CoreGraphics
import MontessoriCore
import Testing

@testable import MontessoriUI

/// The layout promises in Keys.swift and PhonogramPopup.swift, checked at every half point from the narrowest
/// iPhone to the widest iPad. `Proofs/layout.py` proves the same claims over every real width with Z3.
struct LayoutTests {
    static let widths = stride(from: 320.0, through: 1400.0, by: 0.5).map { CGFloat($0) }
    /// KeyboardView pads the rows 3pt inside a tray inset 4pt from each side.
    static let side: CGFloat = 7
    static let spacing: CGFloat = 6
    static let tolerance: CGFloat = 0.001

    typealias Frame = (x: CGFloat, width: CGFloat)

    static func row(_ weights: [CGFloat], fills: [Bool], spans: [Bool]? = nil, width: CGFloat) -> [Frame] {
        KeyRow.frames(
            weights: weights, fills: fills, spans: spans ?? weights.map { _ in false },
            width: width - 2 * side, spacing: spacing)
    }

    /// The last letter row: shift (or bare tray), the letters, delete.
    static func lastLetterRow(_ order: KeyOrder, width: CGFloat) -> [Frame] {
        let fw = KeyboardView.functionWeight(for: order)
        let n = order.rows[2].count
        let weights = [fw] + Array(repeating: 1, count: n) + [fw]
        return row(weights, fills: [true] + Array(repeating: false, count: n) + [true], width: width)
    }

    /// Every letter tile's frame in the keyboard's coordinate space, as KeyboardView lays them out.
    static func tiles(_ order: KeyOrder, width: CGFloat) -> [Character: CGRect] {
        var tiles: [Character: CGRect] = [:]
        for (index, letters) in order.rows.enumerated() {
            let frames =
                index == 2
                ? Array(lastLetterRow(order, width: width).dropFirst().dropLast())
                : row(letters.map { _ in 1 }, fills: letters.map { _ in false }, width: width)
            for (letter, frame) in zip(letters, frames) {
                let y = 44 + CGFloat(index) * 57
                tiles[letter] = CGRect(x: side + frame.x, y: y, width: frame.width, height: 46)
            }
        }
        return tiles
    }

    @Test(arguments: KeyOrder.allCases)
    func `a tile is the same width in every row`(order: KeyOrder) {
        for width in Self.widths {
            let tiles = Self.tiles(order, width: width)
            let first = tiles["a"]?.width ?? 0
            #expect(first > 20)
            for (letter, tile) in tiles where abs(tile.width - first) > Self.tolerance {
                Issue.record("\(order) at \(width)pt: \(letter) is \(tile.width) wide, a is \(first)")
            }
        }
    }

    @Test(arguments: KeyOrder.allCases)
    func `delete stays put when the layer changes, and the last row meets both edges`(order: KeyOrder) {
        let fw = KeyboardView.functionWeight(for: order)
        let n = CGFloat(order.rows[2].count)
        for width in Self.widths {
            let letters = Self.lastLetterRow(order, width: width)
            let numbers = Self.row([fw, n, fw], fills: [true, false, true], spans: [false, true, false], width: width)
            #expect(abs(letters[letters.count - 1].x - numbers[2].x) < Self.tolerance)
            #expect(abs(letters[letters.count - 1].width - numbers[2].width) < Self.tolerance)
            #expect(abs(letters[0].x) < Self.tolerance)
            let end = letters[letters.count - 1]
            #expect(abs(end.x + end.width - (width - 2 * Self.side)) < Self.tolerance)
        }
    }

    @Test(arguments: [false, true])
    func `the bottom row meets both edges`(globe: Bool) {
        let weights: [CGFloat] = globe ? [1.5, 1.2, 4.6, 2] : [2.3, 5, 2.3]
        for width in Self.widths {
            let keys = Self.row(weights, fills: weights.map { _ in true }, width: width)
            #expect(abs(keys[0].x) < Self.tolerance)
            let end = keys[keys.count - 1]
            #expect(abs(end.x + end.width - (width - 2 * Self.side)) < Self.tolerance)
        }
    }

    @Test(arguments: KeyOrder.allCases)
    func `the held letter's chip is the one under the finger`(order: KeyOrder) {
        for width in stride(from: 320.0, through: 1400.0, by: 1).map({ CGFloat($0) }) {
            for (letter, tile) in Self.tiles(order, width: width) {
                let count = Phonograms.teams(for: letter).count + 1
                guard count > 1 else { continue }
                let layout = PopupLayout(anchor: tile, count: count, width: width)
                #expect(layout.chips.count == count)
                #expect(layout.frame.minX >= PopupLayout.margin - Self.tolerance)
                #expect(layout.frame.maxX <= width - PopupLayout.margin + Self.tolerance)
                #expect(layout.frame.minY >= 0)
                // Each choice has its own slot, inside the popup.
                #expect(Set(layout.chips.map(\.minX)).count == count)
                #expect(layout.chips.allSatisfy { layout.frame.contains($0) })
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

import CoreText
import Foundation
import MontessoriCore
import Testing
import UIKit

@testable import MontessoriUI

/// Cursive on the tiles (`TileFont.cursivePlacement`, `CursiveLetters`): every letter and letter team is drawn
/// whole, and centered by its ink. Playwrite's lead-ins and loops reach past a letter's advance, and SwiftUI clips
/// a Text's ink to its bounds, so f, j, l and p lost their left sides on the tiles (ENG-3302).
@MainActor
struct CursivePlacementTests {
    /// Everything a tile, the strip or the popup draws in cursive.
    static let texts: [String] = {
        let letters = "abcdefghijklmnopqrstuvwxyz"
        let teams = letters.flatMap { Phonograms.teams(for: $0) }
        return letters.map(String.init) + letters.uppercased().map(String.init) + teams + ["bat", "cat", "ship"]
    }()

    static let sizes: [CGFloat] = [14, 26, 26 * 1.42, 34]

    init() {
        // The test bundle doesn't carry the fonts; load the one the app ships from the source tree.
        guard UIFont(name: TileFont.cursive, size: 12) == nil else { return }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Shared/Fonts/PlaywriteUSTrad.ttf")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    private func line(_ text: String, size: CGFloat) throws -> CTLine {
        let font = try #require(UIFont(name: TileFont.cursive, size: size * TileFont.cursiveScale))
        return CTLineCreateWithAttributedString(
            NSAttributedString(
                string: TileFont.cursiveRoom + text + TileFont.cursiveRoom, attributes: [.font: font]))
    }

    @Test
    func `every cursive letter and team is drawn whole inside its room`() throws {
        for size in Self.sizes {
            for text in Self.texts {
                let line = try line(text, size: size)
                let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                let ink = CTLineGetImageBounds(line, nil)
                #expect(ink.minX >= 0, "\(text) at \(size)pt reaches \(-ink.minX)pt past its left edge")
                #expect(ink.maxX <= advance, "\(text) at \(size)pt reaches \(ink.maxX - advance)pt past its right edge")
            }
        }
    }

    @Test
    func `cursive is centered by its ink`() throws {
        for size in Self.sizes {
            for text in Self.texts {
                let line = try line(text, size: size)
                let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                let ink = CTLineGetImageBounds(line, nil)
                let placement = TileFont.cursivePlacement(for: text, size: size)
                #expect(abs(ink.midX + placement.offset.width - advance / 2) < 0.01, "\(text) at \(size)pt")
            }
        }
    }

    @Test
    func `every cursive letter shares one baseline`() {
        let offsets = Set(Self.texts.map { TileFont.cursivePlacement(for: $0, size: 26).offset.height })
        #expect(offsets.count == 1)
    }
}

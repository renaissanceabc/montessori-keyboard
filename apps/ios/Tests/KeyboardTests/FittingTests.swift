import CoreText
import Foundation
import Testing
import UIKit

@testable import MontessoriCore
@testable import MontessoriUI

/// Words and teams on the keyboard fit where they're drawn. The longest rhymes were cut off on the open iPhone Duo,
/// whose strip covers only the left half, and all-capital teams spilled past their popup chips.
@MainActor
struct FittingTests {
    init() {
        // The test bundle doesn't carry the fonts; load the ones the app ships from the source tree.
        let fonts = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Shared/Fonts")
        for file in ["AlloLearner-Bold.otf", "PlaywriteUSTrad.ttf"] {
            CTFontManagerRegisterFontsForURL(fonts.appendingPathComponent(file) as CFURL, .process, nil)
        }
    }

    private func width(_ text: String, size: CGFloat, cursive: Bool) throws -> CGFloat {
        let name = cursive ? TileFont.cursive : TileFont.bold
        let font = try #require(UIFont(name: name, size: cursive ? size * TileFont.cursiveScale : size))
        let runs = cursive ? [text] : text.map(String.init)
        return runs.reduce(0) { $0 + ($1 as NSString).size(withAttributes: [.font: font]).width }
    }

    static let rhymes = Set(WordFamilies.all.values.joined())

    @Test(arguments: [false, true])
    func `every rhyme fits its slot on the open Duo, and is full size on any iPhone`(cursive: Bool) throws {
        // The open Duo's half in portrait (669pt), then the narrowest iPhone.
        let duo = StripView.rhymeWidth(strip: 669 * 0.36 - 6)
        let phone = StripView.rhymeWidth(strip: 320)
        for word in Self.rhymes {
            let size = TileFont.fitting(word, size: 21, cursive: cursive, width: duo)
            #expect(try width(word, size: size, cursive: cursive) <= duo + 0.5, "\(word)")
            #expect(size >= 16, "\(word) is drawn at \(size)pt")
            #expect(TileFont.fitting(word, size: 21, cursive: cursive, width: phone) == 21, "\(word)")
        }
    }

    @Test(arguments: [false, true])
    func `every team fits its popup chip, in any capitals`(cursive: Bool) throws {
        let room = PopupLayout.chip.width - 2
        for letter in "abcdefghijklmnopqrstuvwxyz" {
            let capital = Character(letter.uppercased())
            let teams =
                Phonograms.teams(for: letter) + Phonograms.teams(for: capital)
                + Phonograms.teams(for: capital, allCapitals: true)
            for team in teams {
                let size = TileFont.fitting(team, size: 20, cursive: cursive, width: room)
                #expect(try width(team, size: size, cursive: cursive) <= room + 0.5, "\(team)")
                #expect(size >= 13, "\(team) is drawn at \(size)pt")
            }
        }
    }
}

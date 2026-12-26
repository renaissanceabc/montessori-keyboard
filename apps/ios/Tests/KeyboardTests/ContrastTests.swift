import SwiftUI
import Testing
import UIKit

@testable import MontessoriUI

/// The App Store listing declares Sufficient Contrast. Tile letters are large and bold, so the everyday looks need
/// 3:1; the ones for Increase Contrast promise 7:1 and a line around every key that stands out at 3:1.
@MainActor
struct ContrastTests {
    static func luminance(_ color: Color) -> Double {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let parts = [r, g, b].map { part in
            let c = Double(part)
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }

    static func ratio(_ a: Color, _ b: Color) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test func `letters stand out on every tile in the everyday looks`() {
        for palette in [Palette.maple, .walnut] {
            for ink in [palette.vowel, palette.consonant, palette.ink] {
                for face in [palette.tileTop, palette.tileBottom, palette.chipTop, palette.systemBand] {
                    #expect(Self.ratio(ink, face) >= 3)
                }
            }
        }
    }

    @Test func `Increase Contrast takes letters past 7 to 1 and outlines the keys`() throws {
        for palette in [Palette.mapleContrast, .walnutContrast] {
            for ink in [palette.vowel, palette.consonant, palette.ink] {
                for face in [palette.tileTop, palette.tileBottom, palette.chipTop] {
                    #expect(Self.ratio(ink, face) >= 7)
                }
                // Lit under a finger, and the letters the strip draws straight on iOS's gray panel.
                #expect(Self.ratio(ink, palette.tilePressed) >= 4.5)
                #expect(Self.ratio(ink, palette.systemBand) >= 4.5)
            }
            let outline = try #require(palette.outline)
            #expect(Self.ratio(outline, palette.systemBand) >= 3)
            for text in [palette.muted, palette.ink2] { #expect(Self.ratio(text, palette.card) >= 7) }
            for part in [palette.switchOff, palette.chevron, palette.line] {
                #expect(Self.ratio(part, palette.card) >= 3)
            }
        }
    }

    @Test func `the look follows the scheme and the contrast setting`() {
        #expect(Palette.for(.light).outline == nil && Palette.for(.dark).outline == nil)
        #expect(Palette.for(.light, contrast: .increased).outline == Palette.mapleContrast.outline)
        #expect(Palette.for(.dark, contrast: .increased).outline == Palette.walnutContrast.outline)
    }

    @Test func `the green of a number's units stands out on the panel like the letters do`() {
        for palette in [Palette.maple, .walnut] { #expect(Self.ratio(palette.units, palette.systemBand) >= 3) }
        for palette in [Palette.mapleContrast, .walnutContrast] {
            #expect(Self.ratio(palette.units, palette.systemBand) >= 7)
        }
    }
}

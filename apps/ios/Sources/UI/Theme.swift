import MontessoriCore
import SwiftUI

extension Color {
    /// A color from 0xRRGGBB, as the design canvas writes them.
    public init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// The two woods: maple in light mode, walnut in dark. Every color the keyboard and the app use comes from here.
public struct Palette: Sendable {
    /// Stands in for the iOS keyboard panel the keys sit on where iOS doesn't draw it: the app's previews and Pad.
    public private(set) var systemBand: Color
    var panelTint: Color { .black.opacity(0.02) }
    public private(set) var tileTop: Color
    public private(set) var tileBottom: Color
    public private(set) var tileEdge: Color
    public private(set) var tileHighlight: Color
    public private(set) var tilePressed: Color
    public private(set) var keyTop: Color
    public private(set) var keyBottom: Color
    public private(set) var keyEdge: Color
    public private(set) var keyInk: Color
    public private(set) var hint: Color
    public private(set) var vowel: Color
    public private(set) var consonant: Color
    /// The green of a number's units, beside the vowels' blue for its tens and the consonants' red for its hundreds.
    public private(set) var units: Color
    public private(set) var shadow: Color
    /// The lifted tile's shadow, and the phonogram popup's tray and shadow.
    public private(set) var liftShadow: Color
    public private(set) var popup: Color
    public private(set) var popupShadow: Color
    /// The line under the strip, and the strip's chips: flat paper on a 1pt edge in maple, small tiles in walnut.
    public private(set) var stripLine: Color
    public private(set) var chipTop: Color
    public private(set) var chipBottom: Color
    public private(set) var chipDepth: CGFloat

    /// A line around every tile, key and chip, only in the high-contrast looks.
    public private(set) var outline: Color?

    /// App surfaces.
    public private(set) var page: Color
    public private(set) var card: Color
    public private(set) var ink: Color
    public private(set) var ink2: Color
    public private(set) var muted: Color
    public private(set) var line: Color
    /// Lines between rows in a group.
    public private(set) var separator: Color
    /// Setup pages, the gate, and labels on primary buttons.
    public private(set) var paper: Color
    /// Text boxes and mock rows.
    public private(set) var field: Color
    public private(set) var chevron: Color
    public private(set) var switchOff: Color
    public private(set) var segmentTrack: Color
    public private(set) var segmentSelected: Color
    /// Step dots and the gate's empty boxes.
    public private(set) var dot: Color
    /// The welcome screen's icon squares and their line icons.
    public private(set) var iconBackground: Color
    public private(set) var icon: Color
    public private(set) var success: Color
    public private(set) var successInk: Color
    public private(set) var successBackground: Color

    public static let maple = Palette(
        systemBand: Color(hex: 0xD2D4DA),
        tileTop: Color(hex: 0xF8E7C9),
        tileBottom: Color(hex: 0xF0D8B0),
        tileEdge: Color(hex: 0xCDAA78),
        tileHighlight: .white.opacity(0.7),
        tilePressed: Color(hex: 0xFFF7E8),
        keyTop: Color(hex: 0xEDCFA3),
        keyBottom: Color(hex: 0xE2BD88),
        keyEdge: Color(hex: 0xBF9862),
        keyInk: Color(hex: 0x3A2C1E),
        hint: Color(hex: 0x7A6650),
        vowel: Color(hex: 0x1650B0),
        consonant: Color(hex: 0xB3141A),
        units: Color(hex: 0x1F6B35),
        shadow: Color(hex: 0x543412, opacity: 0.22),
        liftShadow: Color(hex: 0x543412, opacity: 0.28),
        popup: Color(hex: 0xD9BF93),
        popupShadow: Color(hex: 0x3C240A, opacity: 0.28),
        stripLine: Color(hex: 0x785428, opacity: 0.14),
        chipTop: Color(hex: 0xFBF1DF),
        chipBottom: Color(hex: 0xFBF1DF),
        chipDepth: 1,
        page: Color(hex: 0xF6F1E7),
        card: Color(hex: 0xFFFDF8),
        ink: Color(hex: 0x2B2118),
        ink2: Color(hex: 0x4A3C2E),
        muted: Color(hex: 0x6B5B49),
        line: Color(hex: 0x2B2118, opacity: 0.1),
        separator: Color(hex: 0x2B2118, opacity: 0.08),
        paper: Color(hex: 0xFBF8F2),
        field: .white,
        chevron: Color(hex: 0xB8A68C),
        switchOff: Color(hex: 0xD9D0C2),
        segmentTrack: Color(hex: 0xEFE6D6),
        segmentSelected: .white,
        dot: Color(hex: 0xD9CBB3),
        iconBackground: Color(hex: 0xF3E6CF),
        icon: Color(hex: 0x6B4E2A),
        success: Color(hex: 0x2E8A4A),
        successInk: Color(hex: 0x22562F),
        successBackground: Color(hex: 0xE3EFE3)
    )

    public static let walnut = Palette(
        systemBand: Color(hex: 0x202020),
        tileTop: Color(hex: 0x6E4C34),
        tileBottom: Color(hex: 0x5C3F2B),
        tileEdge: Color(hex: 0x36241A),
        tileHighlight: Color(hex: 0xFFEBD2, opacity: 0.14),
        tilePressed: Color(hex: 0x8A6648),
        keyTop: Color(hex: 0x4C3526),
        keyBottom: Color(hex: 0x402C1F),
        keyEdge: Color(hex: 0x24170F),
        keyInk: Color(hex: 0xEADFCB),
        hint: Color(hex: 0xA8957C),
        vowel: Color(hex: 0x86BEFF),
        consonant: Color(hex: 0xFF8F80),
        units: Color(hex: 0x7FD197),
        shadow: .black.opacity(0.45),
        liftShadow: .black.opacity(0.5),
        popup: Color(hex: 0x1E140E),
        popupShadow: .black.opacity(0.55),
        stripLine: Color(hex: 0xF1E6D4, opacity: 0.14),
        chipTop: Color(hex: 0x6E4C34),
        chipBottom: Color(hex: 0x5C3F2B),
        chipDepth: 2,
        page: Color(hex: 0x14100C),
        card: Color(hex: 0x221A13),
        ink: Color(hex: 0xF1E6D4),
        ink2: Color(hex: 0xD9CBB4),
        muted: Color(hex: 0xB8A88F),
        line: Color(hex: 0xF1E6D4, opacity: 0.1),
        separator: Color(hex: 0xF1E6D4, opacity: 0.08),
        paper: Color(hex: 0x17110C),
        field: Color(hex: 0x221A13),
        chevron: Color(hex: 0x7A6A57),
        switchOff: Color(hex: 0x4A3F35),
        segmentTrack: Color(hex: 0x2E241B),
        segmentSelected: Color(hex: 0x4A3B2E),
        dot: Color(hex: 0x4A3B2E),
        iconBackground: Color(hex: 0x2E231A),
        icon: Color(hex: 0xD9B98C),
        success: Color(hex: 0x3FA65E),
        successInk: Color(hex: 0x9FD8AE),
        successBackground: Color(hex: 0x1C2E20)
    )

    /// Maple for iOS's Increase Contrast setting: every letter past 7:1 on its tile, and a line around every key.
    public static let mapleContrast: Palette = {
        var p = maple
        p.tileTop = Color(hex: 0xFFF3DC)
        p.tileBottom = Color(hex: 0xFBE8C8)
        p.tileEdge = Color(hex: 0x7A5A2E)
        p.keyEdge = Color(hex: 0x6B4C22)
        p.keyInk = Color(hex: 0x1F150C)
        p.vowel = Color(hex: 0x0A3A8A)
        p.consonant = Color(hex: 0x8A0A10)
        p.units = Color(hex: 0x0E4420)
        p.stripLine = Color(hex: 0x7A5A2E)
        p.outline = Color(hex: 0x7A5A2E)
        p.ink2 = Color(hex: 0x2B2118)
        p.muted = Color(hex: 0x4A3C2E)
        p.line = Color(hex: 0x7A6650)
        p.separator = Color(hex: 0x7A6650)
        p.chevron = Color(hex: 0x7A6650)
        p.switchOff = Color(hex: 0x85745E)
        p.dot = Color(hex: 0x85745E)
        p.success = Color(hex: 0x1F6B37)
        return p
    }()

    /// Walnut for iOS's Increase Contrast setting, held to the same numbers as `mapleContrast`.
    public static let walnutContrast: Palette = {
        var p = walnut
        p.tileTop = Color(hex: 0x4A3122)
        p.tileBottom = Color(hex: 0x3D281B)
        p.tileEdge = Color(hex: 0xB08A66)
        p.tilePressed = Color(hex: 0x553828)
        p.keyTop = Color(hex: 0x33231A)
        p.keyBottom = Color(hex: 0x2C1D14)
        p.keyEdge = Color(hex: 0xB08A66)
        p.keyInk = Color(hex: 0xFFF6E6)
        p.vowel = Color(hex: 0xA8D1FF)
        p.consonant = Color(hex: 0xFFB4A8)
        p.units = Color(hex: 0xA6E5B8)
        p.stripLine = Color(hex: 0xB08A66)
        p.chipTop = Color(hex: 0x4A3122)
        p.chipBottom = Color(hex: 0x3D281B)
        p.outline = Color(hex: 0xB08A66)
        p.ink2 = Color(hex: 0xF1E6D4)
        p.muted = Color(hex: 0xD9CBB4)
        p.line = Color(hex: 0x9A8871)
        p.separator = Color(hex: 0x9A8871)
        p.chevron = Color(hex: 0xB8A88F)
        p.switchOff = Color(hex: 0x85745E)
        p.dot = Color(hex: 0x85745E)
        return p
    }()

    public static func `for`(_ scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Palette {
        switch (scheme, contrast) {
        case (.dark, .increased): .walnutContrast
        case (.dark, _): .walnut
        case (_, .increased): .mapleContrast
        default: .maple
        }
    }

    public func color(for kind: LetterKind) -> Color {
        kind == .vowel ? vowel : consonant
    }

    /// A digit's color by its place: units green, tens blue, hundreds red.
    public func color(for place: PlaceValue) -> Color {
        switch place {
        case .units: units
        case .tens: vowel
        case .hundreds: consonant
        }
    }
}

extension EnvironmentValues {
    /// Maple unless a view sets walnut (or uses `schemePalette()`).
    @Entry public var palette: Palette = .maple
}

/// Sets the palette from the color scheme, for a view tree that doesn't choose its own.
public struct SchemePalette: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    public init() {}
    public func body(content: Content) -> some View {
        content.environment(\.palette, Palette.for(scheme, contrast: contrast))
    }
}

extension View {
    /// The high-contrast looks' line around a tile, key or chip. Nothing in the everyday ones.
    public func tileOutline(_ palette: Palette, cornerRadius: CGFloat) -> some View {
        overlay {
            if let outline = palette.outline {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(outline, lineWidth: 1)
            }
        }
    }

    public func schemePalette() -> some View { modifier(SchemePalette()) }
}

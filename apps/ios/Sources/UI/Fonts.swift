import CoreText
import SwiftUI
import UIKit

/// Allo for print letters, headings and every other line of text, Playwrite US Trad for cursive. Both are SIL Open
/// Font License fonts, bundled in the app and the keyboard and listed under UIAppFonts. The keyboard carries only what
/// it draws: Medium, Bold and cursive (`keyboardFonts` in Project.swift, and its Info.plist).
///
/// The Allo files are Allo Learner: Allo with its learner forms baked in by `scripts/learner-fonts.py`, a
/// single-storey a (ss01), a tailed l (cv03) and a serifed I (cv04), so a child sees the same a on a tile, in the
/// strip and in the app, and never mixes up I and l. Baking them in means no OpenType features at draw time, so
/// text uses `Font.custom(_:size:relativeTo:)` and follows Dynamic Type live, like the system font.
public enum TileFont {
    public static let regular = "AlloLearner-Regular"
    public static let medium = "AlloLearner-Medium"
    public static let semibold = "AlloLearner-SemiBold"
    public static let bold = "AlloLearner-Bold"
    public static let cursive = "PlaywriteUSTrad-Regular"

    /// The bundled font files. Allo Learner is OpenType (.otf), Playwrite TrueType (.ttf).
    static let files: [(name: String, ext: String)] = [
        ("AlloLearner-Regular", "otf"), ("AlloLearner-Medium", "otf"), ("AlloLearner-SemiBold", "otf"),
        ("AlloLearner-Bold", "otf"), ("PlaywriteUSTrad", "ttf"),
    ]

    /// Registers the bundled fonts if UIAppFonts didn't (previews, tests). Safe to call more than once.
    public static func registerIfNeeded(in bundle: Bundle = .main) {
        guard UIFont(name: bold, size: 12) == nil else { return }
        for file in files {
            guard let url = bundle.url(forResource: file.name, withExtension: file.ext) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// A tile letter: bold print, or cursive a little smaller so it fits the same tile. Tiles keep their size, like
    /// the keys on Apple's keyboard, because the keyboard's height is fixed.
    public static func tile(size: CGFloat, cursive: Bool) -> Font {
        cursive ? .custom(Self.cursive, fixedSize: size * cursiveScale) : .custom(bold, fixedSize: size)
    }

    /// Cursive is drawn smaller than print so its loops fit the same tile.
    static let cursiveScale: CGFloat = 0.78

    /// `size`, or as much smaller as `text` needs to fit `width`: every letter shrinks together, so a long rhyme in a
    /// narrow strip or a team in capitals keeps its shape instead of being cut off or spilling over its neighbor.
    @MainActor
    static func fitting(_ text: String, size: CGFloat, cursive: Bool, width: CGFloat) -> CGFloat {
        let needed = widthPerPoint(of: text, cursive: cursive) * size
        return needed > width && width > 0 ? size * width / needed : size
    }

    /// How wide `text` is for each point of a tile letter's size. Print is drawn a letter at a time, so it adds up the
    /// letters; cursive is drawn joined. Cached, since the strip asks after every key.
    @MainActor
    private static func widthPerPoint(of text: String, cursive: Bool) -> CGFloat {
        let key = WidthKey(text: text, cursive: cursive)
        if let cached = widths[key] { return cached }
        let size: CGFloat = 100
        guard let font = UIFont(name: cursive ? Self.cursive : bold, size: cursive ? size * cursiveScale : size)
        else { return 0 }
        let runs = cursive ? [text] : text.map(String.init)
        let width = runs.reduce(0) { $0 + ($1 as NSString).size(withAttributes: [.font: font]).width } / size
        widths[key] = width
        return width
    }

    private struct WidthKey: Hashable {
        var text: String
        var cursive: Bool
    }

    @MainActor private static var widths: [WidthKey: CGFloat] = [:]

    /// Two no-break spaces either side of cursive text. Playwrite's lead-ins and loops reach up to a third of an em
    /// past a letter's advance (f, j, l, b), and SwiftUI clips a Text's ink to its own bounds, so a bare letter
    /// lost its left side. The spaces give the ink room inside the Text; `CursiveLetters` takes their width back
    /// out of the layout, so tiles and chips keep their size.
    static let cursiveRoom = "\u{A0}\u{A0}"

    /// Where cursive text belongs on its tile, as a shift from where SwiftUI centers it, and the width of the room
    /// either side of it.
    ///
    /// SwiftUI centers text by its advance and its line box. Cursive letters don't fill those evenly: lead-ins,
    /// loops and tails push the ink to one side, up or down. Across, this centers the ink itself. Down, it puts
    /// every letter on one shared baseline with the x-height band in the middle of the tile, so short letters line
    /// up and ascenders rise and descenders hang, as on a writing line. Print needs none of this: Allo's letters sit
    /// square in their boxes. Cached, since a keyboard asks for the same few dozen letters over and over.
    @MainActor
    static func cursivePlacement(for text: String, size: CGFloat) -> CursivePlacement {
        let key = CursiveKey(text: text, size: size)
        if let cached = cursivePlacements[key] { return cached }
        guard let font = UIFont(name: cursive, size: size * cursiveScale) else { return CursivePlacement() }
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: cursiveRoom + text + cursiveRoom, attributes: attributes))
        let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let ink = CTLineGetImageBounds(line, nil)
        let dx = ink.isNull || ink.isEmpty ? 0 : advance / 2 - ink.midX
        // The baseline's distance below the line box's middle, where SwiftUI puts it, and where it should be.
        let baseline = font.ascender - font.lineHeight / 2
        let placement = CursivePlacement(
            offset: CGSize(width: dx, height: font.xHeight / 2 - baseline),
            room: (cursiveRoom as NSString).size(withAttributes: attributes).width
        )
        cursivePlacements[key] = placement
        return placement
    }

    struct CursivePlacement {
        var offset: CGSize = .zero
        var room: CGFloat = 0
    }

    private struct CursiveKey: Hashable {
        var text: String
        var size: CGFloat
    }

    @MainActor private static var cursivePlacements: [CursiveKey: CursivePlacement] = [:]

    /// Headings in the app. Scales with Dynamic Type.
    public static func heading(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom(bold, size: size, relativeTo: style)
    }

    /// Children's writing in the Pad and Try it boxes. Scales with Dynamic Type.
    public static func writing(_ size: CGFloat) -> Font {
        .custom(regular, size: size, relativeTo: .title)
    }

    /// Everything else: labels, rows, captions. Scales with Dynamic Type like the system font it replaces.
    public static func text(
        _ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body
    ) -> Font {
        .custom(name(for: weight), size: size, relativeTo: style)
    }

    static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .medium: medium
        case .semibold: semibold
        case .bold, .heavy, .black: bold
        default: regular
        }
    }

    /// Allo Learner for UIKit (the navigation bar), scaled for Dynamic Type. Falls back to the system font if it
    /// isn't registered.
    public static func uiFont(_ name: String, size: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        let font = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
    }
}

/// Cursive text drawn whole and centered on its tile: `TileFont.cursiveRoom` either side so no loop is clipped,
/// that room taken back out of the layout, and the ink moved to the tile's middle (`TileFont.cursivePlacement`).
public struct CursiveLetters: View {
    /// The text without its room, for measuring.
    var text: String
    var size: CGFloat
    /// The text to draw, colored, without its room.
    var styled: Text

    public init(text: String, size: CGFloat, styled: Text) {
        self.text = text
        self.size = size
        self.styled = styled
    }

    public var body: some View {
        let placement = TileFont.cursivePlacement(for: text, size: size)
        (Text(TileFont.cursiveRoom) + styled + Text(TileFont.cursiveRoom))
            .font(TileFont.tile(size: size, cursive: true))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, -placement.room)
            .offset(placement.offset)
    }
}

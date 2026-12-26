import MontessoriCore
import SwiftUI

/// The quantity under a digit: dots in the bead-stair color, or a rod of alternating red and blue segments.
public struct NumberMarks: View {
    public var digit: Int
    public var style: NumberStyle
    /// How much larger the marks are than on iPhone.
    public var scale: CGFloat

    public init(digit: Int, style: NumberStyle, scale: CGFloat = 1) {
        self.digit = digit
        self.style = style
        self.scale = scale
    }

    public var body: some View {
        switch style {
        case .plain:
            EmptyView()
        case .beads:
            if let hex = BeadStair.color(for: digit) {
                let size = CGFloat(NumberStyle.beadSize) * scale
                let gap = CGFloat(NumberStyle.beadGap) * scale
                let columns = Array(
                    repeating: GridItem(.fixed(size), spacing: gap),
                    count: min(digit, NumberStyle.beadsPerRow))
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(0..<digit, id: \.self) { _ in
                        Circle()
                            .fill(Color(hex: hex))
                            .overlay {
                                if digit == 7 { Circle().strokeBorder(Color(hex: BeadStair.sevenRim), lineWidth: 1) }
                            }
                            .frame(width: size, height: size)
                    }
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
        case .rods:
            if digit > 0 {
                HStack(spacing: 0) {
                    ForEach(0..<digit, id: \.self) { index in
                        Rectangle()
                            .fill(Color(hex: index.isMultiple(of: 2) ? BeadStair.rodRed : BeadStair.rodBlue))
                            .frame(width: (digit > 6 ? 3 : 4) * scale, height: NumberStyle.rodHeight * scale)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .accessibilityHidden(true)
            }
        }
    }
}

/// A digit key: the number, with its beads or rod under it. Every numeral sits at the same height, 0 included.
/// While it's down a larger copy lifts above the finger, beads and all, like a letter tile.
struct DigitKey: View {
    var digit: Int
    var style: NumberStyle
    var fontSize: CGFloat = 22
    var onTap: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        KeyButton(accessibilityLabel: String(digit), onTap: onTap) { pressed in
            TileFace(pressed: pressed) {
                face(size: fontSize)
            }
            .overlay(alignment: .bottom) {
                LiftOverlay(pressed: pressed) { lifted }
            }
        }
    }

    /// The lifted copy is no taller than the key, and two rows of beads need part of that, so with marks the numeral
    /// grows less than a letter does and sits a little higher. At a letter's size the beads of 6 to 9 hung off the
    /// tile's bottom edge.
    @ViewBuilder private var lifted: some View {
        if style == .plain {
            face(size: fontSize * 1.42)
        } else {
            face(size: fontSize * 1.2).padding(.bottom, 3)
        }
    }

    private func face(size: CGFloat) -> some View {
        VStack(spacing: 3) {
            Text(String(digit))
                .font(TileFont.tile(size: size, cursive: false))
                .foregroundStyle(palette.ink)
            if style != .plain {
                // Clear space that's always there, with the marks laid over its top: 0 has none, and a frame
                // around nothing takes no room, which dropped the 0 below the other numerals (ENG-3306).
                Color.clear
                    .frame(width: 1, height: style.roomUnderNumeral * KeyboardView.scale)
                    .overlay(alignment: .top) {
                        NumberMarks(digit: digit, style: style, scale: KeyboardView.scale).fixedSize()
                    }
            }
        }
        .padding(.bottom, 3)
    }
}

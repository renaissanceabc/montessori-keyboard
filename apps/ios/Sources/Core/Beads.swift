import Foundation

/// The bead stair: each number from 1 to 9 has its own color of bead bar in a Montessori classroom.
public enum BeadStair {
    /// Hex colors for 1 through 9. Index 0 is unused so `color[n]` reads naturally. Ten is a golden bar.
    public static let colors: [UInt32] = [
        0x000000,
        0xD2232A,  // 1 red
        0x2E9B45,  // 2 green
        0xEE86AE,  // 3 pink
        0xF2C318,  // 4 yellow
        0x6DBFE8,  // 5 light blue
        0x8E5BB5,  // 6 purple
        0xE9E2D2,  // 7 white
        0x8A5A2E,  // 8 brown
        0x1E3A8A,  // 9 dark blue
    ]

    public static let ten: UInt32 = 0xC9A227

    /// The thin rim on the seven's white beads, so they don't vanish on a pale maple tile.
    public static let sevenRim: UInt32 = 0xBFAF98

    /// The number rods' red and blue segments, alternating from red.
    public static let rodRed: UInt32 = 0xC4121A
    public static let rodBlue: UInt32 = 0x1650B0

    /// The color for a digit key. Zero has no beads.
    public static func color(for digit: Int) -> UInt32? {
        (1...9).contains(digit) ? colors[digit] : nil
    }
}

/// How the number keys show quantity.
public enum NumberStyle: String, Codable, CaseIterable, Sendable {
    /// Dots in the bead-stair color under each digit.
    case beads
    /// A short bar split into segments, like the number rods.
    case rods
    /// Digits only.
    case plain
}

extension NumberStyle {
    /// A bead's size and the gap between beads, in points, and how many beads sit on a row before the next starts.
    public static let beadSize: Double = 4
    public static let beadGap: Double = 1.5
    public static let beadsPerRow = 5
    /// A rod's height.
    public static let rodHeight: Double = 4

    /// How tall a digit's own marks are: its rows of beads, or its rod. Zero has none.
    public func marksHeight(for digit: Int) -> Double {
        guard (1...9).contains(digit) else { return 0 }
        switch self {
        case .plain:
            return 0
        case .beads:
            let rows = Double((digit + Self.beadsPerRow - 1) / Self.beadsPerRow)
            return rows * Self.beadSize + (rows - 1) * Self.beadGap
        case .rods:
            return Self.rodHeight
        }
    }

    /// The room a digit key keeps under its numeral: the tallest marks in the style, whatever the digit, so every
    /// numeral sits at the same height. 0, which has no marks, sits as high as 1 to 9.
    public var roomUnderNumeral: Double {
        (0...9).map { marksHeight(for: $0) }.max() ?? 0
    }
}

import Foundation

/// What sits in one place on a row of keys.
public enum KeySlot: Hashable, Sendable {
    case letter(Character)
    /// Shift, on the last letter row when capitals are on.
    case shift
    /// Bare tray: where shift sits when capitals are off, and under it on the 123 layer.
    case blank
    case delete
    case digit(Int)
    case mark(String)
    /// A run of marks that together take the room of as many letter tiles, gaps included.
    case marks([String])
    /// 123 on the letters, abc on the numbers.
    case layer
    case globe
    case space
    case returnKey
}

/// One key on a row: what it is and its share of the row on the ten-tile grid.
public struct RowKey: Hashable, Sendable {
    public var slot: KeySlot
    /// How wide the key is, in tiles. A letter tile is 1.
    public var weight: Double
    /// Takes a share, by its weight, of whatever room the row has left, so the row meets both edges.
    public var fills: Bool
    /// Stands in for `weight` tiles side by side, the gaps between them included.
    public var spans: Bool

    public init(_ slot: KeySlot, weight: Double = 1, fills: Bool = false, spans: Bool = false) {
        self.slot = slot
        self.weight = weight
        self.fills = fills
        self.spans = spans
    }
}

/// The keyboard's rows, top to bottom, for each layer. `KeyboardView` draws exactly these.
public enum KeyboardRows {
    /// Shift and delete on the letters, and the bare tray and delete on 123, are this many tiles wide.
    public static func functionWeight(_ order: KeyOrder) -> Double { order == .abc ? 1 : 1.45 }

    /// Three rows of letters. The last starts with shift (or bare tray without capitals) and ends with delete, so
    /// the letters and delete never move when capitals change.
    public static func letters(order: KeyOrder, capitals: Bool) -> [[RowKey]] {
        let rows = order.rows
        let side = functionWeight(order)
        return rows.enumerated().map { index, row in
            let letters = row.map { RowKey(.letter($0)) }
            guard index == rows.count - 1 else { return letters }
            return [RowKey(capitals ? .shift : .blank, weight: side, fills: true)] + letters
                + [RowKey(.delete, weight: side, fills: true)]
        }
    }

    /// The digits, 1 to 9 then 0, each with its beads: the 123 layer's first row, and on a 13-inch iPad a row of its
    /// own above the letters, as Apple's keyboard has there.
    public static let digits: [RowKey] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0].map { RowKey(.digit($0)) }

    /// The letters with the number row on top (a 13-inch iPad).
    public static func letters(order: KeyOrder, capitals: Bool, numberRow: Bool) -> [[RowKey]] {
        (numberRow ? [digits] : []) + letters(order: order, capitals: capitals)
    }

    /// 123 under the number row (a 13-inch iPad): the digits stay where they are on the letters, so they don't move
    /// when the layer changes, and a second row of marks takes the place of the first letter row, so the layers are
    /// the same height and delete still sits exactly where it is on the letters.
    public static func numbers(order: KeyOrder, numberRow: Bool) -> [[RowKey]] {
        var rows = numbers(order: order)
        if numberRow { rows.insert(Array("#%+=*_\"<>").map { RowKey(.mark(String($0))) }, at: 2) }
        return rows
    }

    /// Digits, then the marks. The last row keeps bare tray where shift sits and delete exactly where it is on the
    /// letters, with the five marks spanning the letters' room between, so switching layers never moves delete.
    public static func numbers(order: KeyOrder) -> [[RowKey]] {
        let side = functionWeight(order)
        let lastLetters = order.rows.last?.count ?? 7
        return [
            digits,
            Array("-/:;()$&@").map { RowKey(.mark(String($0))) },
            [
                RowKey(.blank, weight: side, fills: true),
                RowKey(.marks(Array(".,?!'").map(String.init)), weight: Double(lastLetters), spans: true),
                RowKey(.delete, weight: side, fills: true),
            ],
        ]
    }

    /// 123, the globe when the system wants one, space and return. Every key fills, so the row runs edge to edge.
    public static func bottom(globe: Bool) -> [RowKey] {
        var keys = [RowKey(.layer, weight: globe ? 1.5 : 2.3, fills: true)]
        if globe { keys.append(RowKey(.globe, weight: 1.2, fills: true)) }
        keys.append(RowKey(.space, weight: globe ? 4.6 : 5, fills: true))
        keys.append(RowKey(.returnKey, weight: globe ? 2 : 2.3, fills: true))
        return keys
    }
}

/// Where each key on a row goes: a ten-tile grid, so a tile is the same width in every row. A row that would overflow
/// scales down to fit. A shorter row sits in the middle, unless some of its keys fill: then they share the room left
/// over and the row meets both edges.
public enum RowLayout {
    public static let spacing: Double = 6

    /// A key's left edge and width, from the row's left edge.
    public struct Span: Equatable, Sendable {
        public var x: Double
        public var width: Double
        public var maxX: Double { x + width }
    }

    public static func spans(for keys: [RowKey], width: Double, spacing: Double = spacing) -> [Span] {
        guard !keys.isEmpty else { return [] }
        let inner = keys.map { $0.spans ? max($0.weight - 1, 0) * spacing : 0 }
        let gaps = spacing * Double(keys.count - 1) + inner.reduce(0, +)
        let weight = keys.map(\.weight).reduce(0, +)
        var unit = (width - spacing * 9) / 10
        if weight * unit + gaps > width { unit = (width - gaps) / weight }
        let fillWeight = keys.filter(\.fills).map(\.weight).reduce(0, +)
        let spare = fillWeight > 0 ? max(width - (weight * unit + gaps), 0) : 0
        let widths = keys.indices.map { i in
            keys[i].weight * unit + inner[i] + (keys[i].fills ? spare * keys[i].weight / fillWeight : 0)
        }
        let total = widths.reduce(0, +) + spacing * Double(keys.count - 1)
        var x = (width - total) / 2
        var spans: [Span] = []
        for keyWidth in widths {
            spans.append(Span(x: x, width: keyWidth))
            x += keyWidth + spacing
        }
        return spans
    }
}

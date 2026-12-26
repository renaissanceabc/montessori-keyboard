import Foundation

/// What sits in one place on a row of keys.
public enum KeySlot: Hashable, Sendable {
    case letter(Character)
    /// Shift, on the last letter row when capitals are on.
    case shift
    /// An empty space: where shift sits when capitals are off, and under it on the 123 layer.
    case blank
    case delete
    case digit(Int)
    case mark(String)
    /// A run of marks that together take the room of as many letter tiles, gaps included.
    case marks([String])
    /// A letter team, on the phonogram box.
    case team(String)
    /// A run of teams that together take the room of the last row's letters, as `marks` does on 123.
    case teams([String])
    /// Opens and closes the phonogram box.
    case phonograms
    /// 123 on the letters, abc on the numbers.
    case layer
    case globe
    case space
    case returnKey
    /// Hides the keyboard, at the right end of the bottom row on iPad, as Apple's keyboard has there.
    case dismiss
}

extension KeySlot {
    /// A letter, digit, mark or letter team: a tile, rather than a function key or an empty space.
    public var isTile: Bool {
        switch self {
        case .letter, .digit, .mark, .team: true
        default: false
        }
    }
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
    /// Shift and delete on the letters, and the empty space and delete on 123, are this many tiles wide.
    public static func functionWeight(_ order: KeyOrder) -> Double { order == .abc ? 1 : 1.45 }

    /// Three rows of letters. The last starts with shift (or an empty space without capitals) and ends with delete, so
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

    /// Digits, then the marks. The last row keeps an empty space where shift sits and delete exactly where it is on the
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

    /// The phonogram box: seven teams on each of the first two rows, edge to edge, and five between shift (or its an
    /// empty space) and delete, which sit exactly where they do on the letters.
    public static func phonograms(order: KeyOrder, capitals: Bool, numberRow: Bool = false) -> [[RowKey]] {
        let side = functionWeight(order)
        let lastLetters = order.rows.last?.count ?? 7
        let rows = Phonograms.box.enumerated().map { index, teams -> [RowKey] in
            guard index == Phonograms.box.count - 1 else {
                return teams.map { RowKey(.team($0), weight: 10 / Double(teams.count), fills: true) }
            }
            return [
                RowKey(capitals ? .shift : .blank, weight: side, fills: true),
                RowKey(.teams(teams), weight: Double(lastLetters), spans: true),
                RowKey(.delete, weight: side, fills: true),
            ]
        }
        return (numberRow ? [digits] : []) + rows
    }

    /// Whether the keys split: on a phone at least 600pt across its shorter side, in either orientation. That's the
    /// iPhone Duo open, using both screens as one (669 × 951pt); folded (466 × 678pt) it keeps one keyboard, and so
    /// does every iPhone. iPads never split: children type there with one finger and the iPad flat.
    public static func splits(phone: Bool, width: Double, height: Double) -> Bool {
        phone && min(width, height) >= 600
    }

    /// A row cut in two for the split keyboard (the open iPhone Duo, as Apple's keyboard does there):
    /// the first half of its tiles on the left, the rest on the right, each half on a five-tile grid. A run of marks
    /// becomes its own keys, so it can be cut; shift (or its empty space) stays on the left and delete on the right,
    /// one tile wide. The bottom row, with no tiles, cuts space in two: 123 and the globe with a space on the left,
    /// a space and return on the right, so either thumb can reach a space.
    public static func split(_ row: [RowKey]) -> (left: [RowKey], right: [RowKey]) {
        let keys = row.flatMap { key -> [RowKey] in
            if case .marks(let marks) = key.slot { return marks.map { RowKey(.mark($0)) } }
            if case .teams(let teams) = key.slot { return teams.map { RowKey(.team($0)) } }
            if key.slot.isTile { return [key] }
            return [RowKey(key.slot, weight: halfWeight(key.slot), fills: true)]
        }
        // The bottom row cuts at space, which both halves get. An email or web field's marks stay beside return,
        // and the right half's space gives up their room so the half fits its five tiles.
        if let space = keys.firstIndex(where: { $0.slot == .space }) {
            var right = Array(keys[space...])
            let marks = right.count { $0.slot.isTile }
            right[0].weight = max(right[0].weight - Double(marks), 1)
            return (Array(keys[...space]), right)
        }
        let tiles = keys.indices.filter { keys[$0].slot.isTile }
        guard !tiles.isEmpty else {
            let cut = (keys.count + 1) / 2
            return (Array(keys[..<cut]), Array(keys[cut...]))
        }
        let cut = tiles[(tiles.count + 1) / 2 - 1] + 1
        return (Array(keys[..<cut]), Array(keys[cut...]))
    }

    /// A function key's width on a half: 123 and return two tiles, space three, the rest one.
    private static func halfWeight(_ slot: KeySlot) -> Double {
        switch slot {
        case .layer, .returnKey: 2
        case .space: 3
        default: 1
        }
    }

    /// 123, the globe when the system wants one, space and return. Every function key fills, so the row runs edge to
    /// edge. An email or web field puts its marks (@ and ., or / and .) between space and return, one tile each, and
    /// on iPad the hide-keyboard key ends the row. With either, 123 and return narrow a little and space takes what's
    /// left of the ten-tile grid, so the marks keep a letter tile's width and space stays the widest key. The phonogram
    /// box's key sits before space, in plain text fields only: nobody spells with teams in an email address.
    public static func bottom(
        globe: Bool, field: FieldKind = .text, dismiss: Bool = false, phonograms: Bool = false
    ) -> [RowKey] {
        let marks = field.bottomMarks
        let box = phonograms && field == .text
        let extras = !marks.isEmpty || dismiss || box
        let layer = extras ? min(globe ? 1.5 : 2.3, 1.6) : globe ? 1.5 : 2.3
        let back = extras ? 1.6 : globe ? 2 : 2.3
        let others = layer + (globe ? 1.2 : 0) + Double(marks.count) + back + (dismiss ? 1.2 : 0) + (box ? 1.2 : 0)
        // Just under the grid's ten tiles, so rounding never tips the row over it.
        let space = extras ? 9.9 - others : globe ? 4.6 : 5
        var keys = [RowKey(.layer, weight: layer, fills: true)]
        if globe { keys.append(RowKey(.globe, weight: 1.2, fills: true)) }
        if box { keys.append(RowKey(.phonograms, weight: 1.2, fills: true)) }
        keys.append(RowKey(.space, weight: space, fills: true))
        keys += marks.map { RowKey(.mark($0)) }
        keys.append(RowKey(.returnKey, weight: back, fills: true))
        if dismiss { keys.append(RowKey(.dismiss, weight: 1.2, fills: true)) }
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

    /// `columns` is the grid's width in tiles: ten for a whole row, five for a half of the split keyboard.
    public static func spans(for keys: [RowKey], width: Double, spacing: Double = spacing, columns: Int = 10) -> [Span]
    {
        guard !keys.isEmpty else { return [] }
        let inner = keys.map { $0.spans ? max($0.weight - 1, 0) * spacing : 0 }
        let gaps = spacing * Double(keys.count - 1) + inner.reduce(0, +)
        let weight = keys.map(\.weight).reduce(0, +)
        let grid = Double(max(columns, 1))
        var unit = (width - spacing * (grid - 1)) / grid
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

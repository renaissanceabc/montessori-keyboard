import Testing

@testable import MontessoriCore

/// Property tests for the rows of keys. Each guards a bug that shipped once:
/// - ENG-2534 (#30): the last letter row and the bottom row stopped short of the tray's edges, and delete moved and
///   changed size between the letters and 123.
/// - #15 ("hide the shift tile when capitals are off"): without capitals, shift's tile must go but leave its room,
///   so delete and the letters keep their places.
struct KeyRowsTests {
    /// A row's inner width: a phone in portrait up to an iPad in landscape, and the Settings preview between.
    static func width(_ random: inout Seeded) -> Double { Double.random(in: 280...1400, using: &random) }

    static func order(_ random: inout Seeded) -> KeyOrder { KeyOrder.allCases.randomElement(using: &random)! }

    static func span(of slot: KeySlot, in row: [RowKey], width: Double) -> RowLayout.Span? {
        let spans = RowLayout.spans(for: row, width: width)
        return zip(row, spans).first { $0.0.slot == slot }?.1
    }

    // MARK: Any row

    @Test func `keys sit in order, one gap apart, and never outside the row`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let keys = (0..<Int.random(in: 1...10, using: &random)).map { _ in
                let spans = Bool.random(using: &random)
                return RowKey(
                    .blank,
                    weight: spans
                        ? Double(Int.random(in: 2...4, using: &random)) : Double.random(in: 0.5...3, using: &random),
                    fills: Bool.random(using: &random), spans: spans)
            }
            let spans = RowLayout.spans(for: keys, width: width)
            #expect(spans.count == keys.count, "seed \(seed)")
            for (left, right) in zip(spans, spans.dropFirst()) {
                #expect(near(right.x, left.maxX + RowLayout.spacing), "seed \(seed)")
            }
            #expect(spans.allSatisfy { $0.width > 0 }, "seed \(seed)")
            #expect(spans.first!.x >= -0.01 && spans.last!.maxX <= width + 0.01, "seed \(seed)")
            if keys.contains(where: \.fills) {
                // A row with a key that fills meets both edges.
                #expect(near(spans.first!.x, 0) && near(spans.last!.maxX, width), "seed \(seed)")
            } else {
                // Otherwise it sits in the middle.
                #expect(near(spans.first!.x, width - spans.last!.maxX), "seed \(seed)")
            }
        }
    }

    @Test func `plain tiles on a row that fits are a tenth of the grid`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let unit = (width - 9 * RowLayout.spacing) / 10
            let count = Int.random(in: 1...9, using: &random)
            let filler = RowKey(.blank, weight: Double.random(in: 0...1, using: &random), fills: true)
            let keys = Array(repeating: RowKey(.blank), count: count) + [filler]
            let spans = RowLayout.spans(for: keys, width: width)
            for span in spans.dropLast() { #expect(near(span.width, unit), "seed \(seed)") }
        }
    }

    // MARK: The keyboard's rows (ENG-2534, #30)

    @Test func `a letter tile is the same width on every row of both layers`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let rows =
                KeyboardRows.letters(order: order, capitals: Bool.random(using: &random))
                + KeyboardRows.numbers(order: order)
            var tileWidths: [Double] = []
            for row in rows {
                for (key, span) in zip(row, RowLayout.spans(for: row, width: width)) {
                    switch key.slot {
                    case .letter, .digit, .mark: tileWidths.append(span.width)
                    default: break
                    }
                }
            }
            let first = tileWidths.first!
            #expect(tileWidths.allSatisfy { near($0, first) }, "seed \(seed), \(order)")
        }
    }

    @Test func `rows with function keys meet both edges of the tray`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let rows = [
                KeyboardRows.letters(order: order, capitals: Bool.random(using: &random)).last!,
                KeyboardRows.numbers(order: order).last!,
                KeyboardRows.bottom(globe: Bool.random(using: &random)),
            ]
            for row in rows {
                let spans = RowLayout.spans(for: row, width: width)
                #expect(near(spans.first!.x, 0), "seed \(seed), \(order), left edge of \(row.map(\.slot))")
                #expect(near(spans.last!.maxX, width), "seed \(seed), \(order), right edge of \(row.map(\.slot))")
            }
        }
    }

    @Test func `delete keeps its place and size when the layer changes`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let capitals = Bool.random(using: &random)
            let letters = KeyboardRows.letters(order: order, capitals: capitals).last!
            let numbers = KeyboardRows.numbers(order: order).last!
            let onLetters = Self.span(of: .delete, in: letters, width: width)!
            let onNumbers = Self.span(of: .delete, in: numbers, width: width)!
            #expect(near(onLetters.x, onNumbers.x) && near(onLetters.width, onNumbers.width), "seed \(seed), \(order)")
            // The bare tray on 123 covers exactly where shift (or its bare tray) sits on the letters.
            let side = Self.span(of: capitals ? .shift : .blank, in: letters, width: width)!
            let bare = Self.span(of: .blank, in: numbers, width: width)!
            #expect(near(side.x, bare.x) && near(side.width, bare.width), "seed \(seed), \(order)")
        }
    }

    // MARK: The number row on a 13-inch iPad (ENG-3298)

    @Test func `with the number row both layers have the same rows, digits first`() {
        forAll { random, seed in
            let order = Self.order(&random)
            let capitals = Bool.random(using: &random)
            let letters = KeyboardRows.letters(order: order, capitals: capitals, numberRow: true)
            let numbers = KeyboardRows.numbers(order: order, numberRow: true)
            // Same height on both layers, so the keyboard never resizes when the layer changes.
            #expect(letters.count == numbers.count, "seed \(seed), \(order)")
            // The digits sit in the same place on both, so they don't move either.
            #expect(letters.first == KeyboardRows.digits && numbers.first == KeyboardRows.digits, "seed \(seed)")
            // Below them, everything else is as without the number row.
            #expect(Array(letters.dropFirst()) == KeyboardRows.letters(order: order, capitals: capitals))
        }
    }

    @Test func `with the number row delete keeps its place and tiles keep their width`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let capitals = Bool.random(using: &random)
            let letters = KeyboardRows.letters(order: order, capitals: capitals, numberRow: true)
            let numbers = KeyboardRows.numbers(order: order, numberRow: true)
            let onLetters = Self.span(of: .delete, in: letters.last!, width: width)!
            let onNumbers = Self.span(of: .delete, in: numbers.last!, width: width)!
            #expect(near(onLetters.x, onNumbers.x) && near(onLetters.width, onNumbers.width), "seed \(seed), \(order)")
            var tileWidths: [Double] = []
            for row in letters + numbers {
                for (key, span) in zip(row, RowLayout.spans(for: row, width: width)) {
                    switch key.slot {
                    case .letter, .digit, .mark: tileWidths.append(span.width)
                    default: break
                    }
                }
            }
            #expect(tileWidths.allSatisfy { near($0, tileWidths[0]) }, "seed \(seed), \(order)")
        }
    }

    // MARK: The split keyboard on the open iPhone Duo (ENG-3298)

    /// Every row the keyboard can show, on both layers, in both orders, with and without capitals and the number row.
    static var everyRow: [[RowKey]] {
        KeyOrder.allCases.flatMap { order in
            [false, true].flatMap { capitals in
                [false, true].flatMap { numberRow in
                    KeyboardRows.letters(order: order, capitals: capitals, numberRow: numberRow)
                        + KeyboardRows.numbers(order: order, numberRow: numberRow)
                }
            }
        } + everyBottom
    }

    /// Every bottom row: with and without the globe, in every kind of field, with and without the hide-keyboard key.
    static var everyBottom: [[RowKey]] {
        [false, true].flatMap { globe in
            [FieldKind.text, .number, .email, .web].flatMap { field in
                [false, true].map { KeyboardRows.bottom(globe: globe, field: field, dismiss: $0) }
            }
        }
    }

    /// The tiles of a row in order, a run of marks counted one by one.
    static func tiles(_ row: [RowKey]) -> [KeySlot] {
        row.flatMap { key -> [KeySlot] in
            if case .marks(let marks) = key.slot { return marks.map { .mark($0) } }
            return key.slot.isTile ? [key.slot] : []
        }
    }

    @Test func `the open Duo splits in both orientations, the folded Duo, iPhones and iPads don't`() {
        // The open iPhone Duo, portrait and landscape.
        #expect(KeyboardRows.splits(phone: true, width: 669, height: 951))
        #expect(KeyboardRows.splits(phone: true, width: 951, height: 669))
        // The folded Duo, the largest iPhone either way up, and iPads.
        #expect(!KeyboardRows.splits(phone: true, width: 466, height: 678))
        #expect(!KeyboardRows.splits(phone: true, width: 440, height: 956))
        #expect(!KeyboardRows.splits(phone: true, width: 956, height: 440))
        #expect(!KeyboardRows.splits(phone: false, width: 744, height: 1133))
        #expect(!KeyboardRows.splits(phone: false, width: 1376, height: 1032))
    }

    @Test func `the split keeps every tile, in order, the first half on the left`() {
        for row in Self.everyRow where !row.contains(where: { $0.slot == .space }) {
            let (left, right) = KeyboardRows.split(row)
            let all = Self.tiles(row)
            #expect(Self.tiles(left) + Self.tiles(right) == all, "\(row.map(\.slot))")
            #expect(Self.tiles(left).count == (all.count + 1) / 2, "\(row.map(\.slot))")
            // Shift and its bare tray stay on the left, delete on the right.
            #expect(!right.contains { $0.slot == .shift } && !left.contains { $0.slot == .delete })
        }
    }

    @Test func `both halves of the bottom row have a space, with 123 on the left and return on the right`() {
        // The split is phones only, so never with the iPad's hide-keyboard key.
        for row in Self.everyBottom where !row.contains(where: { $0.slot == .dismiss }) {
            let (left, right) = KeyboardRows.split(row)
            #expect(left.first?.slot == .layer && left.contains { $0.slot == .space })
            #expect(right.last?.slot == .returnKey && right.contains { $0.slot == .space })
            // An email or web field's marks stay together beside return.
            #expect(Self.tiles(right) == Self.tiles(row) && Self.tiles(left).isEmpty, "\(row.map(\.slot))")
        }
    }

    @Test func `a tile is the same width on every half row, and no half overflows`() {
        forAll { random, seed in
            let width = Double.random(in: 150...360, using: &random)
            var widths: [Double] = []
            for row in Self.everyRow where !row.contains(where: { $0.slot == .dismiss }) {
                let (left, right) = KeyboardRows.split(row)
                for half in [left, right] {
                    let spans = RowLayout.spans(for: half, width: width, columns: 5)
                    #expect(spans.last.map { $0.maxX <= width + 0.001 } ?? true, "seed \(seed)")
                    for (key, span) in zip(half, spans) where key.slot.isTile { widths.append(span.width) }
                }
            }
            #expect(widths.allSatisfy { near($0, widths[0]) }, "seed \(seed)")
        }
    }

    @Test func `123 starts at the left edge and return ends at the right`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let row = KeyboardRows.bottom(globe: Bool.random(using: &random))
            #expect(row.first?.slot == .layer && row.last?.slot == .returnKey)
            #expect(near(Self.span(of: .layer, in: row, width: width)!.x, 0), "seed \(seed)")
            #expect(near(Self.span(of: .returnKey, in: row, width: width)!.maxX, width), "seed \(seed)")
        }
    }

    // MARK: Fitting the field, and the iPad's hide-keyboard key (ENG-3418)

    @Test func `email and web fields put their marks between space and return`() {
        for globe in [false, true] {
            for dismiss in [false, true] {
                let email = KeyboardRows.bottom(globe: globe, field: .email, dismiss: dismiss).map(\.slot)
                let web = KeyboardRows.bottom(globe: globe, field: .web, dismiss: dismiss).map(\.slot)
                let beforeReturn = { (row: [KeySlot]) in
                    let at = row.firstIndex(of: .returnKey)!
                    return Array(row[(at - 3)...at])
                }
                #expect(beforeReturn(email) == [.space, .mark("@"), .mark("."), .returnKey])
                #expect(beforeReturn(web) == [.space, .mark("/"), .mark("."), .returnKey])
                for field in [FieldKind.text, .number] {
                    let row = KeyboardRows.bottom(globe: globe, field: field, dismiss: dismiss)
                    #expect(!row.contains { $0.slot.isTile })
                }
            }
        }
    }

    @Test func `the hide-keyboard key ends the row, right after return`() {
        for row in Self.everyBottom where row.contains(where: { $0.slot == .dismiss }) {
            #expect(row.last?.slot == .dismiss && row[row.count - 2].slot == .returnKey, "\(row.map(\.slot))")
        }
    }

    @Test func `every bottom row meets both edges, and its marks are as wide as a letter tile`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let letterRow = KeyboardRows.letters(order: order, capitals: false).first!
            let tile = RowLayout.spans(for: letterRow, width: width).first!.width
            for row in Self.everyBottom {
                #expect(row.map(\.weight).reduce(0, +) <= 10, "\(row.map(\.slot)) is wider than the grid")
                let spans = RowLayout.spans(for: row, width: width)
                #expect(near(spans.first!.x, 0) && near(spans.last!.maxX, width), "seed \(seed), \(row.map(\.slot))")
                for (key, span) in zip(row, spans) where key.slot.isTile {
                    #expect(near(span.width, tile), "seed \(seed), \(key.slot) in \(row.map(\.slot))")
                }
                // Space stays the widest key, so it's still easy to hit.
                let space = Self.span(of: .space, in: row, width: width)!.width
                #expect(zip(row, spans).allSatisfy { $0.slot == .space || $1.width <= space + 0.001 }, "seed \(seed)")
            }
        }
    }

    // MARK: Capitals off (#15)

    @Test func `turning capitals off hides shift but moves no key`() {
        forAll { random, seed in
            let width = Self.width(&random)
            let order = Self.order(&random)
            let on = KeyboardRows.letters(order: order, capitals: true)
            let off = KeyboardRows.letters(order: order, capitals: false)
            #expect(!off.joined().contains { $0.slot == .shift })
            #expect(on.joined().count { $0.slot == .shift } == 1)
            for (rowOn, rowOff) in zip(on, off) {
                let spansOn = RowLayout.spans(for: rowOn, width: width)
                #expect(spansOn == RowLayout.spans(for: rowOff, width: width), "seed \(seed)")
                #expect(rowOn.map(\.slot).filter { $0 != .shift } == rowOff.map(\.slot).filter { $0 != .blank })
            }
        }
    }

    @Test(arguments: KeyOrder.allCases, [false, true])
    func `every letter has one tile, in the order's rows`(order: KeyOrder, capitals: Bool) {
        let letters = KeyboardRows.letters(order: order, capitals: capitals).map { row in
            row.compactMap { key -> Character? in
                if case .letter(let letter) = key.slot { return letter }
                return nil
            }
        }
        #expect(letters == order.rows)
    }
}

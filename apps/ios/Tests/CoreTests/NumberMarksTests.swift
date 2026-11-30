import Testing

@testable import MontessoriCore

/// ENG-2533 (#29): the 0 key's numeral sat lower than 1 to 9, because only digits with marks kept room under the
/// numeral. Every digit key keeps the same room, and every digit's marks fit in it.
struct NumberMarksTests {
    static let digits = Array(0...9)

    @Test(arguments: NumberStyle.allCases)
    func `every digit's marks fit the room under its numeral`(style: NumberStyle) {
        for digit in Self.digits {
            #expect(style.marksHeight(for: digit) <= style.roomUnderNumeral, "\(style) \(digit)")
        }
    }

    @Test(arguments: NumberStyle.allCases)
    func `the room is no taller than the tallest marks`(style: NumberStyle) {
        let tallest = Self.digits.map { style.marksHeight(for: $0) }.max()!
        #expect(style.roomUnderNumeral == tallest)
    }

    @Test(arguments: NumberStyle.allCases.filter { $0 != .plain })
    func `zero has no marks but keeps their room`(style: NumberStyle) {
        #expect(style.marksHeight(for: 0) == 0)
        #expect(style.roomUnderNumeral > 0)
        #expect(style.roomUnderNumeral == (1...9).map { style.marksHeight(for: $0) }.max())
    }

    @Test func `beads stack in rows of five`() {
        forAll(50) { random, seed in
            let digit = Int.random(in: 1...9, using: &random)
            let rows = digit > NumberStyle.beadsPerRow ? 2.0 : 1.0
            let height = rows * NumberStyle.beadSize + (rows - 1) * NumberStyle.beadGap
            #expect(NumberStyle.beads.marksHeight(for: digit) == height, "seed \(seed), \(digit)")
        }
    }

    @Test func `digits outside 0 to 9 have no marks`() {
        forAll(50) { random, seed in
            let digit =
                Bool.random(using: &random)
                ? Int.random(in: -100...(-1), using: &random) : Int.random(in: 10...100, using: &random)
            for style in NumberStyle.allCases {
                #expect(style.marksHeight(for: digit) == 0, "seed \(seed), \(style) \(digit)")
            }
        }
    }
}


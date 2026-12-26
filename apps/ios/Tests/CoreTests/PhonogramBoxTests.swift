import Testing

@testable import MontessoriCore

struct PhonogramBoxTests {
    @Test func `every team in the box is there once, and on a long press too`() {
        let box = Phonograms.box.flatMap { $0 }
        #expect(Set(box).count == box.count)
        for team in box { #expect(Phonograms.byLetter[team.first!]?.contains(team) == true, "\(team)") }
    }

    @Test func `shift and delete stay where they are on the letters, and the rows match`() {
        forAll { random, seed in
            let width = KeyRowsTests.width(&random)
            let order = KeyRowsTests.order(&random)
            let capitals = Bool.random(using: &random)
            let numberRow = Bool.random(using: &random)
            let letters = KeyboardRows.letters(order: order, capitals: capitals, numberRow: numberRow)
            let box = KeyboardRows.phonograms(order: order, capitals: capitals, numberRow: numberRow)
            #expect(box.count == letters.count, "seed \(seed)")
            for slot in [KeySlot.delete, capitals ? .shift : .blank] {
                let before = KeyRowsTests.span(of: slot, in: letters.last!, width: width)!
                let after = KeyRowsTests.span(of: slot, in: box.last!, width: width)!
                #expect(near(before.x, after.x) && near(before.width, after.width), "seed \(seed), \(slot)")
            }
            for row in box {
                let spans = RowLayout.spans(for: row, width: width)
                #expect(near(spans.first!.x, 0) && near(spans.last!.maxX, width), "seed \(seed)")
            }
        }
    }

    @Test func `the split box keeps every team, and no half overflows`() {
        for row in KeyboardRows.phonograms(order: .abc, capitals: true) {
            let (left, right) = KeyboardRows.split(row)
            let teams = (left + right).compactMap { key -> String? in
                if case .team(let team) = key.slot { return team }
                return nil
            }
            #expect(Phonograms.box.contains(teams))
            for half in [left, right] {
                #expect(RowLayout.spans(for: half, width: 230, columns: 5).last!.maxX <= 230.001)
            }
        }
    }

    @Test func `its key sits before space in text fields only, and space stays the widest key`() {
        for globe in [false, true] {
            for dismiss in [false, true] {
                let row = KeyboardRows.bottom(globe: globe, dismiss: dismiss, phonograms: true)
                let at = row.firstIndex { $0.slot == .space }!
                #expect(row[at - 1].slot == .phonograms)
                #expect(row.map(\.weight).reduce(0, +) <= 10)
                #expect(row.allSatisfy { $0.weight <= row[at].weight })
                for field in [FieldKind.email, .web, .number] {
                    let other = KeyboardRows.bottom(globe: globe, field: field, dismiss: dismiss, phonograms: true)
                    #expect(other == KeyboardRows.bottom(globe: globe, field: field, dismiss: dismiss))
                }
            }
        }
    }
}

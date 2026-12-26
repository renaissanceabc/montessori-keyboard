import Testing

@testable import MontessoriCore

/// VoiceOver and Voice Control know a key only by its name, so every mark the keyboard can show needs one in words.
struct SpokenNamesTests {
    /// Every mark on any layer, order, screen and field.
    static var marks: Set<String> {
        var rows: [[RowKey]] = []
        for order in KeyOrder.allCases {
            rows += KeyboardRows.numbers(order: order, numberRow: false)
            rows += KeyboardRows.numbers(order: order, numberRow: true)
        }
        for field in [FieldKind.text, .number, .email, .web] {
            rows.append(KeyboardRows.bottom(globe: true, field: field, dismiss: true))
        }
        return Set(
            rows.joined().flatMap { key -> [String] in
                switch key.slot {
                case .mark(let mark): [mark]
                case .marks(let marks): marks
                default: []
                }
            })
    }

    @Test func `every mark on the keyboard has a name in words`() {
        #expect(!Self.marks.isEmpty)
        for mark in Self.marks {
            #expect(MarkNames.spoken(mark) != mark, "\(mark) has no name")
            #expect(MarkNames.all(for: mark).allSatisfy { $0.allSatisfy { $0.isLetter || $0 == " " } }, "\(mark)")
        }
    }

    @Test func `no two marks answer to the same name`() {
        let all = MarkNames.names.values.joined()
        #expect(Set(all).count == all.count)
    }

    @Test func `curly quotes go by the straight ones' names`() {
        #expect(MarkNames.spoken("\u{2019}") == "apostrophe")
        #expect(MarkNames.spoken("\u{201C}") == "quotation mark")
    }

    @Test func `typing, deleting and swapping are spoken`() {
        #expect(TypingEcho.spoken(from: "ca", to: "cat") == "t")
        #expect(TypingEcho.spoken(from: "", to: "sh") == "sh")
        #expect(TypingEcho.spoken(from: "cat", to: "cat ") == "space")
        #expect(TypingEcho.spoken(from: "cat", to: "cat\n") == "new line")
        #expect(TypingEcho.spoken(from: "cat", to: "cat.") == "period")
        #expect(TypingEcho.spoken(from: "cat", to: "ca") == "t deleted")
        #expect(TypingEcho.spoken(from: "a", to: "") == "a deleted")
        #expect(TypingEcho.spoken(from: "the cat", to: "") == "Cleared")
        #expect(TypingEcho.spoken(from: "the cat", to: "the hat") == "hat")
        #expect(TypingEcho.spoken(from: "cat", to: "cat") == nil)
    }

    @Test func `a key is still spoken once a long page drops letters from its front`() {
        let page = "we went to the farm and saw a red hen"
        for (typed, spoken) in [("s", "s"), ("sh", "sh"), (" ", "space")] {
            #expect(TypingEcho.spoken(from: page, to: String((page + typed).suffix(page.count))) == spoken)
        }
        #expect(TypingEcho.spoken(from: page, to: page.dropLast(3) + "pen") == "pen")
    }
}

import Testing

@testable import MontessoriCore

struct PlaceValueTests {
    static func places(_ text: String) -> [PlaceValue?] { PlaceValue.number(before: text).map(\.place) }

    @Test func `units are green, tens blue, hundreds red, and thousands start over`() {
        #expect(Self.places("7") == [.units])
        #expect(Self.places("342") == [.hundreds, .tens, .units])
        #expect(Self.places("5342") == [.units, .hundreds, .tens, .units])
        #expect(Self.places("5,342") == [.units, nil, .hundreds, .tens, .units])
    }

    @Test(arguments: ["I have 42", "$42", "(42", "3 + 42", "\n42"])
    func `only the number before the cursor counts`(text: String) {
        #expect(String(PlaceValue.number(before: text).map(\.character)) == "42")
    }

    @Test(arguments: [
        "", "cat", "42 ", "3.14", "10:30", "1/2", "a4", "4a", "1,2", "12,34", "1,", "1234,567", "12345678", "٣",
    ])
    func `anything but a whole number shows nothing`(text: String) {
        #expect(PlaceValue.number(before: text).isEmpty, "\(text)")
    }

    @Test func `a number and a word are never both before the cursor`() {
        // The strip shows one or the other, so a number never takes a rhyme's place.
        forAll { random, seed in
            let text = String((0..<6).map { _ in Array("ab1 9,.").randomElement(using: &random)! })
            #expect(PlaceValue.number(before: text).isEmpty || TrailingWord(before: text) == nil, "seed \(seed)")
        }
    }
}

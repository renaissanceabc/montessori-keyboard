import Foundation

/// A digit's place in a number. Montessori materials color places green, blue and red, and start over at each
/// thousand: the thousands are green again, like the units.
public enum PlaceValue: Sendable, CaseIterable {
    case units
    case tens
    case hundreds

    /// The place this many digits from the right: 0 is units.
    public init(fromRight index: Int) {
        self = Self.allCases[index % Self.allCases.count]
    }

    /// One character of a typed number. A comma has no place.
    public struct Digit: Equatable, Sendable {
        public let character: Character
        public let place: PlaceValue?
    }

    /// The most digits the strip has room for: up to 9,999,999.
    public static let longest = 7

    /// The whole number just before the cursor, each digit with its place, or empty when there isn't one. Decimals,
    /// times, dates and digits inside a word have no whole-number places, and commas have to group thousands.
    public static func number(before text: String) -> [Digit] {
        let run = String(text.reversed().prefix { !$0.isWhitespace }.reversed())
        let number = run.drop { "$(+-=×÷".contains($0) }
        guard let last = number.last, isDigit(last), number.allSatisfy({ isDigit($0) || $0 == "," }) else { return [] }
        let count = number.count(where: isDigit)
        guard count <= longest, commasGroup(number) else { return [] }
        var left = count
        return number.map { character in
            guard isDigit(character) else { return Digit(character: character, place: nil) }
            left -= 1
            return Digit(character: character, place: PlaceValue(fromRight: left))
        }
    }

    private static func isDigit(_ character: Character) -> Bool { ("0"..."9").contains(character) }

    /// No commas at all, or one before every three digits.
    private static func commasGroup(_ number: Substring) -> Bool {
        let groups = number.split(separator: ",", omittingEmptySubsequences: false)
        guard groups.count > 1, let first = groups.first else { return true }
        return (1...3).contains(first.count) && groups.dropFirst().allSatisfy { $0.count == 3 }
    }
}

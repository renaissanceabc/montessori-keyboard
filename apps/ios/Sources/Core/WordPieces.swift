import Foundation

/// The word mat's tiles for a word: one letter each, except a phonogram team the child typed from the popup, which
/// stays one tile ("sh" in "ship"), as in the moveable alphabet's phonogram box.
///
/// The keyboard only sees text, so it can't tell later which letters came in as a team. It carries the tiles from
/// one keystroke to the next instead: whatever the new word still starts or ends with keeps its tiles, the team
/// just typed becomes one, and anything else is single letters.
public enum WordPieces {
    /// A team typed into the word: its text and the letter offset it starts at in the new word.
    public struct Typed: Equatable, Sendable {
        public let team: String
        public let offset: Int

        public init(team: String, offset: Int) {
            self.team = team
            self.offset = offset
        }
    }

    /// The tiles for `word`, carried over from `old` (the tiles of the word before) and with `typed` as one tile
    /// when it sits where it says. Always joins back to `word`.
    public static func split(_ word: String, keeping old: [String], typed: Typed? = nil) -> [String] {
        let letters = Array(word)
        if let typed {
            let team = Array(typed.team)
            let end = typed.offset + team.count
            if team.count > 1, typed.offset >= 0, end <= letters.count, Array(letters[typed.offset..<end]) == team {
                return carry(letters[..<typed.offset], old: old) + [typed.team] + carry(letters[end...], old: old)
            }
        }
        return carry(letters[...], old: old)
    }

    /// Keeps the old tiles the letters start with, then the ones they end with; the rest are single letters.
    static func carry(_ letters: ArraySlice<Character>, old: [String]) -> [String] {
        let letters = Array(letters)
        var head: [String] = []
        var headCount = 0
        for piece in old {
            let chars = Array(piece)
            guard headCount + chars.count <= letters.count,
                Array(letters[headCount..<headCount + chars.count]) == chars
            else { break }
            head.append(piece)
            headCount += chars.count
        }
        var tail: [String] = []
        var tailCount = 0
        for piece in old.dropFirst(head.count).reversed() {
            let chars = Array(piece)
            let end = letters.count - tailCount
            guard headCount + tailCount + chars.count <= letters.count,
                Array(letters[(end - chars.count)..<end]) == chars
            else { break }
            tail.insert(piece, at: 0)
            tailCount += chars.count
        }
        let middle = letters[headCount..<(letters.count - tailCount)].map(String.init)
        return head + middle + tail
    }
}

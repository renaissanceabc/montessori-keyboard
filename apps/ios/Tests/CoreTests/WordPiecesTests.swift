import Testing

@testable import MontessoriCore

struct WordPiecesTests {
    @Test func `a typed team becomes one tile where it was typed`() {
        #expect(WordPieces.split("sh", keeping: [], typed: .init(team: "sh", offset: 0)) == ["sh"])
        let cash = WordPieces.split("cash", keeping: ["c", "a"], typed: .init(team: "sh", offset: 2))
        #expect(cash == ["c", "a", "sh"])
        let ship = WordPieces.split("ship", keeping: ["s", "i", "p"], typed: .init(team: "sh", offset: 0))
        #expect(ship == ["sh", "i", "p"])
    }

    @Test func `tiles carry over while the word keeps them`() {
        #expect(WordPieces.split("shi", keeping: ["sh"]) == ["sh", "i"])
        #expect(WordPieces.split("shap", keeping: ["sh", "i", "p"]) == ["sh", "a", "p"])
        #expect(WordPieces.split("s", keeping: ["sh"]) == ["s"])
        #expect(WordPieces.split("cat", keeping: ["sh", "i", "p"]) == ["c", "a", "t"])
    }

    @Test func `a team that isn't where it says is ignored`() {
        #expect(WordPieces.split("cat", keeping: [], typed: .init(team: "sh", offset: 1)) == ["c", "a", "t"])
        #expect(WordPieces.split("", keeping: ["sh"], typed: .init(team: "sh", offset: 0)) == [])
    }

    @Test(arguments: ["", "a", "ship", "Thigh", "catch"])
    func `the tiles always spell the word`(word: String) {
        let olds: [[String]] = [[], ["sh"], ["th", "igh"], ["c", "a", "tch"], ["a"], ["ship"]]
        for old in olds {
            for offset in -1...word.count {
                for team in ["sh", "igh", "tch", "a"] {
                    let pieces = WordPieces.split(word, keeping: old, typed: .init(team: team, offset: offset))
                    #expect(pieces.joined() == word)
                    #expect(pieces.allSatisfy { !$0.isEmpty })
                }
            }
        }
    }
}

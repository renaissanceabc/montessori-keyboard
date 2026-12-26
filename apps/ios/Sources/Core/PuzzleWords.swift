import Foundation

/// Words that can't be spelled by sounding them out (the, was, said). The strip can offer the ones that start the way
/// the word being typed does, so a child finds "said" from its s.
public enum PuzzleWords {
    /// Most common first, since the strip only has room for the first few that fit.
    public static let words = [
        "the", "to", "you", "was", "of", "he", "she", "said", "they", "we", "are", "be", "have", "his", "is", "as",
        "do", "me", "one", "what", "were", "there", "your", "their", "some", "who", "where", "would", "could", "come",
        "has", "many", "does", "from", "here", "put", "very", "any", "two", "other", "know", "want", "because",
        "again", "give", "live", "little", "water", "people", "mother", "father", "brother", "friend", "love", "once",
        "only", "been", "done", "gone", "should", "walk", "talk", "eye", "buy", "school", "month", "nothing", "eight",
        "laugh", "enough", "beautiful", "answer", "island", "listen", "castle",
    ]

    /// Puzzle words longer than `start` that begin with it, in either case. Empty before anything is typed.
    public static func starting(with start: String, limit: Int = 3) -> [String] {
        let lower = start.lowercased()
        guard !lower.isEmpty else { return [] }
        return Array(words.lazy.filter { $0.count > lower.count && $0.hasPrefix(lower) }.prefix(limit))
    }
}

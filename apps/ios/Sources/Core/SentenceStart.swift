import Foundation

/// Where a sentence starts, for the automatic capital, as Apple's keyboard decides it.
public enum SentenceStart {
    /// Whether the next letter starts a sentence: with nothing before it, on a new line, or after a space that
    /// follows . ! or ? (and any quote or bracket closing after them). "3.5" and "a.m" don't, having no space.
    public static func isNext(after text: String) -> Bool {
        let rest = text.reversed().drop { $0 == " " }
        guard let last = rest.first else { return true }
        if last.isNewline { return true }
        guard rest.count < text.count else { return false }
        return rest.first { !"\"'”’)]}".contains($0) }.map { ".!?…".contains($0) } ?? false
    }
}

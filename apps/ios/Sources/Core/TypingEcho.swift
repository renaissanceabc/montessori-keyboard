import Foundation

/// What VoiceOver says when the page in the app changes. iOS echoes typing in a real text field by itself, but the Pad
/// and the Settings preview only draw their text, so a key there would otherwise be silent.
public enum TypingEcho {
    /// What was typed or deleted between two versions of the page, or nil if nothing changed.
    public static func spoken(from old: String, to new: String) -> String? {
        guard old != new else { return nil }
        if new.isEmpty { return old.count == 1 ? name(old) + " deleted" : "Cleared" }
        if new.hasPrefix(old) { return name(String(new.dropFirst(old.count))) }
        if old.hasPrefix(new) { return name(String(old.dropFirst(new.count))) + " deleted" }
        // The Settings preview keeps only the end of a long page, so there a key also pushes letters off the front.
        if old.count > 20 {
            for dropped in 1...4 where new.hasPrefix(old.dropFirst(dropped)) {
                return name(String(new.dropFirst(old.count - dropped)))
            }
        }
        // A rhyme or a changed letter: the word as it reads now.
        return new.split(whereSeparator: \.isWhitespace).last.map(String.init)
    }

    private static func name(_ text: String) -> String {
        switch text {
        case " ": "space"
        case "\n": "new line"
        default: MarkNames.spoken(text)
        }
    }
}

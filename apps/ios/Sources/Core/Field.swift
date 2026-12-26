import Foundation

/// What kind of text the field takes, as Apple's keyboard reads it from the field's keyboard type.
public enum FieldKind: Sendable, Equatable {
    case text
    /// Digits only (a number, phone or code field): the keyboard opens on 123.
    case number
    /// An email address: @ and . sit beside space.
    case email
    /// A web address: / and . sit beside space.
    case web

    /// The marks this field puts beside space, so nobody has to dig for them on 123.
    public var bottomMarks: [String] {
        switch self {
        case .email: ["@", "."]
        case .web: ["/", "."]
        case .text, .number: []
        }
    }
}

/// What return does in this field, shown as an icon rather than Apple's word, since many children can't read yet.
public enum ReturnLook: Sendable, Equatable {
    /// A new line: the bent arrow.
    case newline
    /// Search: a magnifier.
    case search
    /// Send: an arrow pointing up.
    case send
    /// Go, join, route: an arrow pointing right.
    case go
    /// Done, next, continue: a check.
    case done

    public var accessibilityLabel: String {
        switch self {
        case .newline: "Return"
        case .search: "Search"
        case .send: "Send"
        case .go: "Go"
        case .done: "Done"
        }
    }
}

/// The traits of the field the keyboard is typing into that change the keyboard.
public struct FieldTraits: Sendable, Equatable {
    public var kind: FieldKind
    public var returnLook: ReturnLook
    /// Curly quotes and apostrophes, as Apple's keyboard types unless the field turns them off. Never in number,
    /// email or web fields, where a curly mark would break what's typed.
    public var smartQuotes: Bool

    /// Whether a sentence may start with an automatic capital: only in a text field that hasn't turned capitals off.
    public var sentenceCapitals: Bool

    public init(
        kind: FieldKind = .text, returnLook: ReturnLook = .newline, smartQuotes: Bool = true,
        sentenceCapitals: Bool = true
    ) {
        self.kind = kind
        self.returnLook = returnLook
        self.smartQuotes = smartQuotes && kind == .text
        self.sentenceCapitals = sentenceCapitals && kind == .text
    }
}

/// Apple's smart quotes: a straight ' or " becomes curly, opening after a space, the start of the text or an opening
/// bracket, and closing anywhere else. So don't, it's and the kids' all get ’, and 'hi' gets ‘hi’.
public enum SmartQuotes {
    public static func curl(_ mark: String, after before: String) -> String {
        let opens = before.last.map { $0.isWhitespace || "([{“‘".contains($0) } ?? true
        switch mark {
        case "'": return opens ? "\u{2018}" : "\u{2019}"
        case "\"": return opens ? "\u{201C}" : "\u{201D}"
        default: return mark
        }
    }
}

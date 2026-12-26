import Foundation

/// The words for a punctuation mark: what VoiceOver says for its key, and what Voice Control answers to. A key named
/// "." can't be tapped by saying "tap period", and VoiceOver may stay silent on it, depending on its punctuation setting.
public enum MarkNames {
    /// The first name is the one spoken; Voice Control takes any of them.
    static let names: [String: [String]] = [
        "-": ["hyphen", "dash", "minus"],
        "/": ["slash", "forward slash"],
        ":": ["colon"],
        ";": ["semicolon"],
        "(": ["left parenthesis", "open parenthesis"],
        ")": ["right parenthesis", "close parenthesis"],
        "$": ["dollar sign", "dollar"],
        "&": ["ampersand", "and sign"],
        "@": ["at sign", "at"],
        ".": ["period", "full stop", "dot"],
        ",": ["comma"],
        "?": ["question mark"],
        "!": ["exclamation mark", "exclamation point"],
        "'": ["apostrophe", "single quote"],
        "\"": ["quotation mark", "double quote", "quote"],
        "#": ["number sign", "hash", "pound sign"],
        "%": ["percent sign", "percent"],
        "+": ["plus sign", "plus"],
        "=": ["equals sign", "equals"],
        "*": ["asterisk", "star"],
        "_": ["underscore"],
        "<": ["less than sign", "less than"],
        ">": ["greater than sign", "greater than"],
    ]

    /// Every name a mark goes by, the spoken one first. Anything that isn't a known mark goes by itself.
    public static func all(for mark: String) -> [String] { names[straight(mark)] ?? [mark] }

    /// What VoiceOver says for a mark.
    public static func spoken(_ mark: String) -> String { all(for: mark)[0] }

    /// Curly quotes go by the names of the straight ones they're typed with.
    private static func straight(_ mark: String) -> String {
        switch mark {
        case "\u{2018}", "\u{2019}": "'"
        case "\u{201C}", "\u{201D}": "\""
        default: mark
        }
    }
}

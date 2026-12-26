import MontessoriCore
import UIKit

extension FieldTraits {
    /// Reads a field's traits as the text document proxy reports them. A trait the field doesn't set reads as plain
    /// text with a new line on return.
    public init(
        keyboardType: UIKeyboardType?, returnKeyType: UIReturnKeyType?, smartQuotesType: UITextSmartQuotesType? = nil,
        autocapitalizationType: UITextAutocapitalizationType? = nil
    ) {
        let kind: FieldKind =
            switch keyboardType ?? .default {
            case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad, .numbersAndPunctuation: .number
            case .emailAddress: .email
            case .URL, .webSearch: .web
            default: .text
            }
        let look: ReturnLook =
            switch returnKeyType ?? .default {
            case .search, .google, .yahoo: .search
            case .send: .send
            case .go, .join, .route: .go
            case .done, .next, .continue, .emergencyCall: .done
            default: .newline
            }
        self.init(
            kind: kind, returnLook: look, smartQuotes: smartQuotesType != .no,
            // Spelled out: a bare .none would be the optional's.
            sentenceCapitals: autocapitalizationType != UITextAutocapitalizationType.none)
    }
}

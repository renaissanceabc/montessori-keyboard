import Foundation

/// Maple in light mode, walnut in dark.
public enum TrayLook: Sendable, CaseIterable {
    case maple
    case walnut

    /// What a text field asks of the keyboard (`UIKeyboardAppearance`).
    public enum FieldAsks: Sendable, CaseIterable {
        case standard
        case light
        case dark
    }

    /// The keyboard's look in a host app. iOS draws its panel behind the tray in the host's style, so a dark host
    /// always gets walnut, even when its field asks for a light keyboard; a field that asks for dark gets it too.
    public static func keyboard(field: FieldAsks, hostIsDark: Bool) -> TrayLook {
        field == .dark || hostIsDark ? .walnut : .maple
    }
}

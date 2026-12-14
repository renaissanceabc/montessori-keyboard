import Foundation

/// Settings live in the App Group's defaults, so the keyboard sees what the app saved.
/// Only the app writes them. (A keyboard without Full Access can't write the shared container, so nothing the keyboard
/// wrote could tell the app that Full Access is off.)
public struct SettingsStore: Sendable {
    public static let appGroup = "group.com.renaissance.montessorikeyboard"
    static let settingsKey = "keyboardSettings"

    private let suiteName: String?

    /// `suiteName: nil` uses standard defaults (tests and previews).
    public init(suiteName: String? = SettingsStore.appGroup) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func load() -> KeyboardSettings {
        guard let data = defaults.data(forKey: Self.settingsKey),
            let settings = try? JSONDecoder().decode(KeyboardSettings.self, from: data)
        else { return KeyboardSettings() }
        return settings
    }

    public func save(_ settings: KeyboardSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.settingsKey)
    }
}

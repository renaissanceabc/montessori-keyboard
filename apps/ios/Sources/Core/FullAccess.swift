import Foundation

/// What the app knows about Allow Full Access. The app can't read it: only the keyboard can, through `hasFullAccess`.
/// So the keyboard reports each time it shows, and the app goes by whichever happened last: the keyboard showing with
/// Full Access, showing without it, or the person going to Settings, where they may have changed it.
public enum FullAccess: Sendable, Equatable {
    case on, off, unknown

    /// The latest of the three events decides. Nothing heard yet is `unknown`.
    public static func judge(on: Date?, off: Date?, settingsTrip: Date?) -> FullAccess {
        let events: [(Date, FullAccess)] = [
            on.map { ($0, .on) }, off.map { ($0, .off) }, settingsTrip.map { ($0, .unknown) },
        ].compactMap { $0 }
        return events.max { $0.0 < $1.0 }?.1 ?? .unknown
    }
}

/// The keyboard's report. With Full Access it writes the time into the App Group (it can't write there without it),
/// and either way it posts a Darwin notification, which reaches the app straight away while the app is running.
public struct FullAccessReport: Sendable {
    public static let onNote = "com.renaissance.montessorikeyboard.fullAccess.on"
    public static let offNote = "com.renaissance.montessorikeyboard.fullAccess.off"
    static let key = "fullAccessOnAt"

    private let suiteName: String?

    /// `suiteName: nil` uses standard defaults (tests).
    public init(suiteName: String? = SettingsStore.appGroup) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    /// The last time the keyboard showed with Full Access.
    public var onAt: Date? { defaults.object(forKey: Self.key) as? Date }

    /// Called by the keyboard each time it shows.
    public func keyboardShowed(hasFullAccess: Bool, now: Date = .now) {
        if hasFullAccess { defaults.set(now, forKey: Self.key) }
        let name = hasFullAccess ? Self.onNote : Self.offNote
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }
}

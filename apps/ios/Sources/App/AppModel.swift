import MontessoriCore
import Observation
import SwiftUI
import UIKit

/// The app's state: the settings it shares with the keyboard, whether setup is done, and whether the keyboard is on.
@MainActor
@Observable
final class AppModel {
    static let keyboardBundleID = "com.renaissance.montessorikeyboard.keyboard"

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let defaults: UserDefaults

    var settings: KeyboardSettings {
        didSet { if settings != oldValue { store.save(settings) } }
    }

    var onboarded: Bool {
        didSet { defaults.set(onboarded, forKey: "onboarded") }
    }

    /// Past the grown-ups gate in this visit.
    var unlocked = false
    private(set) var keyboardEnabled = false
    /// See `FullAccess`: on once the keyboard shows with it, unknown again after a trip to Settings.
    private(set) var fullAccess = FullAccess.unknown
    @ObservationIgnored private let report = FullAccessReport()

    init(store: SettingsStore = SettingsStore(), defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        settings = store.load()
        onboarded = defaults.bool(forKey: "onboarded")
        refreshStatus()
        listenToKeyboard()
    }

    /// Re-checks the keyboard after a trip to Settings, and each time the app comes back.
    func refreshStatus() {
        keyboardEnabled = Self.isKeyboardEnabled()
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-fullAccess"), args.indices.contains(index + 1) {
            fullAccess = args[index + 1] == "on" ? .on : .unknown
            return
        }
        #endif
        let onAt = [report.onAt, date("fullAccessOnAt")].compactMap { $0 }.max()
        fullAccess = FullAccess.judge(on: onAt, off: date("fullAccessOffAt"), settingsTrip: date("settingsTripAt"))
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        // Full Access may change there; until the keyboard shows again, the app can't tell which way.
        defaults.set(Date.now, forKey: "settingsTripAt")
        UIApplication.shared.open(url)
        refreshStatus()
    }

    private func date(_ key: String) -> Date? { defaults.object(forKey: key) as? Date }

    /// The keyboard posts a Darwin notification each time it shows (`FullAccessReport`). While the app runs, that
    /// updates the card at once, even when the keyboard shows in the app's own text field.
    private func listenToKeyboard() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in [FullAccessReport.onNote, FullAccessReport.offNote] {
            CFNotificationCenterAddObserver(
                center, observer,
                { _, observer, name, _, _ in
                    guard let observer, let name else { return }
                    let on = (name.rawValue as String) == FullAccessReport.onNote
                    let model = Unmanaged<AppModel>.fromOpaque(observer).takeUnretainedValue()
                    Task { @MainActor in model.keyboardShowed(fullAccess: on) }
                }, name as CFString, nil, .deliverImmediately)
        }
    }

    private func keyboardShowed(fullAccess on: Bool) {
        defaults.set(Date.now, forKey: on ? "fullAccessOnAt" : "fullAccessOffAt")
        refreshStatus()
    }

    /// Whether Montessori Keyboard is in the person's list of keyboards.
    private static func isKeyboardEnabled() -> Bool {
        #if DEBUG
        // `-keyboard on` or `-keyboard off`, for screenshots of either state.
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-keyboard"), args.indices.contains(index + 1) {
            return args[index + 1] == "on"
        }
        #endif
        if let keyboards = UserDefaults.standard.array(forKey: "AppleKeyboards") as? [String],
            keyboards.contains(keyboardBundleID)
        {
            return true
        }
        let selector = NSSelectorFromString("identifier")
        return UITextInputMode.activeInputModes.contains { mode in
            guard mode.responds(to: selector) else { return false }
            return (mode.value(forKey: "identifier") as? String) == keyboardBundleID
        }
    }
}

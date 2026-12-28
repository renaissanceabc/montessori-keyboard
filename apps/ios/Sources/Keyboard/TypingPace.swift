import UIKit

/// Keeps the screen updating at its fastest while someone types. iOS hands touches over and draws in step with screen
/// updates, and lets those slow down whenever little moves, so on a 120 Hz iPhone each key waited longer than it had
/// to. It eases off a moment after the last key, since updating flat out uses battery.
/// (On iPhone this also needs `CADisableMinimumFrameDurationOnPhone` in Info.plist.)
@MainActor
final class TypingPace {
    /// Longer than the pause between two keys, even a child's.
    static let linger: Duration = .seconds(2)

    private let link: UIUpdateLink
    private var rest: Task<Void, Never>?

    init(view: UIView) {
        link = UIUpdateLink(view: view)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.requiresContinuousUpdates = true
        // Shows a lit key one update sooner. A frame that isn't ready in time is dropped, so watch for hitches.
        link.wantsImmediatePresentation = true
        link.isEnabled = false
    }

    /// A finger landed on a key.
    func keyDown() {
        link.isEnabled = true
        rest?.cancel()
        rest = Task { [weak self] in
            try? await Task.sleep(for: Self.linger)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    /// Eases off now: the keyboard is going away.
    func stop() {
        rest?.cancel()
        rest = nil
        link.isEnabled = false
    }
}

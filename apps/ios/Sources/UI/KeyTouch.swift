import MontessoriCore
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// UIKit delivers the press and release directly. SwiftUI still draws and exposes each key.
struct KeyTouch: UIGestureRecognizerRepresentable {
    var onDown: () -> Void
    /// The finger moved, in the keyboard's coordinate space (`KeyboardView.space`).
    var onMove: (CGPoint) -> Void
    var onUp: () -> Void
    /// The system took the touch, or the key went away.
    var onCancel: () -> Void

    func makeUIGestureRecognizer(context: Context) -> KeyTouchRecognizer {
        let recognizer = KeyTouchRecognizer()
        update(recognizer)
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: KeyTouchRecognizer, context: Context) {
        update(recognizer)
    }

    func handleUIGestureRecognizerAction(_ recognizer: KeyTouchRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        onMove(context.converter.location(in: .named(KeyboardView.space)))
    }

    private func update(_ recognizer: KeyTouchRecognizer) {
        recognizer.onDown = onDown
        recognizer.onUp = onUp
        recognizer.onCancel = onCancel
    }
}

/// Follows the first finger on a key from the moment it lands. Down, up and cancel are called from the touch itself
/// rather than as the recognizer's action, which UIKit can hold back while other gestures make up their minds.
final class KeyTouchRecognizer: UIGestureRecognizer {
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    var onCancel: () -> Void = {}
    private var finger: UITouch?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // One finger a key: a second one on the same key does nothing.
        var others = touches
        if finger == nil, let first = others.popFirst() {
            finger = first
            onDown()
            state = .began
        }
        others.forEach { ignore($0, for: event) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if follows(touches) { state = .changed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard follows(touches) else { return }
        finger = nil
        onUp()
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard follows(touches) else { return }
        finger = nil
        onCancel()
        state = .cancelled
    }

    /// UIKit is done with this touch. If it never said how it ended, it was taken away, so no key stays stuck down.
    override func reset() {
        super.reset()
        guard finger != nil else { return }
        finger = nil
        onCancel()
    }

    override func location(in view: UIView?) -> CGPoint {
        finger?.location(in: view) ?? super.location(in: view)
    }

    // Two thumbs press two keys at once, so no key's touch ever rules out another's, or gives way to one.
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    private func follows(_ touches: Set<UITouch>) -> Bool {
        finger.map(touches.contains) ?? false
    }
}

/// The painted tiles keep their spacing. Adjacent touch targets meet halfway across each gap.
struct KeyFaceInsets: ViewModifier {
    @Environment(\.keyRowGap) private var gap

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, RowLayout.spacing / 2)
            .padding(.vertical, gap / 2)
            .contentShape(Rectangle())
    }
}

extension EnvironmentValues {
    @Entry var keyRowGap: CGFloat = 0
}

/// Only the original key owns the finger. A slide can light another letter without transferring
/// its recognizer, starting a second hold timer or clicking again.
@MainActor @Observable
final class LetterTarget {
    var highlighted = false
}

struct LetterFrame: Equatable {
    var letter: Character?
    var rect: CGRect
}

@MainActor
final class LetterMap {
    struct Entry {
        let letter: Character
        let frame: CGRect
        let target: LetterTarget
    }

    private var keys: [UUID: Entry] = [:]

    func update(_ id: UUID, geometry: LetterFrame, target: LetterTarget) {
        keys[id] = geometry.letter.map { Entry(letter: $0, frame: geometry.rect, target: target) }
    }

    func remove(_ id: UUID) { keys[id] = nil }

    /// A slide must enter the next tile by a few points. A thumb rolling across
    /// the edge or into the gutter should keep the previous letter.
    func letter(at point: CGPoint) -> Entry? {
        keys.values.first { $0.frame.insetBy(dx: 3, dy: 4).contains(point) }
    }
}

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A key's touch, straight from UIKit. SwiftUI's `DragGesture(minimumDistance: 0)` can report a finger late on a real
/// iPhone with iOS 27, most of all near the bottom of the screen (developer.apple.com/forums/thread/846105 and 861647),
/// and never in the simulator. This recognizer hears of the finger first, before any other gesture has to give way, and
/// tells the key at once.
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

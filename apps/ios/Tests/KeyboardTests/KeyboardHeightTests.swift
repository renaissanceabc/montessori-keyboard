import MontessoriCore
import SwiftUI
import Testing

@testable import MontessoriUI

/// The extension asks iOS for `KeyboardView.height(for:)` before it draws. If the view comes out shorter, the hosting
/// view centers it and leaves blank panel above and below the keys. ENG-3297: an empty strip took no room, so the
/// keyboard sat 22pt down from its window's top and 22pt up from its bottom whenever there was nothing to rhyme.
@MainActor
struct KeyboardHeightTests {
    @Test(arguments: StripMode.allCases, [false, true])
    func `the keyboard is as tall as the height it asks for, with or without text`(strip: StripMode, typed: Bool) {
        var text = typed ? "cat" : ""
        var settings = KeyboardSettings()
        settings.strip = strip
        let host = KeyboardHost(
            insert: { text += $0 },
            deleteBackward: { if !text.isEmpty { text.removeLast() } },
            textBeforeCursor: { text },
            canSpeak: false
        )
        let model = KeyboardModel(settings: settings, host: host)
        model.refresh()
        let controller = UIHostingController(rootView: KeyboardView(model: model, systemBackdrop: true))
        let size = controller.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
        #expect(abs(size.height - KeyboardView.height(for: settings)) < 0.5)
    }

    /// ENG-3426: on iPhone the keyboard is Apple's height, so switching between them never jumps, with keys Apple's
    /// height (43pt).
    @Test func `on iPhone the keyboard is Apple's height with Apple's keys`() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        #expect(KeyboardView.tileHeight == 43)
        #expect(abs(KeyboardView.height(for: KeyboardSettings()) - 252) < 0.01)
    }
}

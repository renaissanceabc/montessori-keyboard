import MontessoriCore
import MontessoriUI
import SwiftUI
import UIKit

/// The keyboard extension. It hosts the shared SwiftUI keyboard over the text document proxy, reads the
/// settings the app saved in the App Group, and plays sounds only when it has Full Access.
final class KeyboardViewController: UIInputViewController {
    private let store = SettingsStore()
    private let fullAccessReport = FullAccessReport()
    private var model: KeyboardModel?
    private var host: UIHostingController<AnyView>?
    private var heightConstraint: NSLayoutConstraint?
    /// The keys' own height, which never takes part in the panel's resizing (see `viewDidLoad`).
    private var contentHeight: NSLayoutConstraint?
    /// The height constraint waits for the first `viewWillAppear` (see `updateViewConstraints`).
    private var hasAppeared = false
    /// A light tap under the finger with each key, like Apple's keyboard haptics. It plays only with Full Access and
    /// with Key clicks on.
    private let haptics = UIImpactFeedbackGenerator(style: .light)
    private var pace: TypingPace?

    override func loadView() {
        // A view that adopts UIInputViewAudioFeedback, so key clicks play.
        let input = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
        input.allowsSelfSizing = true
        view = input
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        TileFont.registerIfNeeded(in: Bundle(for: Self.self))

        let model = KeyboardModel(settings: store.load(), host: makeHost())
        self.model = model

        let host = UIHostingController(rootView: AnyView(root(model)))
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.sizingOptions = []
        addChild(host)
        view.addSubview(host.view)
        // The keys keep their own height, pinned to the bottom, instead of stretching to whatever frame iOS gives
        // the view. Switching keyboards, iOS first hands a third-party keyboard a frame as tall as the screen and
        // only then shrinks it to the height we ask for; keys stretched to those frames were laid out several times
        // over and visibly jumped. Pinned, they sit where they'll end up while the panel settles around them.
        let content = host.view.heightAnchor.constraint(equalToConstant: keyboardHeight(for: model.settings))
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content,
        ])
        // So the view, which sizes itself, fits the keys, without fighting a frame iOS sets.
        let top = host.view.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor)
        top.priority = .required - 2
        top.isActive = true
        contentHeight = content
        host.didMove(toParent: self)
        self.host = host
        pace = TypingPace(view: view)

        // Made now, switched on after the first viewWillAppear (`updateViewConstraints`): asked for in viewDidLoad,
        // iOS sized the panel twice over as the keyboard came in.
        let height = view.heightAnchor.constraint(equalToConstant: keyboardHeight(for: model.settings))
        height.priority = .required - 1
        heightConstraint = height

        // iOS 26 and 27 can grow the panel 17pt above a third-party keyboard when the host app comes back from the
        // background, leaving blank panel over the strip. Asking for our height again makes it lay the panel out anew.
        NotificationCenter.default.addObserver(
            forName: .NSExtensionHostDidBecomeActive, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // The keyboard can stay up while the child's grown-up changes a setting in the app and comes back,
                // with no viewWillAppear, so this is when it finds out.
                self.reloadSettings()
                self.model?.refresh()
                self.reassertHeight()
                self.stopDelayingTouches()
            }
        }

        // Redraw in walnut or maple as soon as the host switches between dark and light, and in their high-contrast
        // looks when Increase Contrast is turned on.
        let looks: [UITrait] = [UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]
        registerForTraitChanges(looks) { (controller: KeyboardViewController, _) in
            controller.redrawIfNeeded()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Settings may have changed in the app since the keyboard last showed.
        guard let model else { return }
        reloadSettings()
        model.host = makeHost()
        // Keys read the host as they're built, so build once for this showing.
        builtFrame = nil
        redrawIfNeeded()
        model.open(on: field)
        hasAppeared = true
        view.setNeedsUpdateConstraints()
        if hasFullAccess { haptics.prepare() }
        model.warmUpSpeech()
        // Tells the app whether Full Access is on: it can't find out itself.
        fullAccessReport.keyboardShowed(hasFullAccess: hasFullAccess)
        model.refresh()
    }

    /// Takes up whatever the app saved since, and the height that goes with it.
    private func reloadSettings() {
        guard let model else { return }
        let settings = store.load()
        if settings != model.settings { model.settings = settings }
        setHeight(keyboardHeight(for: settings))
    }

    override func updateViewConstraints() {
        super.updateViewConstraints()
        guard hasAppeared, let heightConstraint, !heightConstraint.isActive else { return }
        heightConstraint.isActive = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Only when the panel came out wrong: asking again on every showing resized the panel once more just after
        // the keyboard slid in, and the host app's text jumped with it.
        if panelIsOff { reassertHeight() }
        stopDelayingTouches()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pace?.stop()
    }

    /// Whether iOS laid the view out at another height than ours, or with room above it (the iOS 26 and 27 gap).
    private var panelIsOff: Bool {
        guard let model else { return false }
        return abs(view.bounds.height - keyboardHeight(for: model.settings)) > 0.5 || view.safeAreaInsets.top > 0.5
    }

    /// Sets the height we ask iOS for and the keys' own height together.
    private func setHeight(_ height: CGFloat) {
        if heightConstraint?.constant != height { heightConstraint?.constant = height }
        if contentHeight?.constant != height { contentHeight?.constant = height }
    }

    /// iOS hangs gesture recognizers for its own edge gestures (the home bar, Control Center) on the keyboard's window
    /// and the views above us, and they hold a touch back until they've ruled themselves out. That made keys near the
    /// bottom edge, space most of all, light up late and feel laggy. Apple's keyboard has no such wait, so neither
    /// should ours: let every touch through at once. (They still see the touch and still work.)
    private func stopDelayingTouches() {
        var next: UIView? = view
        while let current = next {
            current.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
            next = current.superview
        }
    }

    /// Changes the height constraint and puts it back, so iOS lays out the panel around the keyboard again. The keys'
    /// own height stays put, so they don't redraw a point taller and back.
    private func reassertHeight() {
        guard let heightConstraint, let model else { return }
        let height = keyboardHeight(for: model.settings)
        heightConstraint.constant = height + 1
        view.layoutIfNeeded()
        heightConstraint.constant = height
        view.setNeedsLayout()
    }

    override func selectionDidChange(_ textInput: (any UITextInput)?) {
        super.selectionDidChange(textInput)
        // The cursor moved (the space bar trackpad, or a tap in the text): the word before it may be another.
        model?.refresh()
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        // The field can change under a keyboard that stays up (tapping from one field to the next).
        model?.fit(to: field)
        model?.refresh()
    }

    /// The field's kind, return key, smart quotes and capitals: they pick the layer it opens on, the marks beside
    /// space, return's icon, whether ' curls and whether a sentence starts with a capital.
    private var field: FieldTraits {
        FieldTraits(
            keyboardType: textDocumentProxy.keyboardType, returnKeyType: textDocumentProxy.returnKeyType,
            smartQuotesType: textDocumentProxy.smartQuotesType,
            autocapitalizationType: textDocumentProxy.autocapitalizationType)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        // The globe key comes and goes with the device (Face ID iPhones put it below the keyboard).
        // So do the compact tiles, when the phone turns on its side and back, and the split, when the Duo unfolds.
        guard let model else { return }
        setHeight(keyboardHeight(for: model.settings))
        redrawIfNeeded()
    }

    /// What the keyboard view is built with, besides the model: what the screen and the host decide.
    private struct Frame: Equatable {
        var globe: Bool
        var compact: CGFloat
        var numberRow: Bool
        var split: Bool
        var stripInsets: EdgeInsets
        var scheme: ColorScheme
        var contrast: ColorSchemeContrast
    }

    private var frame: Frame {
        Frame(
            globe: needsInputModeSwitchKey, compact: compact, numberRow: numberRow, split: split,
            stripInsets: stripInsets, scheme: appearanceScheme, contrast: contrast)
    }

    /// The frame the view was last built with.
    private var builtFrame: Frame?

    /// Builds the keyboard view anew only when its frame changed. Layout runs often (every appearance, every height
    /// check, rotation), and replacing the root view each time made SwiftUI re-evaluate every key, so the keyboard
    /// rebuilt itself for nothing. The model's own changes reach the view through observation.
    private func redrawIfNeeded() {
        guard let model, let host else { return }
        let now = frame
        guard now != builtFrame else { return }
        builtFrame = now
        host.rootView = AnyView(root(model))
    }

    /// The screen the keyboard is on, which follows the iPhone Duo folding and unfolding and the phone turning: its
    /// window's screen. Not the window itself: on recent iOS a keyboard's window can be only as tall as the keyboard,
    /// which read as a short screen and gave every iPhone the compact tiles. Before the view is in a window, the main
    /// screen stands in.
    private var screenSize: CGSize {
        if let screen = view.window?.windowScene?.screen { return screen.bounds.size }
        return UIScreen.main.bounds.size
    }

    /// The open iPhone Duo splits the keys for thumbs.
    private var split: Bool { KeyboardView.split(screen: screenSize) }

    /// A 13-inch iPad gets the number row.
    private var numberRow: Bool { KeyboardView.numberRow(screen: screenSize) }

    /// In portrait the keys run under the side insets (the folded iPhone Duo's status column), and the strip keeps
    /// clear of them.
    private var underSideInsets: Bool { KeyboardView.runsUnderSideInsets(screen: screenSize) }

    private var stripInsets: EdgeInsets {
        guard underSideInsets else { return EdgeInsets() }
        let insets = view.safeAreaInsets
        return EdgeInsets(top: 0, leading: insets.left, bottom: 0, trailing: insets.right)
    }

    /// A short screen gets compact tiles.
    private var compact: CGFloat { KeyboardView.compact(screen: screenSize) }

    private func keyboardHeight(for settings: KeyboardSettings) -> CGFloat {
        KeyboardView.height(for: settings, compact: compact, numberRow: numberRow)
    }

    private func root(_ model: KeyboardModel) -> some View {
        KeyboardView(
            model: model, showsGlobe: needsInputModeSwitchKey, systemBackdrop: true, compact: compact,
            numberRow: numberRow, split: split, stripInsets: stripInsets
        )
        // Never vertically: a top inset iOS hands the keyboard (seen after the host app comes back from the
        // background) would push the keys down and leave blank panel above it.
        .ignoresSafeArea(.container, edges: underSideInsets ? .all : .vertical)
        .environment(\.palette, Palette.for(appearanceScheme, contrast: contrast))
        .environment(\.colorScheme, appearanceScheme)
    }

    /// Match the panel iOS draws behind us: it follows the host's style, which reaches us as our view's trait. A field
    /// that asks for a dark keyboard gets walnut too. (`keyboardAppearance` can say light for a field in a dark app,
    /// which put maple on the dark panel, so it no longer decides light.)
    private var appearanceScheme: ColorScheme {
        let field: TrayLook.FieldAsks =
            switch textDocumentProxy.keyboardAppearance ?? .default {
            case .dark: .dark
            case .light: .light
            default: .standard
            }
        let look = TrayLook.keyboard(field: field, hostIsDark: view.traitCollection.userInterfaceStyle == .dark)
        return look == .walnut ? .dark : .light
    }

    private var contrast: ColorSchemeContrast {
        view.traitCollection.accessibilityContrast == .high ? .increased : .standard
    }

    private func makeHost() -> KeyboardHost {
        let proxy = textDocumentProxy
        let fullAccess = hasFullAccess
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        return KeyboardHost(
            insert: { proxy.insertText($0) },
            deleteBackward: { proxy.deleteBackward() },
            textBeforeCursor: { proxy.documentContextBeforeInput ?? "" },
            hasSelection: { !(proxy.selectedText ?? "").isEmpty },
            nextKeyboard: { [weak self] in self?.advanceToNextInputMode() },
            // The system takes the globe's touches: a tap moves on, a hold lists every keyboard.
            attachGlobe: { [weak self] control in
                guard let self else { return }
                control.addTarget(self, action: #selector(self.handleInputModeList(from:with:)), for: .allTouchEvents)
            },
            dismiss: pad ? { [weak self] in self?.dismissKeyboard() } : nil,
            moveCursor: { proxy.adjustTextPosition(byCharacterOffset: $0) },
            click: { [weak self] in
                // Every key that goes down comes through here, whether or not it clicks.
                self?.pace?.keyDown()
                guard let self, self.model?.settings.keyClicks ?? true else { return }
                UIDevice.current.playInputClick()
                if fullAccess {
                    self.haptics.impactOccurred()
                    self.haptics.prepare()
                }
            },
            canSpeak: fullAccess
        )
    }
}

/// Lets `playInputClick` play, honoring the person's keyboard click setting.
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

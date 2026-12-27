import MontessoriCore
import SwiftUI
import UIKit

/// A key's place on its row: its weight, and whether it fills or spans (`RowKey`).
struct RowKeyValue: LayoutValueKey {
    static let defaultValue = RowKey(.blank)
}

extension View {
    /// Places the view on a `KeyRow` as `key` says.
    func rowKey(_ key: RowKey) -> some View { layoutValue(key: RowKeyValue.self, value: key) }
}

/// A row of keys on the ten-tile grid. `RowLayout` decides where each key goes.
struct KeyRow: Layout {
    var spacing: CGFloat = RowLayout.spacing
    var height: CGFloat
    /// Ten for a whole row, five for a half of the split keyboard.
    var columns = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 375, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let spans = RowLayout.spans(
            for: subviews.map { $0[RowKeyValue.self] }, width: Double(bounds.width), spacing: Double(spacing),
            columns: columns)
        for (subview, span) in zip(subviews, spans) {
            subview.place(
                at: CGPoint(x: bounds.minX + span.x - spacing / 2, y: bounds.minY),
                proposal: ProposedViewSize(width: span.width + spacing, height: height))
        }
    }
}

/// A key's press, apart from its gestures and timers, so every way a touch can go is easy to follow (and to test):
/// down, maybe held, then lifted or cancelled by the system. Lifted or cancelled, it's never left down.
struct KeyPress: Equatable {
    /// What lifting the finger does.
    enum Release: Equatable {
        /// Types the key: a plain press.
        case tap
        /// Ends a hold: the popup takes the choice under the finger.
        case lift
        /// Nothing more: a repeating key already typed, or there was no press.
        case none
    }

    private(set) var active = false
    private(set) var held = false
    /// Already typed because another key went down (`finishEarly`), with the finger still on the key.
    private(set) var spent = false

    /// Whether the finger is still on the key, as far as the key knows.
    var down: Bool { active || spent }

    /// The finger went down. False if a press is already under way.
    mutating func begin() -> Bool {
        guard !down else { return false }
        active = true
        held = false
        return true
    }

    /// The hold (or repeat) timer fired while the finger is still down.
    mutating func hold() {
        guard active else { return }
        held = true
    }

    mutating func end(repeats: Bool) -> Release {
        spent = false
        guard active else { return .none }
        let release: Release = repeats ? .none : held ? .lift : .tap
        active = false
        held = false
        return release
    }

    /// Another key went down before this one lifted: type it now, so letters land in the order they were pressed. The
    /// lift that follows does nothing more. A held key (an open popup) keeps its hold.
    mutating func finishEarly(repeats: Bool) -> Release {
        guard active, repeats || !held else { return .none }
        let release = end(repeats: repeats)
        spent = true
        return release
    }

    /// The system cancelled the touch: drop the press without typing.
    mutating func cancel() {
        active = false
        held = false
        spent = false
    }
}

/// The key pressed last and not yet lifted. When another key goes down, that one is finished first, as on Apple's
/// keyboard: "c" then "a" types "ca" even if "a" lifts first, holding shift while tapping a letter capitalizes it, and
/// delete stops repeating.
@MainActor
final class KeyTurn {
    let letters = LetterMap()
    private var current: (id: UUID, finish: () -> Void)?

    /// A key went down. `finish` types it early; nil for a key that must wait for its own lift.
    func take(_ id: UUID, finish: (() -> Void)?) {
        let earlier = current
        current = finish.map { (id, $0) }
        if let earlier, earlier.id != id { earlier.finish() }
    }

    /// The key lifted, was cancelled, or is held, so no other key should finish it.
    func leave(_ id: UUID) {
        if current?.id == id { current = nil }
    }
}

extension EnvironmentValues {
    /// Shared by every key of one keyboard. `KeyboardView` sets it.
    @Entry var keyTurn: KeyTurn?
    /// The keyboard a key is on, so it can click as the finger lands. The model itself rather than a closure, which
    /// SwiftUI can't compare, so every key would redraw whenever the keyboard did. `KeyboardView` sets it.
    @Entry var keyboardModel: KeyboardModel?
}

/// Press handling shared by every key: tap on release (like Apple's keyboard), an optional hold, and an optional
/// repeat for delete. `label` gets whether the key is down so it can sink. After a hold, the finger can keep
/// sliding: `onSlide` and `onLift` get its point in the keyboard's coordinate space (`KeyboardView.space`).
struct KeyButton<Label: View>: View {
    var letter: Character?
    var accessibilityLabel: String
    /// Other names Voice Control answers to, the label's own first. Nil for just the label.
    var inputLabels: [String]?
    /// The key is on (shift), which VoiceOver says, since sight has only its paler face.
    var selected = false
    var repeats = false
    /// Whether another key going down types this one at once (`KeyTurn`). Not 123: changing the layer would take the
    /// other key away from under its finger.
    var yields = true
    var onTap: () -> Void
    /// Gets the key's frame in the keyboard's coordinate space, so a popup can sit over it. Returns whether the hold
    /// opened anything: when it didn't (a letter with no teams), lifting still types the key.
    var onHold: ((CGRect) -> Bool)?
    var onSlide: ((CGPoint) -> Void)?
    var onLift: (() -> Void)?
    @ViewBuilder var label: (_ pressed: Bool) -> Label

    /// The finger is on the key.
    @State private var pressed = false
    @State private var press = KeyPress()
    @State private var timer: Task<Void, Never>?
    @State private var frame: CGRect = .zero
    @State private var target = LetterTarget()
    @State private var correction: LetterMap.Entry?
    @State private var id = UUID()
    @Environment(\.keyTurn) private var turn
    @Environment(\.keyboardModel) private var keyboard

    var body: some View {
        let lit = (pressed && !press.spent && correction == nil) || target.highlighted
        label(lit)
            .onGeometryChange(for: LetterFrame.self) {
                LetterFrame(letter: letter, rect: $0.frame(in: .named(KeyboardView.space)))
            } action: { geometry in
                frame = geometry.rect
                turn?.letters.update(id, geometry: geometry, target: target)
            }
            .modifier(KeyFaceInsets())
            .gesture(
                KeyTouch(
                    onDown: { begin() },
                    onMove: move,
                    onUp: { end() },
                    onCancel: { cancel() })
            )
            // The key can go away under the finger (another finger taps 123, or the globe key appears), and then no
            // end or cancel comes. Without this a held delete went on erasing with nothing pressing it.
            .onDisappear {
                cancel()
                turn?.letters.remove(id)
            }
            // Over the keys beside it, where the popout has to overlap its own row (`LiftLayout`).
            .zIndex(lit ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityInputLabels(inputLabels ?? [accessibilityLabel])
            .accessibilityAddTraits(selected ? [.isKeyboardKey, .isSelected] : .isKeyboardKey)
            .accessibilityRespondsToUserInteraction()
            .accessibilityAction { onTap() }
    }

    private func move(_ point: CGPoint) {
        guard press.active else { return }
        if press.held {
            onSlide?(point)
            return
        }
        guard let letter, let next = turn?.letters.letter(at: point),
            next.letter != (correction?.letter ?? letter)
        else { return }
        timer?.cancel()
        correction?.target.highlighted = false
        correction = next.letter == letter ? nil : next
        correction?.target.highlighted = true
    }

    private func begin() {
        guard press.begin() else { return }
        pressed = true
        // The key before this one types first, then this one clicks.
        turn?.take(id, finish: yields ? { finishEarly() } : nil)
        keyboard?.host.click()
        if repeats {
            commit()
            timer = Task {
                try? await Task.sleep(for: .milliseconds(450))
                while !Task.isCancelled {
                    press.hold()
                    onTap()
                    try? await Task.sleep(for: .milliseconds(90))
                }
            }
        } else if let onHold {
            timer = Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, press.active else { return }
                if onHold(frame) {
                    press.hold()
                    turn?.leave(id)
                }
            }
        }
    }

    private func end() {
        pressed = false
        stop()
        release(press.end(repeats: repeats))
    }

    private func finishEarly() {
        stop()
        release(press.finishEarly(repeats: repeats))
    }

    private func commit() {
        guard let keyboard else { return onTap() }
        keyboard.afterKeyDown {
            if let correction { keyboard.tap(letter: correction.letter) } else { onTap() }
        }
    }

    private func release(_ release: KeyPress.Release) {
        defer { clearCorrection() }
        switch release {
        case .tap: commit()
        case .lift: onLift?()
        case .none: break
        }
    }

    private func clearCorrection() {
        correction?.target.highlighted = false
        correction = nil
    }

    private func cancel() {
        clearCorrection()
        pressed = false
        stop()
        press.cancel()
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        turn?.leave(id)
    }
}

/// A maple (or walnut) tile: a gradient face on a darker edge, as the canvas's Tiles board draws it. Pressing sinks
/// the face onto its edge and flashes it pale. A lit key (shift when on) gets the pale face and stays raised.
struct TileFace<Content: View>: View {
    var pressed: Bool
    var function = false
    var lit = false
    var cornerRadius: CGFloat = 7
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let colors =
            lit
            ? [palette.tilePressed, palette.tilePressed]
            : function ? [palette.keyTop, palette.keyBottom] : [palette.tileTop, palette.tileBottom]
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // A key flashes pale the moment it's touched and fades back after, like Apple's keys, so
                        // even a quick tap shows.
                        if !lit {
                            shape.fill(palette.tilePressed)
                                .opacity(pressed ? 1 : 0)
                                .animation(pressed ? nil : .easeOut(duration: 0.25), value: pressed)
                        }
                    }
                    .overlay {
                        // The 1pt highlight along the top of a letter tile.
                        if !function && !lit {
                            shape.strokeBorder(palette.tileHighlight, lineWidth: 1)
                                .mask(alignment: .top) { Rectangle().frame(height: 1) }
                        }
                    }
            }
            .tileOutline(palette, cornerRadius: cornerRadius)
            .background {
                // The edge, 2pt under the face, then the soft shadow, 3pt under the face.
                shape.fill(function ? palette.keyEdge : palette.tileEdge)
                    .offset(y: pressed ? 0 : 2)
            }
            .background {
                shape.fill(palette.tileEdge)
                    .shadow(color: palette.shadow, radius: pressed ? 1 : 2.5, y: pressed ? 1 : 3)
            }
            .offset(y: pressed ? 2 : 0)
            // Sinks at once, rises over 80ms, like the canvas's tiles.
            .animation(pressed ? nil : .easeOut(duration: 0.08), value: pressed)
    }
}

/// A letter tile, blue or red. While it's down (and no popup is open) a larger copy lifts above the finger,
/// so small hands can see what they hit.
struct LetterKey: View {
    var letter: Character
    var label: String
    var color: Color
    var cursive: Bool
    var fontSize: CGFloat
    var lifts = true
    var onTap: () -> Void
    var onHold: ((CGRect) -> Bool)?
    var onSlide: ((CGPoint) -> Void)?
    var onLift: (() -> Void)?

    var body: some View {
        KeyButton(
            letter: letter, accessibilityLabel: label, onTap: onTap, onHold: onHold, onSlide: onSlide, onLift: onLift
        ) {
            pressed in
            TileFace(pressed: pressed) {
                letter(size: fontSize)
            }
            .overlay(alignment: .bottom) {
                LiftOverlay(pressed: pressed && lifts) { letter(size: fontSize * 1.42) }
            }
        }
    }

    @ViewBuilder private func letter(size: CGFloat) -> some View {
        if cursive {
            CursiveLetters(text: label, size: size, styled: Text(label).foregroundStyle(color))
        } else {
            Text(label)
                .font(TileFont.tile(size: size, cursive: false))
                .foregroundStyle(color)
                .padding(.bottom, 3)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
    }
}

/// Shows the lifted copy while the key is down and for a moment after, then fades it, so even a quick tap shows
/// which letter it typed. Appears at once, with no animation in.
struct LiftOverlay<Content: View>: View {
    static var linger: Duration { .milliseconds(70) }

    var pressed: Bool
    @ViewBuilder var content: Content
    @State private var shown = false
    @State private var hide: Task<Void, Never>?

    var body: some View {
        ZStack {
            if shown { LiftedTile { content }.transition(.opacity) }
        }
        .onChange(of: pressed, initial: true) { _, down in
            hide?.cancel()
            if down {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { shown = true }
            } else if shown {
                hide = Task {
                    try? await Task.sleep(for: Self.linger)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.08)) { shown = false }
                }
            }
        }
    }
}

/// The lifted copy of a pressed tile, as Apple's keyboard pops a key out: its own tile just above the key, which shows
/// lit beneath it. As tall as the key and 1.45 times as wide. A keyboard can't draw outside its own frame, so where
/// there's no room above or beside the key the copy moves in and overlaps it instead of being cut off (`LiftLayout`).
struct LiftedTile<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette
    @Environment(\.keyboardWidth) private var keyboardWidth

    var body: some View {
        GeometryReader { proxy in
            let key = proxy.frame(in: .named(KeyboardView.space))
            let lift = LiftLayout.frame(over: key, keyboardWidth: keyboardWidth)
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            content
                .frame(width: lift.width, height: lift.height)
                .background {
                    shape.fill(
                        LinearGradient(
                            colors: [palette.tileTop, palette.tileBottom], startPoint: .top, endPoint: .bottom))
                }
                .tileOutline(palette, cornerRadius: 9)
                .background {
                    shape.fill(palette.tileEdge)
                        .offset(y: 2)
                        .shadow(color: palette.liftShadow, radius: 6, y: 4)
                }
                .position(x: lift.midX - key.minX, y: lift.midY - key.minY)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Where a pressed key's lifted copy sits, in the keyboard's coordinate space (`KeyboardView.space`): centered just
/// above the key, but never past the keyboard's top or sides, where it would be cut off. That happens over the top
/// row on iPad, over every top row with the strip off, and at the ends of a row wherever the tiles are wide.
enum LiftLayout {
    static let widthRatio: CGFloat = 1.45
    static let gapRatio: CGFloat = 0.1

    static func frame(over key: CGRect, keyboardWidth: CGFloat) -> CGRect {
        let width = key.width * widthRatio
        let x = max(min(key.midX - width / 2, keyboardWidth - width), 0)
        let y = max(key.minY - key.height * (1 + gapRatio), 0)
        return CGRect(x: x, y: y, width: width, height: key.height)
    }
}

extension EnvironmentValues {
    /// The keyboard's width, so a lifted tile knows where it ends.
    @Entry var keyboardWidth: CGFloat = .infinity
}

/// Shift, delete, 123, space and return: darker keys with an icon or a short word.
struct FunctionKey<Icon: View>: View {
    var accessibilityLabel: String
    var repeats = false
    var highlighted = false
    /// See `KeyButton.yields`.
    var yields = true
    var onTap: () -> Void
    @ViewBuilder var icon: Icon
    @Environment(\.palette) private var palette

    var body: some View {
        KeyButton(
            accessibilityLabel: accessibilityLabel, selected: highlighted, repeats: repeats, yields: yields,
            onTap: onTap
        ) { pressed in
            TileFace(pressed: pressed, function: true, lit: highlighted) {
                icon
                    .font(.custom(TileFont.medium, fixedSize: 15 * KeyboardView.scale))
                    .foregroundStyle(palette.keyInk)
            }
        }
    }
}

/// The function keys' icons, drawn as the canvas draws them: 1.8pt strokes with round joins, in a 24pt box. Shift
/// stays an outline when it's on; the key lights up instead.
@MainActor
public enum KeyIcon {
    case shift, capsLock, delete, returnKey, search, send, go, done, dismiss

    /// Return's icon for what return does in the field.
    public init(_ look: ReturnLook) {
        self =
            switch look {
            case .newline: .returnKey
            case .search: .search
            case .send: .send
            case .go: .go
            case .done: .done
            }
    }

    /// The icon at its iPhone size.
    public var image: some View { image(scale: 1) }

    /// The icon, strokes and all, `scale` times its iPhone size: keys on iPad pass `KeyboardView.scale`.
    @ViewBuilder func image(scale: CGFloat) -> some View {
        switch self {
        case .shift: glyph(Self.shiftPath, size: CGSize(width: 22, height: 22), scale: scale)
        case .capsLock: glyph(Self.capsLockPath, size: CGSize(width: 22, height: 22), scale: scale)
        case .delete:
            glyph(
                Self.deletePath, box: CGSize(width: 26, height: 22), size: CGSize(width: 25, height: 21), scale: scale)
        case .returnKey:
            glyph(
                Self.returnPath, box: CGSize(width: 24, height: 22), size: CGSize(width: 22, height: 20),
                lineWidth: 1.9, scale: scale)
        case .search: glyph(Self.searchPath, size: CGSize(width: 21, height: 21), lineWidth: 1.9, scale: scale)
        case .send: glyph(Self.sendPath, size: CGSize(width: 21, height: 21), lineWidth: 1.9, scale: scale)
        case .go: glyph(Self.goPath, size: CGSize(width: 21, height: 21), lineWidth: 1.9, scale: scale)
        case .done: glyph(Self.donePath, size: CGSize(width: 21, height: 21), lineWidth: 1.9, scale: scale)
        case .dismiss:
            glyph(
                Self.dismissPath, box: CGSize(width: 26, height: 24), size: CGSize(width: 26, height: 24), scale: scale)
        }
    }

    private func glyph(
        _ path: @escaping @Sendable (inout Path) -> Void, box: CGSize = CGSize(width: 24, height: 24), size: CGSize,
        lineWidth: CGFloat = 1.8, scale: CGFloat
    ) -> some View {
        KeyGlyph(path: path, box: box, lineWidth: lineWidth * scale)
            .frame(width: size.width * scale, height: size.height * scale)
    }

    /// Shift with a bar under it, as Apple marks caps lock: M12 3 4 11h4.5v6h7v-6H20z, M8.5 21h7
    nonisolated static func capsLockPath(_ p: inout Path) {
        p.move(to: CGPoint(x: 12, y: 3))
        p.addLine(to: CGPoint(x: 4, y: 11))
        p.addLine(to: CGPoint(x: 8.5, y: 11))
        p.addLine(to: CGPoint(x: 8.5, y: 17))
        p.addLine(to: CGPoint(x: 15.5, y: 17))
        p.addLine(to: CGPoint(x: 15.5, y: 11))
        p.addLine(to: CGPoint(x: 20, y: 11))
        p.closeSubpath()
        p.move(to: CGPoint(x: 8.5, y: 21))
        p.addLine(to: CGPoint(x: 15.5, y: 21))
    }

    /// A magnifier: a 6.5 circle at 10 10, its handle to 20 20.
    nonisolated static func searchPath(_ p: inout Path) {
        p.addEllipse(in: CGRect(x: 3.5, y: 3.5, width: 13, height: 13))
        p.move(to: CGPoint(x: 15, y: 15))
        p.addLine(to: CGPoint(x: 20.5, y: 20.5))
    }

    /// An arrow up: M12 20V4, m-6 6 6-6 6 6
    nonisolated static func sendPath(_ p: inout Path) {
        p.move(to: CGPoint(x: 12, y: 20))
        p.addLine(to: CGPoint(x: 12, y: 4))
        p.move(to: CGPoint(x: 6, y: 10))
        p.addLine(to: CGPoint(x: 12, y: 4))
        p.addLine(to: CGPoint(x: 18, y: 10))
    }

    /// An arrow right: M4 12h16, m-6-6 6 6-6 6
    nonisolated static func goPath(_ p: inout Path) {
        p.move(to: CGPoint(x: 4, y: 12))
        p.addLine(to: CGPoint(x: 20, y: 12))
        p.move(to: CGPoint(x: 14, y: 6))
        p.addLine(to: CGPoint(x: 20, y: 12))
        p.addLine(to: CGPoint(x: 14, y: 18))
    }

    /// A check: M4 12.5l5 5L20 6.5
    nonisolated static func donePath(_ p: inout Path) {
        p.move(to: CGPoint(x: 4, y: 12.5))
        p.addLine(to: CGPoint(x: 9, y: 17.5))
        p.addLine(to: CGPoint(x: 20, y: 6.5))
    }

    /// A keyboard over a chevron pointing down, as Apple's hide-keyboard key: the keyboard's outline, two rows of
    /// key dots and a space bar, then the chevron.
    nonisolated static func dismissPath(_ p: inout Path) {
        p.addRoundedRect(in: CGRect(x: 2, y: 2, width: 22, height: 13), cornerSize: CGSize(width: 2, height: 2))
        for x in stride(from: 6.0, through: 20, by: 3.5) {
            p.move(to: CGPoint(x: x, y: 6))
            p.addLine(to: CGPoint(x: x + 0.01, y: 6))
        }
        p.move(to: CGPoint(x: 9, y: 11))
        p.addLine(to: CGPoint(x: 17, y: 11))
        p.move(to: CGPoint(x: 9.5, y: 18.5))
        p.addLine(to: CGPoint(x: 13, y: 22))
        p.addLine(to: CGPoint(x: 16.5, y: 18.5))
    }

    /// M12 4 4 12h4.5v7h7v-7H20z
    nonisolated static func shiftPath(_ p: inout Path) {
        p.move(to: CGPoint(x: 12, y: 4))
        p.addLine(to: CGPoint(x: 4, y: 12))
        p.addLine(to: CGPoint(x: 8.5, y: 12))
        p.addLine(to: CGPoint(x: 8.5, y: 19))
        p.addLine(to: CGPoint(x: 15.5, y: 19))
        p.addLine(to: CGPoint(x: 15.5, y: 12))
        p.addLine(to: CGPoint(x: 20, y: 12))
        p.closeSubpath()
    }

    /// M8 3h15v16H8l-6-8z, m12 8 6 6m0-6-6 6
    nonisolated static func deletePath(_ p: inout Path) {
        p.move(to: CGPoint(x: 8, y: 3))
        p.addLine(to: CGPoint(x: 23, y: 3))
        p.addLine(to: CGPoint(x: 23, y: 19))
        p.addLine(to: CGPoint(x: 8, y: 19))
        p.addLine(to: CGPoint(x: 2, y: 11))
        p.closeSubpath()
        p.move(to: CGPoint(x: 12, y: 8))
        p.addLine(to: CGPoint(x: 18, y: 14))
        p.move(to: CGPoint(x: 18, y: 8))
        p.addLine(to: CGPoint(x: 12, y: 14))
    }

    /// M20 4v7a3 3 0 0 1-3 3H5, m9 10-4 4 4 4
    nonisolated static func returnPath(_ p: inout Path) {
        p.move(to: CGPoint(x: 20, y: 4))
        p.addLine(to: CGPoint(x: 20, y: 11))
        p.addArc(
            center: CGPoint(x: 17, y: 11), radius: 3, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: 5, y: 14))
        p.move(to: CGPoint(x: 9, y: 10))
        p.addLine(to: CGPoint(x: 5, y: 14))
        p.addLine(to: CGPoint(x: 9, y: 18))
    }
}

/// A stroked icon drawn in a fixed box and scaled to its frame, in the current foreground style.
struct KeyGlyph: View {
    var path: @Sendable (inout Path) -> Void
    var box = CGSize(width: 24, height: 24)
    var lineWidth: CGFloat = 1.8

    var body: some View {
        GlyphShape(build: path, box: box)
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .accessibilityHidden(true)
    }
}

struct GlyphShape: Shape {
    var build: @Sendable (inout Path) -> Void
    var box: CGSize

    func path(in rect: CGRect) -> Path {
        var p = Path()
        build(&p)
        let scale = min(rect.width / box.width, rect.height / box.height)
        return p.applying(
            CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

/// The globe. In the keyboard extension its touches go to the system (`KeyboardHost.attachGlobe`), so a tap moves to
/// the next keyboard and a hold lists every keyboard, as on Apple's keyboard. Elsewhere it's a plain key.
struct GlobeKey: View {
    var host: KeyboardHost
    @State private var pressed = false
    @Environment(\.palette) private var palette

    var body: some View {
        if let attach = host.attachGlobe {
            TileFace(pressed: pressed, function: true) {
                Image(systemName: "globe")
                    .font(.custom(TileFont.medium, fixedSize: 15 * KeyboardView.scale))
                    .foregroundStyle(palette.keyInk)
            }
            .modifier(KeyFaceInsets())
            .accessibilityHidden(true)
            .overlay {
                GlobeTouchArea(
                    attach: attach, click: host.click, next: host.nextKeyboard ?? {},
                    pressed: $pressed)
            }
        } else {
            FunctionKey(accessibilityLabel: "Next keyboard", onTap: { host.nextKeyboard?() }) {
                Image(systemName: "globe")
            }
        }
    }
}

/// A UIKit control over the globe, so the system can take its touches (`handleInputModeList(from:with:)` needs a view
/// and its touch events). It reports when it's down so the face can sink, and clicks on touch down.
struct GlobeTouchArea: UIViewRepresentable {
    var attach: (UIControl) -> Void
    var click: () -> Void
    var next: () -> Void
    @Binding var pressed: Bool

    func makeUIView(context: Context) -> GlobeControl {
        let control = GlobeControl()
        control.backgroundColor = .clear
        control.isAccessibilityElement = true
        control.accessibilityLabel = "Next keyboard"
        control.accessibilityTraits = .keyboardKey
        control.accessibilityRespondsToUserInteraction = true
        let coordinator = context.coordinator
        control.addAction(UIAction { _ in coordinator.click() }, for: .touchDown)
        attach(control)
        update(control, context: context)
        return control
    }

    func updateUIView(_ control: GlobeControl, context: Context) {
        update(control, context: context)
    }

    func makeCoordinator() -> Coordinator { Coordinator(click: click) }

    private func update(_ control: GlobeControl, context: Context) {
        context.coordinator.click = click
        let pressed = $pressed
        control.onHighlight = { pressed.wrappedValue = $0 }
        control.onActivate = next
    }

    @MainActor
    final class Coordinator {
        var click: () -> Void
        init(click: @escaping () -> Void) { self.click = click }
    }
}

final class GlobeControl: UIControl {
    var onHighlight: ((Bool) -> Void)?
    /// VoiceOver's double tap: move to the next keyboard.
    var onActivate: (() -> Void)?

    override var isHighlighted: Bool {
        didSet { if isHighlighted != oldValue { onHighlight?(isHighlighted) } }
    }

    override func accessibilityActivate() -> Bool {
        onActivate?()
        return true
    }
}

/// How far the finger slid along a held space, in characters.
struct CursorSlide: Equatable {
    /// About a letter's width at Apple's pace, so a short slide moves a letter or two.
    static let step: CGFloat = 9

    /// Where the finger was when the cursor last moved.
    private var anchor: CGFloat
    private var finger: CGFloat

    init(at x: CGFloat = 0) {
        anchor = x
        finger = x
    }

    /// The hold landed: count from where the finger is now, so sliding before it never makes the cursor jump.
    mutating func hold() { anchor = finger }

    /// The finger moved. Returns how many characters the cursor moves; before the hold lands, none.
    mutating func move(to x: CGFloat, held: Bool) -> Int {
        finger = x
        guard held else { return 0 }
        let steps = Int((x - anchor) / Self.step)
        anchor += CGFloat(steps) * Self.step
        return steps
    }
}

/// The space bar. A tap types a space on lift. Held still for a moment (`holdDelay`), it lights up and turns into a
/// trackpad, as on Apple's keyboard: sliding moves the cursor (`CursorSlide`), and lifting types
/// nothing. The system cancelling the touch ends it the same way.
struct SpaceKey: View {
    var onTap: () -> Void
    /// Nil where the cursor can't move (the app's preview and Pad): then holding is just a slow tap.
    var onHold: (() -> Void)?
    var onMove: (Int) -> Void
    var onEnd: () -> Void
    var tracking: Bool

    static let holdDelay: Duration = .milliseconds(400)

    @State private var pressed = false
    @State private var press = KeyPress()
    @State private var timer: Task<Void, Never>?
    @State private var slide = CursorSlide()
    @State private var id = UUID()
    @Environment(\.keyTurn) private var turn
    @Environment(\.keyboardModel) private var keyboard

    var body: some View {
        TileFace(pressed: pressed && !tracking, function: true, lit: tracking) { Color.clear }
            .modifier(KeyFaceInsets())
            .gesture(
                KeyTouch(
                    onDown: { begin() },
                    onMove: { point in
                        let steps = slide.move(to: point.x, held: press.held)
                        if steps != 0 { onMove(steps) }
                    },
                    onUp: { end() },
                    onCancel: { cancel() })
            )
            .onDisappear { cancel() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Space")
            .accessibilityInputLabels(["Space", "Space bar"])
            .accessibilityAddTraits(.isKeyboardKey)
            .accessibilityRespondsToUserInteraction()
            .accessibilityAction { onTap() }
            // Holding and sliding takes a finger on the glass, so VoiceOver, Voice Control and Switch Control get the
            // cursor as actions.
            .accessibilityActions {
                if onHold != nil {
                    Button("Move cursor left") { nudge(-1) }
                    Button("Move cursor right") { nudge(1) }
                }
            }
    }

    /// Moves the cursor one character, as a whole hold, slide and lift.
    private func nudge(_ offset: Int) {
        onHold?()
        onMove(offset)
        onEnd()
    }

    private func begin() {
        guard press.begin() else { return }
        pressed = true
        slide = CursorSlide()
        turn?.take(id, finish: { finishEarly() })
        keyboard?.host.click()
        guard let onHold else { return }
        timer = Task {
            try? await Task.sleep(for: Self.holdDelay)
            guard !Task.isCancelled, press.active else { return }
            press.hold()
            slide.hold()
            turn?.leave(id)
            if let keyboard { keyboard.afterKeyDown(onHold) } else { onHold() }
        }
    }

    private func end() {
        pressed = false
        stop()
        release(press.end(repeats: false))
    }

    private func finishEarly() {
        stop()
        release(press.finishEarly(repeats: false))
    }

    private func release(_ release: KeyPress.Release) {
        switch release {
        case .tap:
            if let keyboard { keyboard.afterKeyDown(onTap) } else { onTap() }
        case .lift: onEnd()
        case .none: break
        }
    }

    private func cancel() {
        pressed = false
        stop()
        let held = press.held
        press.cancel()
        if held { onEnd() }
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        turn?.leave(id)
    }
}

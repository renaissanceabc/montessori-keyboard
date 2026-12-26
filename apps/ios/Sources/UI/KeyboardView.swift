import MontessoriCore
import SwiftUI
import UIKit

/// The whole keyboard: the strip, three rows of letter tiles (or the 123 layer), and the bottom row.
/// The extension hosts it over the text document proxy; the app hosts it over a string in Try it, the preview and the Pad.
public struct KeyboardView: View {
    @Bindable public var model: KeyboardModel
    /// The keyboard extension shows the globe key only when the system asks for it.
    public var showsGlobe: Bool
    /// True in the keyboard extension, where iOS draws its own keyboard panel behind us (the same gray as the globe
    /// strip below, light or dark with the host app). We leave it showing around the tray. The app has no such panel,
    /// so it paints `palette.systemBand` in its place.
    public var systemBackdrop: Bool
    /// 0 is the full keyboard; 1 is the Settings preview's compact size, with shorter tiles and tighter rows.
    /// Anything between eases from one to the other, so the preview can settle as the settings scroll.
    public var compact: CGFloat
    /// Digits on a row of their own above the letters, as Apple's keyboard has on a 13-inch iPad. Only where the
    /// keyboard runs the width of a big screen: the extension and the Pad, not the Settings preview.
    public var numberRow: Bool
    /// The keys in two halves at the bottom corners, for thumbs, as Apple's keyboard on the open iPhone Duo. Never on
    /// iPad, where children type with one finger and the iPad flat.
    public var split: Bool
    /// Room the strip keeps clear at its sides: on the folded iPhone Duo, the status column down the screen's right
    /// edge ends above the keyboard, so the tray runs under it, edge to edge, but the strip stays beside it.
    public var stripInsets: EdgeInsets

    /// On iPhone the keys are Apple's size, 43pt, and the whole keyboard is Apple's height (252pt with the strip, as
    /// Apple's with its suggestion bar), so switching between them never makes the screen jump. On iPad the tiles are
    /// about twice as wide, so they get taller too, 60pt, closer to Apple's iPad keys, and everything drawn on them
    /// grows by `scale`.
    public static var tileHeight: CGFloat { isPad ? 60 : 43 }
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// How much larger the letters, numerals and marks are than on iPhone.
    static var scale: CGFloat { isPad ? 60 / 46 : 1 }
    /// Apple's iPhone rows are 54pt apart; ours are a little closer (52pt), so the strip, which is as tall as
    /// Apple's suggestion bar, and the tray's lip fit in Apple's height.
    public static var rowSpacing: CGFloat { isPad ? 11 : 9 }
    /// Space above the first row and below the last, inside the tray.
    public static var topInset: CGFloat { isPad ? 8 : 5 }
    public static var bottomInset: CGFloat { isPad ? 4 : 2 }
    /// Apple's suggestion bar is about this tall: the first key starts 52pt below the panel's top, as Apple's does.
    public static var stripHeight: CGFloat { isPad ? 44 : 42 }
    /// The wooden tray sits inside the system panel: this much panel shows at its sides and below it, and its corners
    /// are rounded like the panel's, so it reads as a tray set on the panel rather than a square cut into it.
    public static let trayMargin: CGFloat = 4
    public static let trayRadius: CGFloat = 14
    /// The phonogram popup's opening: a strong ease-out, so it moves the moment the hold lands.
    static let popupOpening = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.16)

    /// Whether this screen gets the number row: a 13-inch iPad, whose shorter side is over 1000pt, in either
    /// orientation, as with Apple's keyboard. The 11-inch iPad and the iPad mini (820 and 744pt) don't.
    public static func numberRow(screen: CGSize) -> Bool {
        UIDevice.current.userInterfaceIdiom == .pad && min(screen.width, screen.height) >= 1000
    }

    /// Whether this screen gets the split keyboard: the open iPhone Duo, in portrait and landscape
    /// (`KeyboardRows.splits`).
    public static func split(screen: CGSize) -> Bool {
        KeyboardRows.splits(
            phone: UIDevice.current.userInterfaceIdiom == .phone, width: Double(screen.width),
            height: Double(screen.height))
    }

    /// Whether to run the tray under the screen's side insets: in portrait, where the folded iPhone Duo's status
    /// column ends above the keyboard, as Apple's keyboard does. On its side a phone's insets are the sensor housing
    /// and the keys stay clear of them, except on the open iPhone Duo, whose side inset is the same status column, so
    /// the two halves sit evenly in both corners.
    public static func runsUnderSideInsets(screen: CGSize) -> Bool {
        screen.height > screen.width || split(screen: screen)
    }

    /// Short screens get the compact tiles the Settings preview settles into: the folded iPhone Duo (678pt tall),
    /// an iPhone SE (667pt), and any iPhone on its side. Under 700pt the full keyboard took over 40% of the screen.
    public static func compact(screen: CGSize) -> CGFloat {
        screen.height < 700 ? 1 : 0
    }

    /// The coordinate space keys report their frames and touches in, for the phonogram popup.
    static let space = "keyboard"

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 375

    public init(
        model: KeyboardModel, showsGlobe: Bool = false, systemBackdrop: Bool = false, compact: CGFloat = 0,
        numberRow: Bool = false, split: Bool = false, stripInsets: EdgeInsets = EdgeInsets()
    ) {
        self.model = model
        self.numberRow = numberRow
        self.split = split
        self.stripInsets = stripInsets
        self.showsGlobe = showsGlobe
        self.systemBackdrop = systemBackdrop
        self.compact = min(max(compact, 0), 1)
    }

    /// The keyboard's height for its settings, so the extension can size itself before it draws.
    public static func height(for settings: KeyboardSettings, compact: CGFloat = 0, numberRow: Bool = false) -> CGFloat
    {
        let c = min(max(compact, 0), 1)
        let count: CGFloat = numberRow ? 5 : 4
        let rows = count * tile(at: c) + (count - 1) * rowGap(at: c) + topInset + bottomInset + trayMargin
        return rows + (settings.strip == .off ? 0 : stripHeight)
    }

    /// Compact tiles are 10pt shorter with 4pt less between rows, and their letters 4pt smaller: still clearly tiles,
    /// about a fifth shorter, and as wide as ever.
    static func tile(at c: CGFloat) -> CGFloat { tileHeight - 10 * c }
    static func rowGap(at c: CGFloat) -> CGFloat { rowSpacing - 4 * c }
    private var tile: CGFloat { Self.tile(at: compact) }

    public var body: some View {
        VStack(spacing: 0) {
            if model.settings.strip != .off {
                StripView(model: model)
                    // Split, the strip sits over the left half: the middle is the open Duo's fold, so nothing
                    // there, and the left thumb, where a word starts, reaches it.
                    .frame(width: split ? halfWidth : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, split ? Self.trayMargin : 0)
                    .padding(.leading, stripInsets.leading)
                    .padding(.trailing, stripInsets.trailing)
            }
            if split {
                HStack(alignment: .top, spacing: 0) {
                    half(left: true)
                    Spacer(minLength: 0)
                    half(left: false)
                }
                .padding(.horizontal, Self.trayMargin)
                .padding(.bottom, Self.trayMargin)
            } else {
                VStack(spacing: Self.rowGap(at: compact)) {
                    switch model.layer {
                    case .letters: letterRows
                    case .numbers: numberRows
                    case .phonograms: phonogramRows
                    }
                    bottomRow
                }
                .padding(.horizontal, 3)
                .padding(.top, Self.topInset)
                .padding(.bottom, Self.bottomInset)
                .background(tray)
                .padding(.horizontal, Self.trayMargin)
                .padding(.bottom, Self.trayMargin)
            }
        }
        .overlay(alignment: .topLeading) {
            if model.trayLetter != nil {
                PhonogramPopup(
                    choices: model.trayChoices,
                    layout: popupLayout,
                    chosen: model.trayChoice,
                    cursive: model.settings.cursive,
                    onPick: { model.pick($0) }
                )
                // It opens whole, out of the held tile: tray and teams arrive together, so it never shows a
                // half-filled tray. A child holds tiles often, so it's quick, and closing is quicker still, since
                // what it typed is already on the page.
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(
                                with: .scale(
                                    scale: 0.96,
                                    anchor: UnitPoint(
                                        x: (model.trayAnchor.midX - popupLayout.frame.minX)
                                            / max(popupLayout.frame.width, 1),
                                        y: 1
                                    ))),
                            removal: .opacity)
                )
            }
        }
        .background(systemBackdrop ? .clear : palette.systemBand)
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        .animation(
            model.trayLetter == nil ? .easeOut(duration: 0.1) : Self.popupOpening, value: model.trayLetter)
    }

    /// The tray under the tiles: wood with a dark lip at its edge, so it ends cleanly against the gray panel.
    private var tray: some View {
        let shape = RoundedRectangle(cornerRadius: Self.trayRadius, style: .continuous)
        return shape.fill(palette.tray)
            .overlay(shape.strokeBorder(palette.trayEdge, lineWidth: 1))
    }

    private var popupLayout: PopupLayout {
        PopupLayout(anchor: model.trayAnchor, count: model.trayChoices.count, width: width)
    }

    // MARK: Letters

    @ViewBuilder private var letterRows: some View {
        // Without capitals there's no shift tile at all, just bare tray where it sat, so delete and the letters keep
        // their places (`KeyboardRows`).
        let rows = KeyboardRows.letters(
            order: model.settings.order, capitals: model.settings.capitalsWithShift, numberRow: numberRow)
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            keyRow(row)
        }
    }

    // MARK: Split

    /// Every row of the layer showing, the bottom row included.
    private var rows: [[RowKey]] {
        let settings = model.settings
        let layer =
            switch model.layer {
            case .letters:
                KeyboardRows.letters(
                    order: settings.order, capitals: settings.capitalsWithShift, numberRow: numberRow)
            case .numbers: KeyboardRows.numbers(order: settings.order, numberRow: numberRow)
            case .phonograms:
                KeyboardRows.phonograms(
                    order: settings.order, capitals: settings.capitalsWithShift, numberRow: numberRow)
            }
        return layer + [bottomKeys]
    }

    /// Each half is a little over a third of the screen, 340pt at most, like Apple's: about 240pt on the open Duo in
    /// portrait (tiles about 42pt wide, wider than an iPhone’s 33pt) and 340pt on its side, with the middle left to
    /// the system's panel.
    private var halfWidth: CGFloat { min(width * 0.36, 340) }

    /// One half of the split keyboard on its own tray, on a five-tile grid.
    private func half(left: Bool) -> some View {
        VStack(spacing: Self.rowGap(at: compact)) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                let halves = KeyboardRows.split(row)
                keyRow(left ? halves.left : halves.right, columns: 5)
            }
        }
        .padding(.horizontal, 3)
        .padding(.top, Self.topInset)
        .padding(.bottom, Self.bottomInset)
        .background(tray)
        .frame(width: halfWidth)
    }

    /// One row of the plan in `KeyboardRows`, laid out by `RowLayout`.
    private func keyRow(_ keys: [RowKey], columns: Int = 10) -> some View {
        KeyRow(height: tile, columns: columns) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                slot(key.slot).rowKey(key)
            }
        }
    }

    @ViewBuilder private func slot(_ slot: KeySlot) -> some View {
        switch slot {
        case .letter(let letter): letterKey(letter)
        case .shift: shiftKey
        case .blank: Color.clear.accessibilityHidden(true)
        case .delete: deleteKey
        case .digit(let digit):
            DigitKey(digit: digit, style: model.settings.numbers, fontSize: markSize) {
                model.tap(symbol: String(digit))
            }
        case .mark(let mark): symbolKey(mark)
        case .marks(let marks):
            HStack(spacing: RowLayout.spacing) {
                ForEach(marks, id: \.self) { mark in
                    symbolKey(mark)
                }
            }
        case .team(let team): teamKey(team)
        case .teams(let teams):
            HStack(spacing: RowLayout.spacing) {
                ForEach(teams, id: \.self) { team in
                    teamKey(team)
                }
            }
        case .phonograms:
            FunctionKey(
                accessibilityLabel: "Phonograms", highlighted: model.layer == .phonograms,
                onTap: { model.togglePhonogramBox() }
            ) {
                Text("sh")
            }
        case .layer:
            FunctionKey(
                accessibilityLabel: model.layer == .letters ? "Numbers" : "Letters",
                onTap: { model.toggleLayer() }
            ) {
                Text(model.layer == .letters ? "123" : "abc")
            }
        case .globe: GlobeKey(host: model.host)
        case .dismiss:
            FunctionKey(accessibilityLabel: "Hide keyboard", onTap: { model.host.dismiss?() }) {
                KeyIcon.dismiss.image
            }
        case .space:
            // Blank, like the canvas's space bar. Held, it moves the cursor.
            SpaceKey(
                onTap: { model.tapSpace() },
                onHold: model.host.moveCursor == nil ? nil : { model.beginTrackpad() },
                onMove: { model.moveCursor(by: $0) },
                onEnd: { model.endTrackpad() },
                tracking: model.trackpad
            )
        case .returnKey:
            FunctionKey(accessibilityLabel: model.field.returnLook.accessibilityLabel, onTap: { model.tapReturn() }) {
                KeyIcon(model.field.returnLook).image
            }
        }
    }

    private func letterKey(_ letter: Character) -> some View {
        LetterKey(
            label: model.label(for: letter),
            color: palette.color(for: LetterKind(letter)),
            cursive: model.settings.cursive,
            fontSize: 26 * Self.scale - 4 * compact,
            lifts: model.trayLetter == nil,
            onTap: { model.tap(letter: letter) },
            onHold: model.settings.phonograms ? { model.hold(letter: letter, at: $0) } : nil,
            onSlide: { model.choose(popupLayout.choice(at: $0, anchor: model.trayAnchor)) },
            onLift: { model.liftFromTray() }
        )
        .accessibilityActions {
            if model.settings.phonograms {
                ForEach(Phonograms.teams(for: Character(model.label(for: letter))), id: \.self) { team in
                    Button(team) { model.tap(team: team) }
                }
            }
        }
    }

    private var shiftKey: some View {
        FunctionKey(
            accessibilityLabel: model.capsLock ? "Caps lock" : "Shift",
            highlighted: model.shifted,
            onTap: { model.tapShift() }
        ) {
            (model.capsLock ? KeyIcon.capsLock : KeyIcon.shift).image
        }
    }

    private var deleteKey: some View {
        FunctionKey(accessibilityLabel: "Delete", repeats: true, onTap: { model.tapDelete() }) {
            KeyIcon.delete.image
        }
    }

    // MARK: Phonograms

    @ViewBuilder private var phonogramRows: some View {
        let rows = KeyboardRows.phonograms(
            order: model.settings.order, capitals: model.settings.capitalsWithShift, numberRow: numberRow)
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            keyRow(row)
        }
    }

    /// A letter team, each letter in its own color as in the long-press popup. It lifts like a letter tile.
    private func teamKey(_ team: String) -> some View {
        let label = model.label(for: team)
        let size = 24 * Self.scale - 4 * compact
        return KeyButton(accessibilityLabel: label, onTap: { model.tap(team: label) }) { pressed in
            TileFace(pressed: pressed) {
                ColoredWord(word: label, size: size, cursive: model.settings.cursive).padding(.bottom, 3)
            }
            .overlay(alignment: .bottom) {
                LiftOverlay(pressed: pressed) {
                    ColoredWord(word: label, size: size * 1.42, cursive: model.settings.cursive).padding(.bottom, 3)
                }
            }
        }
    }

    // MARK: Numbers

    /// Bare tray where shift sits on the letters, then delete exactly where it is on the letters, so switching layers
    /// never moves it (`KeyboardRows.numbers`).
    @ViewBuilder private var numberRows: some View {
        ForEach(
            Array(KeyboardRows.numbers(order: model.settings.order, numberRow: numberRow).enumerated()), id: \.offset
        ) { _, row in
            keyRow(row)
        }
    }

    /// Numerals and marks: a little smaller than letters, and like them, larger on iPad and in the compact preview.
    private var markSize: CGFloat { 22 * Self.scale - 3 * compact }

    /// A mark, which lifts a larger copy above the finger while it's down, like a letter tile.
    private func symbolKey(_ symbol: String) -> some View {
        KeyButton(accessibilityLabel: symbol, onTap: { model.tap(symbol: symbol) }) { pressed in
            TileFace(pressed: pressed) {
                markLabel(symbol, size: markSize)
            }
            .overlay(alignment: .bottom) {
                LiftOverlay(pressed: pressed) { markLabel(symbol, size: markSize * 1.42) }
            }
        }
    }

    private func markLabel(_ symbol: String, size: CGFloat) -> some View {
        Text(symbol)
            .font(TileFont.tile(size: size, cursive: false))
            .foregroundStyle(palette.ink)
            .padding(.bottom, 3)
    }

    // MARK: Bottom row

    /// Runs edge to edge, so 123 lines up under shift and return under delete.
    private var bottomRow: some View {
        keyRow(bottomKeys)
    }

    /// The bottom row for this field: its marks beside space, the globe when the system wants it, and on iPad the
    /// hide-keyboard key.
    private var bottomKeys: [RowKey] {
        KeyboardRows.bottom(
            globe: showsGlobe && model.host.nextKeyboard != nil, field: model.field.kind,
            dismiss: model.host.dismiss != nil && !split, phonograms: model.settings.phonogramBox)
    }
}

import MontessoriCore
import SwiftUI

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

    public static let tileHeight: CGFloat = 46
    public static let rowSpacing: CGFloat = 11
    /// Space above the first row and below the last, as the canvas draws them.
    public static let topInset: CGFloat = 8
    public static let bottomInset: CGFloat = 4
    public static let stripHeight: CGFloat = 44
    /// The wooden tray sits inside the system panel: this much panel shows at its sides and below it, and its corners
    /// are rounded like the panel's, so it reads as a tray set on the panel rather than a square cut into it.
    public static let trayMargin: CGFloat = 4
    public static let trayRadius: CGFloat = 14
    /// The coordinate space keys report their frames and touches in, for the phonogram popup.
    static let space = "keyboard"

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 375

    public init(model: KeyboardModel, showsGlobe: Bool = false, systemBackdrop: Bool = false, compact: CGFloat = 0) {
        self.model = model
        self.showsGlobe = showsGlobe
        self.systemBackdrop = systemBackdrop
        self.compact = min(max(compact, 0), 1)
    }

    /// The keyboard's height for its settings, so the extension can size itself before it draws.
    public static func height(for settings: KeyboardSettings, compact: CGFloat = 0) -> CGFloat {
        let c = min(max(compact, 0), 1)
        let rows = 4 * tile(at: c) + 3 * rowGap(at: c) + topInset + bottomInset + trayMargin
        return rows + (settings.strip == .off ? 0 : stripHeight)
    }

    /// Compact tiles are 36pt with 7pt between rows, and their letters 22pt: still clearly tiles, about a fifth
    /// shorter, and as wide as ever.
    static func tile(at c: CGFloat) -> CGFloat { tileHeight - 10 * c }
    static func rowGap(at c: CGFloat) -> CGFloat { rowSpacing - 4 * c }
    private var tile: CGFloat { Self.tile(at: compact) }

    public var body: some View {
        VStack(spacing: 0) {
            if model.settings.strip != .off {
                StripView(model: model)
            }
            VStack(spacing: Self.rowGap(at: compact)) {
                switch model.layer {
                case .letters: letterRows
                case .numbers: numberRows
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
        .overlay(alignment: .topLeading) {
            if model.trayLetter != nil {
                PhonogramPopup(
                    choices: model.trayChoices,
                    layout: popupLayout,
                    chosen: model.trayChoice,
                    cursive: model.settings.cursive,
                    onPick: { model.pick($0) }
                )
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(
                            with: .scale(
                                scale: 0.96,
                                anchor: UnitPoint(
                                    x: (model.trayAnchor.midX - popupLayout.frame.minX)
                                        / max(popupLayout.frame.width, 1),
                                    y: 1
                                )))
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
        .animation(.easeOut(duration: 0.15), value: model.trayLetter)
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

    private var rows: [[Character]] { model.settings.order.rows }

    private var functionWeight: CGFloat { Self.functionWeight(for: model.settings.order) }

    /// How wide shift and delete are, in tiles: ABC's 8-letter last row fills the grid with them at one tile each.
    static func functionWeight(for order: KeyOrder) -> CGFloat { order == .abc ? 1 : 1.45 }

    @ViewBuilder private var letterRows: some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
            KeyRow(height: tile) {
                if index == rows.count - 1 {
                    // Without capitals there's no shift tile at all, just bare tray where it sat, so delete and the
                    // letters keep their places.
                    if model.settings.capitalsWithShift {
                        shiftKey.keyWeight(functionWeight).keyFills()
                    } else {
                        Color.clear.accessibilityHidden(true).keyWeight(functionWeight).keyFills()
                    }
                }
                ForEach(row, id: \.self) { letter in
                    letterKey(letter)
                }
                if index == rows.count - 1 {
                    deleteKey.keyWeight(functionWeight).keyFills()
                }
            }
        }
    }

    private func letterKey(_ letter: Character) -> some View {
        LetterKey(
            label: model.label(for: letter),
            color: palette.color(for: LetterKind(letter)),
            cursive: model.settings.cursive,
            fontSize: 26 - 4 * compact,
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
            accessibilityLabel: "Shift",
            highlighted: model.shifted,
            onTap: { model.tapShift() }
        ) {
            KeyIcon.shift.image
        }
    }

    private var deleteKey: some View {
        FunctionKey(accessibilityLabel: "Delete", repeats: true, onTap: { model.tapDelete() }) {
            KeyIcon.delete.image
        }
    }

    // MARK: Numbers

    @ViewBuilder private var numberRows: some View {
        KeyRow(height: tile) {
            ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 0], id: \.self) { digit in
                DigitKey(digit: digit, style: model.settings.numbers) { model.tap(symbol: String(digit)) }
            }
        }
        KeyRow(height: tile) {
            ForEach(Array("-/:;()$&@").map(String.init), id: \.self) { symbol in
                symbolKey(symbol)
            }
        }
        // Bare tray where shift sits on the letters, then delete exactly where it is on the letters, so switching
        // layers never moves it. The five marks share the room between.
        KeyRow(height: tile) {
            Color.clear.accessibilityHidden(true).keyWeight(functionWeight).keyFills()
            HStack(spacing: 6) {
                ForEach(Array(".,?!'").map(String.init), id: \.self) { symbol in
                    symbolKey(symbol)
                }
            }
            .keySpan(rows.last?.count ?? 7)
            deleteKey.keyWeight(functionWeight).keyFills()
        }
    }

    private func symbolKey(_ symbol: String) -> some View {
        KeyButton(accessibilityLabel: symbol, onTap: { model.tap(symbol: symbol) }) { pressed in
            TileFace(pressed: pressed) {
                Text(symbol)
                    .font(TileFont.tile(size: 22, cursive: false))
                    .foregroundStyle(palette.ink)
                    .padding(.bottom, 3)
            }
        }
    }

    // MARK: Bottom row

    /// Runs edge to edge, so 123 lines up under shift and return under delete.
    private var bottomRow: some View {
        KeyRow(height: tile) {
            FunctionKey(
                accessibilityLabel: model.layer == .letters ? "Numbers" : "Letters",
                onTap: { model.toggleLayer() }
            ) {
                Text(model.layer == .letters ? "123" : "abc")
            }
            .keyWeight(showsGlobe ? 1.5 : 2.3)
            .keyFills()

            if showsGlobe, let next = model.host.nextKeyboard {
                FunctionKey(accessibilityLabel: "Next keyboard", onTap: next) {
                    Image(systemName: "globe")
                }
                .keyWeight(1.2)
                .keyFills()
            }

            // Blank, like the canvas's space bar.
            FunctionKey(accessibilityLabel: "Space", onTap: { model.tapSpace() }) {
                Color.clear
            }
            .keyWeight(showsGlobe ? 4.6 : 5)
            .keyFills()

            FunctionKey(accessibilityLabel: "Return", onTap: { model.tapReturn() }) {
                KeyIcon.returnKey.image
            }
            .keyWeight(showsGlobe ? 2 : 2.3)
            .keyFills()
        }
    }
}

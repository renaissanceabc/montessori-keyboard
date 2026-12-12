import MontessoriUI
import SwiftUI

/// A blank page with the keyboard under it, for writing without opening another app.
struct PadView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var text: TypedText
    /// The page's width, so writing grows on a wide screen.
    @State private var width: CGFloat = 390
    /// The page's side insets, which the strip keeps clear of while the tray runs under them.
    @State private var sideInsets = EdgeInsets()
    /// The window's size: the page plus its safe area. Read from the layout, not `UIScreen`, so it changes the moment
    /// the iPhone Duo folds or unfolds, or the phone turns.
    @State private var screen = UIScreen.main.bounds.size

    init(initialText: String = "") {
        let typed = TypedText()
        typed.text = initialText
        _text = State(initialValue: typed)
    }

    /// On an iPad the page is a sheet this wide, centered, like a sheet of writing paper, not a line running the
    /// width of a 13-inch iPad. The open iPhone Duo's page runs its full width, like any phone's.
    static let pageWidth: CGFloat = 760

    /// The writing grows with the screen: 34pt on iPhone, 44pt on the open iPhone Duo upright, 52pt on its side and on iPad.
    private var writingSize: CGFloat {
        width >= 700 ? 52 : width >= 600 ? 44 : 34
    }

    /// Compact tiles on a short screen, or an iPhone on its side, like the keyboard in other apps. Reading the
    /// vertical size class redraws this when the phone turns.
    private var compact: CGFloat {
        verticalSizeClass == .compact ? 1 : KeyboardView.compact(screen: screen)
    }

    private var numberRow: Bool { KeyboardView.numberRow(screen: screen) }
    private var split: Bool {
        #if DEBUG
        if DebugScreen.forcesSplit { return true }
        #endif
        return KeyboardView.split(screen: screen)
    }
    private var underSideInsets: Bool { KeyboardView.runsUnderSideInsets(screen: screen) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    // The caret blinks once a second, like the canvas's; it holds still with Reduce Motion.
                    TimelineView(.periodic(from: .now, by: 0.5)) { context in
                        let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate * 2).isMultiple(of: 2)
                        Text("\(text.text)\(Text("|").foregroundStyle(palette.vowel.opacity(on ? 1 : 0)))")
                    }
                    .font(TileFont.writing(writingSize))
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 20)
                    .id("end")
                    .accessibilityLabel(text.text.isEmpty ? "Empty page" : text.text)
                }
                .onChange(of: text.text) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(palette.card)
                    .shadow(color: palette.separator, radius: 1.5, y: 1)
            }
            .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? Self.pageWidth : .infinity)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)

            LiveKeyboard(
                settings: model.settings, text: text, compact: compact, numberRow: numberRow, split: split,
                stripInsets: underSideInsets ? sideInsets : EdgeInsets()
            )
            .ignoresSafeArea(.container, edges: underSideInsets ? .horizontal : [])
        }
        .onGeometryChange(for: EdgeInsets.self) {
            EdgeInsets(top: 0, leading: $0.safeAreaInsets.leading, bottom: 0, trailing: $0.safeAreaInsets.trailing)
        } action: {
            sideInsets = $0
        }
        .onGeometryChange(for: CGSize.self) {
            let insets = $0.safeAreaInsets
            return CGSize(
                width: $0.size.width + insets.leading + insets.trailing,
                height: $0.size.height + insets.top + insets.bottom)
        } action: {
            screen = $0
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        .pageBackground(palette.page)
        .navigationTitle("Pad")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") { text.text = "" }
                    .disabled(text.text.isEmpty)
            }
        }
    }
}

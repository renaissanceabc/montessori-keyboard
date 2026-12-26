import MontessoriCore
import MontessoriUI
import SwiftUI

/// Settings, with the keyboard pinned at the top so every change shows (and sounds) right away. As the settings
/// scroll up, the keyboard settles into a compact one to give them room: it keeps its full width, lined up with
/// the groups below, while its tiles get shorter and its rows and padding tighter. It follows the finger.
struct SettingsView: View {
    /// Points of scrolling over which the keyboard settles.
    static let settleDistance: CGFloat = 120
    /// The gap above the keyboard.
    static let topGap: CGFloat = 8
    /// A solid band of page color under the keyboard, so a row passing under it never shows as ghosted half letters.
    static let bottomGap: CGFloat = 6
    static let panelRadius: CGFloat = 14
    /// How far below that band the rows fade out.
    static let fade: CGFloat = 28

    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var previewText = TypedText(limit: 200)
    @State private var scrolled: CGFloat = 0
    /// Two panes, the keyboard beside the settings, when the page is at least `twoPaneWidth` wide.
    @State private var wide = false

    /// An iPad in landscape (1133pt and up), or a 13-inch iPad in portrait (1032pt).
    static let twoPaneWidth: CGFloat = 1000
    static let settingsPaneWidth: CGFloat = 400

    /// 0 at rest, 1 once the settings have scrolled `settleDistance`, eased at both ends so the keyboard starts and
    /// finishes settling gently rather than at a constant rate.
    private var settle: CGFloat {
        let t = min(max(scrolled / Self.settleDistance, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The pinned area's height at rest. The settings start under it, and it never changes while scrolling, so the
    /// scroll content never relayouts.
    private var restHeight: CGFloat {
        KeyboardView.height(for: previewSettings) + Self.topGap + Self.bottomGap
    }

    var body: some View {
        Group {
            if wide { twoPanes } else { pinned }
        }
        .onGeometryChange(for: Bool.self) {
            $0.size.width >= Self.twoPaneWidth
        } action: {
            wide = $0
        }
        .pageBackground(palette.page)
        // The native bar stays up on every page in this stack, so push and pop (and swipe back) are Apple's own.
        // The title stays inline: the pinned keyboard is the page's header, and a large title above it showed as an
        // empty band (the settings scroll under the keyboard, not under the bar).
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    PadView()
                } label: {
                    Image(systemName: "pencil.line")
                }
                .accessibilityLabel("Open a blank pad")
            }
        }
        .onAppear { model.refreshStatus() }
    }

    /// iPhone, the folded and open Duo, and an iPad in portrait up to 11 inches: the keyboard pinned above the
    /// settings, settling into a compact one as they scroll under it.
    private var pinned: some View {
        VStack(spacing: 0) {
            // The settings scroll under the pinned preview. Their top margin is the preview's rest height, fixed, so
            // only the small keyboard relayouts as it settles.
            ZStack(alignment: .top) {
                ScrollView {
                    groups
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                        .readableWidth()
                }
                .contentMargins(.top, restHeight, for: .scrollContent)
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: { _, offset in
                    scrolled = offset
                }

                preview
            }
        }
    }

    /// An iPad in landscape, or a 13-inch in portrait: the settings in a column on the left, like the iPad's own
    /// Settings, and on the right a page to write on with the keyboard docked under it, as in any app. Every change,
    /// the strip included, shows on the real keyboard at once, and the keyboard stays put while the settings scroll.
    private var twoPanes: some View {
        HStack(spacing: 0) {
            ScrollView {
                groups
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
            }
            .frame(width: Self.settingsPaneWidth)
            Rectangle().fill(palette.separator).frame(width: 1).ignoresSafeArea(edges: .bottom)
            VStack(spacing: 0) {
                ScrollView {
                    Text("\(previewText.text)\(Text("|").foregroundStyle(palette.vowel))")
                        .font(TileFont.writing(48))
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 22)
                        .accessibilityLabel(previewText.text.isEmpty ? "Empty page" : previewText.text)
                }
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(palette.card)
                        .shadow(color: palette.separator, radius: 1.5, y: 1)
                }
                .overlay(alignment: .topTrailing) {
                    if previewText.text.isEmpty {
                        Text("Try the tiles below")
                            .font(TileFont.text(15))
                            .foregroundStyle(palette.muted)
                            .padding(24)
                    }
                }
                .padding(20)
                LiveKeyboard(settings: model.settings, text: previewText)
            }
        }
    }

    /// The settings themselves, the same in both layouts.
    private var groups: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 18) {
            KeyboardStatusCard()
            SettingsGroup(title: "Keyboard") {
                SegmentRow(
                    title: "Order", selection: $model.settings.order,
                    options: [(.abc, "ABC"), (.qwerty, "QWERTY")])
                SegmentRow(
                    title: "Letter shapes", selection: $model.settings.cursive,
                    options: [(false, "Print"), (true, "Cursive")])
                ToggleRow(title: "Capitals with shift", isOn: $model.settings.capitalsWithShift)
                if model.settings.capitalsWithShift {
                    ToggleRow(title: "Start sentences with a capital", isOn: $model.settings.sentenceCapitals)
                }
            }
            SettingsGroup(title: "Learning") {
                ToggleRow(title: "Phonograms on long press", isOn: $model.settings.phonograms)
                LinkRow(title: "Strip", value: model.settings.strip.title) { StripOptionsView() }
                LinkRow(title: "Numbers", value: model.settings.numbers.title) { NumbersOptionsView() }
            }
            SettingsGroup(
                title: "Sound",
                footer: "Tap the tiles above to hear them."
            ) {
                ToggleRow(title: "Say letter sounds", isOn: $model.settings.letterSounds)
                ToggleRow(title: "Key clicks", isOn: $model.settings.keyClicks)
            }
            SettingsGroup(title: "More") {
                LinkRow(title: "Setup guide") { GuideView() }
                LinkRow(title: "About and source code") { AboutView() }
            }
        }

    }

    /// The pinned keyboard. The preview never shows the strip: it's there to try the tiles. Its keys sit on a rounded
    /// piece of the gray iOS draws behind them in other apps. The page color behind it hides the rows passing under,
    /// and they fade out just below its edge.
    private var preview: some View {
        LiveKeyboard(settings: previewSettings, text: previewText, compact: settle, panel: false)
            .background(
                palette.systemBand, in: RoundedRectangle(cornerRadius: Self.panelRadius, style: .continuous)
            )
            .padding(.horizontal, 12)
            .readableWidth()
            .padding(.top, Self.topGap)
            .padding(.bottom, Self.bottomGap)
            .background(palette.page)
            // Rows fade out as they slide under the keyboard rather than being cut flat, and the panel's own edge is
            // the divider, so there's no separate line or empty band below it.
            .overlay(alignment: .bottom) {
                LinearGradient(
                    stops: [
                        .init(color: palette.page, location: 0),
                        .init(color: palette.page.opacity(0.85), location: 0.35),
                        .init(color: palette.page.opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
                .frame(height: Self.fade)
                // Hangs entirely below the band, so it never covers the panel's own rounded edge.
                .offset(y: Self.fade)
                .opacity(min(max(scrolled / 16, 0), 1))
                .allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Keyboard preview")
            .accessibilitySortPriority(1)
    }

    private var previewSettings: KeyboardSettings {
        var settings = model.settings
        settings.strip = .off
        return settings
    }
}

/// What the strip above the tiles shows.
struct StripOptionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        OptionsPage(title: "Strip", subtitle: "What the row above the tiles shows. It never autocorrects.") {
            OptionCard(
                title: StripMode.rhymes.title, detail: "Rhyming words to swap in.",
                selected: model.settings.strip == .rhymes, action: { pick(.rhymes) }
            ) {
                MiniRhymes(words: ["dig", "wig", "fig"])
            }
            OptionCard(
                title: StripMode.puzzleWords.title,
                detail: "Words you can’t sound out that start like yours, and rhymes once it has some.",
                selected: model.settings.strip == .puzzleWords, action: { pick(.puzzleWords) }
            ) {
                MiniRhymes(words: ["was", "we", "what"])
            }
            OptionCard(
                title: StripMode.letters.title, detail: "Tap a letter to change it.",
                selected: model.settings.strip == .letters, action: { pick(.letters) }
            ) {
                MiniStrip {
                    ForEach(["p", "i", "g"], id: \.self) { MiniChip(text: $0, letter: true) }
                }
            }
            OptionCard(
                title: StripMode.off.title, detail: "Nothing. Just the tiles.", selected: model.settings.strip == .off,
                action: { pick(.off) }
            ) {
                MiniStrip { EmptyView() }
            }
        }
    }

    private func pick(_ mode: StripMode) {
        model.settings.strip = mode
    }
}

/// How the 123 keys show quantity.
struct NumbersOptionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        return OptionsPage(title: "Numbers", subtitle: "How the 123 keys show quantity.") {
            card(.beads, "Each key shows its number as bead-stair beads, so 3 is always three pink beads.")
            card(.rods, "Red and blue stripes, like the number rods. One stripe per unit.")
            card(.plain, "Numerals only.")
            SettingsGroup(
                title: "Typed numbers",
                footer:
                    "In the strip above the tiles: units green, tens blue, hundreds red. Not when the strip is Quiet."
            ) {
                ToggleRow(title: "Place-value colors", isOn: $model.settings.placeValueColors)
            }
        }
    }

    private func card(_ style: NumberStyle, _ detail: String) -> some View {
        OptionCard(
            title: style.title, detail: detail, selected: model.settings.numbers == style,
            action: { model.settings.numbers = style }
        ) {
            MiniNumbers(style: style)
        }
    }
}

struct OptionsPage<Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(subtitle)
                    .font(TileFont.text(15))
                    .foregroundStyle(palette.ink2)
                content
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
            .readableWidth()
        }
        .pageBackground(palette.page)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

struct MiniStrip<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 5) { content }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
            .background(palette.systemBand, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The rhymes as the strip shows them: three words in equal slots with a thin line between, no chips and no label.
struct MiniRhymes: View {
    var words: [String]
    @Environment(\.palette) private var palette

    var body: some View {
        MiniStrip {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                if index > 0 { Rectangle().fill(palette.stripLine).frame(width: 1, height: 22) }
                MiniWord(text: word, size: 19)
                    .padding(.bottom, 3)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// A word in tile colors, blue vowels and red consonants.
struct MiniWord: View {
    var text: String
    var size: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, ch in
                Text(String(ch)).foregroundStyle(palette.color(for: LetterKind(ch)))
            }
        }
        .font(TileFont.tile(size: size, cursive: false))
    }
}

struct MiniChip: View {
    var text: String
    var letter = false
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: letter ? 5 : 7, style: .continuous)
        MiniWord(text: text, size: 19)
            .padding(.horizontal, letter ? 0 : 9)
            .padding(.bottom, letter ? 2 : 3)
            .frame(width: letter ? 26 : nil, height: 32)
            .background(palette.chipTop, in: shape)
            .background(shape.fill(palette.tileEdge).offset(y: 1))
    }
}

struct MiniNumbers: View {
    var style: NumberStyle
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { digit in
                VStack(spacing: 3) {
                    Text(String(digit)).font(TileFont.tile(size: 19, cursive: false)).foregroundStyle(palette.ink)
                    NumberMarks(digit: digit, style: style)
                }
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(
                    LinearGradient(colors: [palette.tileTop, palette.tileBottom], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.tileEdge).offset(y: 1.5))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 56)
        .background(palette.systemBand, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The first card in Settings: whether the keyboard is on, and what Full Access adds.
///
/// Keyboard on or off is read from the system's list of keyboards, so it's always right. Full Access isn't shown as on
/// or off: iOS tells only the keyboard, and a keyboard without it can't write anything the app could read. So the card
/// says what it's for and where to turn it on, rather than guess.
struct KeyboardStatusCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var checkText = ""
    @FocusState private var checking: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if model.keyboardEnabled { on } else { off }
        }
        .background(model.keyboardEnabled ? palette.card : palette.paper, in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(model.keyboardEnabled ? palette.line : palette.consonant.opacity(0.35)) }
    }

    /// Off: the one thing to do, with the button to do it.
    private var off: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle().fill(palette.consonant).frame(width: 10, height: 10).accessibilityHidden(true)
                Text("The keyboard is off").font(TileFont.text(16, weight: .semibold)).foregroundStyle(palette.ink)
            }
            Text("Turn on Montessori Keyboard in \(Device.name) Settings, under Keyboards, to use it in every app.")
                .font(TileFont.text(14))
                .foregroundStyle(palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.openSettings()
            } label: {
                Text("Open Settings")
                    .font(TileFont.text(15.5, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(palette.paper)
                    .background(palette.ink, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(14)
        .accessibilityElement(children: .contain)
    }

    /// On: a quiet confirmation, then Full Access as a row that opens Settings.
    private var on: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.success).accessibilityHidden(true)
                Text("The keyboard is on").foregroundStyle(palette.ink)
                Spacer(minLength: 0)
            }
            .font(TileFont.text(15.5, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            Rectangle().fill(palette.separator).frame(height: 1)
            Button {
                model.openSettings()
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.callout)
                        .foregroundStyle(palette.vowel)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sounds and clicks").font(TileFont.text(15.5)).foregroundStyle(palette.ink)
                        Text(fullAccessLine)
                            .font(TileFont.text(13, relativeTo: .footnote))
                            .foregroundStyle(model.fullAccess == .off ? palette.consonant : palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if model.fullAccess == .on {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.success)
                            .accessibilityHidden(true)
                    }
                    Chevron()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Settings")
            if model.fullAccess == .unknown { check }
        }
        .onChange(of: model.fullAccess) { _, now in
            if now != .unknown { checking = false }
        }
    }

    private var fullAccessLine: String {
        switch model.fullAccess {
        case .on: "On. Allow Full Access is on."
        case .off: "Off. Turn on Allow Full Access, in Settings under Keyboards."
        case .unknown: "Need Allow Full Access, in Settings under Keyboards"
        }
    }

    /// The app can't read Full Access, but the keyboard reports it the moment it shows, here too.
    private var check: some View {
        TextField(
            "", text: $checkText,
            prompt: Text("Tap here and type with Montessori Keyboard to check").foregroundStyle(palette.muted),
            axis: .vertical
        )
        .font(TileFont.text(14))
        .focused($checking)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
        .background(palette.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.line) }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .accessibilityLabel("Check Full Access")
        .accessibilityHint("Type here with Montessori Keyboard to check")
    }
}

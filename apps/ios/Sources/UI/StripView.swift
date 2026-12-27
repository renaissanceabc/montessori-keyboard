import MontessoriCore
import SwiftUI

/// A word drawn in tile colors: blue vowels, red consonants.
struct ColoredWord: View {
    var word: String
    /// The letters' size, or the largest a word too long for `maxWidth` can have.
    var size: CGFloat
    var cursive: Bool
    var maxWidth: CGFloat = .infinity
    @Environment(\.palette) private var palette

    var body: some View {
        let size = TileFont.fitting(word, size: size, cursive: cursive, width: maxWidth)
        Group {
            if cursive {
                CursiveLetters(text: word, size: size, styled: colored)
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(word.enumerated()), id: \.offset) { _, ch in
                        Text(String(ch)).foregroundStyle(palette.color(for: LetterKind(ch)))
                    }
                }
                .font(TileFont.tile(size: size, cursive: false))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word)
    }

    /// The word as one Text, each letter in its color, so cursive joins and keeps its loops.
    private var colored: Text {
        word.reduce(Text("")) { text, ch in
            text + Text(String(ch)).foregroundStyle(palette.color(for: LetterKind(ch)))
        }
    }
}

/// A small tile in the strip: a rhyme, or one letter of the word being changed.
struct Chip: View {
    var text: String
    var cursive: Bool
    var selected = false
    /// A tile of the word mat: 26×32 for a letter, 14pt wider for each more letter of a team.
    var letter = false
    var onTap: () -> Void

    var body: some View {
        // A plain Button, not KeyButton, so the strip's horizontal scroll still works.
        Button(action: onTap) {
            ColoredWord(word: text, size: 19, cursive: cursive)
                .padding(.horizontal, letter ? 0 : 9)
                .padding(.bottom, letter ? 2 : 3)
                .frame(width: letter ? 26 + 14 * CGFloat(max(text.count - 1, 0)) : nil)
        }
        .buttonStyle(ChipStyle(selected: selected, cornerRadius: letter ? 5 : 7))
        .accessibilityLabel(text)
        .accessibilityHint(selected ? "Type a letter to replace it" : "Picks this letter to change")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A strip chip, as the canvas's Strip board draws it: flat paper on a 1pt edge in maple, a small tile in walnut.
/// The chosen letter gets a blue ring outside it and stays up.
struct ChipStyle: ButtonStyle {
    var selected: Bool
    var cornerRadius: CGFloat
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let pressed = configuration.isPressed
        configuration.label
            .frame(maxHeight: .infinity)
            .background(
                shape.fill(
                    LinearGradient(colors: [palette.chipTop, palette.chipBottom], startPoint: .top, endPoint: .bottom))
            )
            .tileOutline(palette, cornerRadius: cornerRadius)
            .background(shape.fill(palette.tileEdge).offset(y: pressed ? 0 : palette.chipDepth))
            .offset(y: pressed ? palette.chipDepth : 0)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: 32)
            .overlay {
                if selected {
                    shape.inset(by: -2).stroke(palette.vowel, lineWidth: 2)
                }
            }
            .animation(pressed ? nil : .easeOut(duration: 0.08), value: pressed)
    }
}

/// One rhyme in the strip: the word in tile colors, filling its third of the strip.
/// It has no chip; pressing it shows a soft paper patch behind the word.
struct RhymeSlot: View {
    var word: String
    /// The word it swaps out, for VoiceOver's hint.
    var replaces: String
    var cursive: Bool
    /// The slot's width, less a little room between words.
    var maxWidth: CGFloat
    var onTap: () -> Void

    @Environment(\.palette) private var palette
    // Match the letter keys' touch handling. A SwiftUI Button here can win a touch
    // in the row below when the first set of suggestions appears.
    @State private var pressed = false
    @State private var frame: CGRect = .zero

    var body: some View {
        ColoredWord(word: word, size: 21 * KeyboardView.scale, cursive: cursive, maxWidth: maxWidth)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.chipTop)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .opacity(pressed ? 1 : 0)
            )
            .animation(pressed ? nil : .easeOut(duration: 0.08), value: pressed)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(KeyboardView.space))
            } action: {
                frame = $0
            }
            .gesture(
                KeyTouch(
                    onDown: { pressed = true },
                    onMove: { pressed = frame.contains($0) },
                    onUp: {
                        if pressed { onTap() }
                        pressed = false
                    },
                    onCancel: { pressed = false })
            )
            .accessibilityLabel(word)
            .accessibilityHint("Replaces \(replaces)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
    }
}

/// A number in the Montessori place-value colors: units green, tens blue, hundreds red, and green again for thousands.
struct PlaceValueNumber: View {
    var digits: [PlaceValue.Digit]
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(digits.enumerated()), id: \.offset) { _, digit in
                Text(String(digit.character))
                    .foregroundStyle(digit.place.map(palette.color(for:)) ?? palette.ink)
            }
        }
        .font(TileFont.tile(size: 26 * KeyboardView.scale, cursive: false))
        .padding(.bottom, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(digits.map(\.character)))
    }
}

/// The strip above the tiles.
struct StripView: View {
    @Bindable var model: KeyboardModel
    @Environment(\.palette) private var palette
    @State private var width: CGFloat = .infinity

    /// The room at each side of the rhymes, and between a word and its slot's edges.
    private static let sideRoom: CGFloat = 8
    private static let wordRoom: CGFloat = 2

    /// The widest a rhyme can be drawn. Any iPhone's third of the strip holds every rhyme at full size; on the open
    /// iPhone Duo, where the strip sits over the left half, the longest ("another", "squeeze") are drawn smaller.
    static func rhymeWidth(strip: CGFloat) -> CGFloat {
        let slots = CGFloat(KeyboardModel.rhymeSlots)
        return (strip - 2 * sideRoom - (slots - 1)) / slots - 2 * wordRoom
    }

    var body: some View {
        // The clear layer keeps the strip its full height when there's nothing in it. Without it an empty strip had
        // no content for the frame to size, so it took no room: the keyboard came out 44pt shorter than the height
        // the extension asks iOS for, and the hosting view centered it, leaving a blank band above and below the keys.
        ZStack(alignment: .leading) {
            Color.clear
            if model.settings.placeValueColors, !model.number.isEmpty {
                PlaceValueNumber(digits: model.number)
                    .frame(maxWidth: .infinity)
            } else {
                switch model.settings.strip {
                case .rhymes, .puzzleWords: words
                case .letters: letters
                case .off: EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: KeyboardView.stripHeight)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
    }

    /// Three rhymes or puzzle words in three equal slots, like the system suggestion bar. With none, the strip is blank.
    @ViewBuilder private var words: some View {
        let words = model.stripWords
        if !words.isEmpty {
            HStack(spacing: 0) {
                ForEach(0..<KeyboardModel.rhymeSlots, id: \.self) { index in
                    if index > 0, index < words.count {
                        Rectangle().fill(palette.stripLine).frame(width: 1, height: 24)
                    }
                    if index < words.count {
                        RhymeSlot(
                            word: words[index], replaces: model.trailing?.word ?? "", cursive: model.settings.cursive,
                            maxWidth: Self.rhymeWidth(strip: width)
                        ) {
                            model.swap(to: words[index])
                        }
                    } else {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, Self.sideRoom)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(wordsLabel)
        }
    }

    private var wordsLabel: String {
        guard !model.rhymes.isEmpty else { return "Puzzle words" }
        return model.trailing.map { "Rhymes with \($0.word)" } ?? "Rhymes"
    }

    @ViewBuilder private var letters: some View {
        if let trailing = model.trailing {
            HStack(spacing: 6) {
                ForEach(Array(model.pieces.enumerated()), id: \.offset) { index, piece in
                    Chip(
                        text: piece, cursive: model.settings.cursive, selected: model.selectedLetter == index,
                        letter: true
                    ) {
                        model.select(letterAt: index)
                    }
                }
            }
            .padding(.horizontal, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Letters in \(trailing.word)")
        }
    }
}

extension View {
    /// iOS 26 blurs scroll content near a scroll view's edges, which in a strip this short blurs every chip.
    @ViewBuilder func noScrollEdgeEffect() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true)
        } else {
            self
        }
    }
}

import SwiftUI

/// Where the phonogram popup and its choices sit, in the keyboard's coordinate space (`KeyboardView.space`).
/// The letter's own tile sits over the held key, like Apple's accent picker, and its teams run on to the right (or,
/// near the right edge, around it).
/// A keyboard can't draw above its own frame, so over the top row the popup stops at the keyboard's top edge.
struct PopupLayout: Equatable {
    /// A choice's size on iPhone. On iPad it grows with the keys (`KeyboardView.scale`).
    static let chip = CGSize(width: 38, height: 44)
    static let gap: CGFloat = 5
    static let inset: CGFloat = 6
    static let margin: CGFloat = 4

    let frame: CGRect
    let chips: [CGRect]

    init(anchor: CGRect, count: Int, width: CGFloat, scale: CGFloat = 1) {
        let n = CGFloat(max(count, 1))
        let chip = CGSize(width: Self.chip.width * scale, height: Self.chip.height * scale)
        let room = (width - 2 * Self.margin - 2 * Self.inset - (n - 1) * Self.gap) / n
        let chipWidth = min(chip.width, room)
        let size = CGSize(
            width: n * chipWidth + (n - 1) * Self.gap + 2 * Self.inset,
            height: chip.height + 2 * Self.inset + 2
        )
        let x = min(max(anchor.midX - Self.inset - chipWidth / 2, Self.margin), width - Self.margin - size.width)
        let y = max(anchor.minY - 4 - size.height, 0)
        frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
        let slots = (0..<max(count, 0)).map { index in
            CGRect(
                x: x + Self.inset + CGFloat(index) * (chipWidth + Self.gap),
                y: y + Self.inset,
                width: chipWidth,
                height: chip.height
            )
        }
        // Near an edge the popup can't center on the key, so the letter takes whichever slot is nearest it and the
        // teams fill the rest in order. The finger starts on the letter, so a wobble before sliding keeps it.
        let home = slots.indices.min { abs(slots[$0].midX - anchor.midX) < abs(slots[$1].midX - anchor.midX) } ?? 0
        chips = slots.indices.map { choice in
            if choice == 0 { return slots[home] }
            return slots[choice <= home ? choice - 1 : choice]
        }
    }

    /// The choice under the finger: the nearest tile across, while the finger stays near the popup and the held
    /// key. Sliding well away chooses nothing, so lifting there types nothing.
    func choice(at point: CGPoint, anchor: CGRect) -> Int? {
        guard point.y >= frame.minY - 40, point.y <= anchor.maxY + 24,
            point.x >= frame.minX - 24, point.x <= frame.maxX + 24
        else { return nil }
        return chips.indices.min { abs(chips[$0].midX - point.x) < abs(chips[$1].midX - point.x) }
    }
}

/// The letter and its teams on a darker tray over the held tile. The one under the finger is lit and outlined;
/// lifting types it. If the finger lifted away from them all, the popup stays and its tiles can be tapped.
struct PhonogramPopup: View {
    var choices: [String]
    var layout: PopupLayout
    var chosen: Int?
    var cursive: Bool
    var onPick: (Int) -> Void
    /// VoiceOver's escape gesture closes the popup without typing.
    var onClose: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.popup)
                .shadow(color: palette.popupShadow, radius: 8, y: 6)
                .frame(width: layout.frame.width, height: layout.frame.height)
            ForEach(Array(zip(choices.indices, choices)), id: \.0) { index, choice in
                let chip = layout.chips[index]
                Button {
                    onPick(index)
                } label: {
                    PopupChip(text: choice, cursive: cursive, chosen: chosen == index, width: chip.width)
                }
                .buttonStyle(.plain)
                .frame(width: chip.width, height: chip.height)
                // Spelled out: VoiceOver would try to read "igh" or "ck" as a word.
                .accessibilityLabel(Text(choice).speechSpellsOutCharacters())
                .accessibilityInputLabels([choice])
                .accessibilityAddTraits(chosen == index ? .isSelected : [])
                .offset(x: chip.minX - layout.frame.minX, y: chip.minY - layout.frame.minY)
            }
        }
        .frame(width: layout.frame.width, height: layout.frame.height, alignment: .topLeading)
        .offset(x: layout.frame.minX, y: layout.frame.minY)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Letter teams")
        .accessibilityAction(.escape) { onClose() }
    }
}

private struct PopupChip: View {
    var text: String
    var cursive: Bool
    var chosen: Bool
    var width: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ColoredWord(word: text, size: 20 * KeyboardView.scale, cursive: cursive, maxWidth: width - 2)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if chosen {
                    shape.fill(palette.tilePressed)
                } else {
                    shape.fill(
                        LinearGradient(
                            colors: [palette.tileTop, palette.tileBottom], startPoint: .top, endPoint: .bottom))
                }
            }
            .tileOutline(palette, cornerRadius: 7)
            .background {
                if !chosen { shape.fill(palette.tileEdge).offset(y: 2) }
            }
            .overlay {
                if chosen { shape.strokeBorder(palette.vowel, lineWidth: 3) }
            }
    }
}

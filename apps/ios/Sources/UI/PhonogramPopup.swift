import SwiftUI

/// Where the phonogram popup and its choices sit, in the keyboard's coordinate space (`KeyboardView.space`).
/// The letter's own tile sits over the held key, like Apple's accent picker, and its teams run on to the right (or,
/// near the right edge, around it).
/// A keyboard can't draw above its own frame, so over the top row the popup stops at the keyboard's top edge.
struct PopupLayout: Equatable {
    static let chip = CGSize(width: 38, height: 44)
    static let gap: CGFloat = 5
    static let inset: CGFloat = 6
    static let margin: CGFloat = 4

    let frame: CGRect
    let chips: [CGRect]

    init(anchor: CGRect, count: Int, width: CGFloat) {
        let n = CGFloat(max(count, 1))
        let room = (width - 2 * Self.margin - 2 * Self.inset - (n - 1) * Self.gap) / n
        let chipWidth = min(Self.chip.width, room)
        let size = CGSize(
            width: n * chipWidth + (n - 1) * Self.gap + 2 * Self.inset,
            height: Self.chip.height + 2 * Self.inset + 2
        )
        let x = min(max(anchor.midX - Self.inset - chipWidth / 2, Self.margin), width - Self.margin - size.width)
        let y = max(anchor.minY - 4 - size.height, 0)
        frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
        let slots = (0..<max(count, 0)).map { index in
            CGRect(
                x: x + Self.inset + CGFloat(index) * (chipWidth + Self.gap),
                y: y + Self.inset,
                width: chipWidth,
                height: Self.chip.height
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
///
/// It opens out of the held tile, as one object: the lifted copy of the letter (`LiftedTile`) settles into the
/// letter's place in the popup, the tray widens out from behind it, and the teams follow, nearest first, sliding
/// out from the letter. Closing is a quick fade (`KeyboardView`).
struct PhonogramPopup: View {
    var choices: [String]
    var layout: PopupLayout
    /// The held key's frame, in the keyboard's coordinate space: where the lifted letter was.
    var anchor: CGRect
    var chosen: Int?
    var cursive: Bool
    var onPick: (Int) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    /// The opening: a strong ease-out, so it moves the moment the hold lands (a spring starts from rest, which
    /// reads as a lag under the finger).
    static let opening = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)
    /// How long each team waits after the one before it, nearer the letter first.
    static let stagger = 0.025

    var body: some View {
        let home = layout.chips.first ?? .zero
        // The tray starts as a frame around the letter's tile and widens to hold them all.
        let tray = open ? layout.frame : home.insetBy(dx: -PopupLayout.inset, dy: -PopupLayout.inset)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.popup)
                .shadow(color: palette.popupShadow, radius: 8, y: 6)
                .frame(width: tray.width, height: tray.height)
                .offset(x: tray.minX - layout.frame.minX, y: tray.minY - layout.frame.minY)
                .animation(reduceMotion ? nil : Self.opening, value: open)
                // Solid almost at once, so the tiles under it never show through as it widens.
                .opacity(open ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.06), value: open)
            ForEach(Array(zip(choices.indices, choices)), id: \.0) { index, choice in
                let chip = layout.chips[index]
                Button {
                    onPick(index)
                } label: {
                    PopupChip(text: choice, cursive: cursive, chosen: chosen == index)
                }
                .buttonStyle(.plain)
                .frame(width: chip.width, height: chip.height)
                .modifier(index == 0 ? arrival(letter: chip) : arrival(team: chip, from: home))
                .accessibilityLabel(choice)
                .offset(x: chip.minX - layout.frame.minX, y: chip.minY - layout.frame.minY)
            }
        }
        .frame(width: layout.frame.width, height: layout.frame.height, alignment: .topLeading)
        .offset(x: layout.frame.minX, y: layout.frame.minY)
        .onAppear {
            open = true
        }
    }

    /// The letter's tile starts where the lifted copy was, at its size, and settles into its slot.
    private func arrival(letter chip: CGRect) -> Arrival {
        // LiftedTile: 1.35 times the key's height, its bottom a quarter of the way down the key.
        let lifted = CGRect(
            x: anchor.midX - anchor.width * 0.69,
            y: anchor.minY + anchor.height * (0.26 - 1.35),
            width: anchor.width * 1.38,
            height: anchor.height * 1.35
        )
        return Arrival(
            open: open,
            offset: CGSize(width: lifted.midX - chip.midX, height: lifted.midY - chip.midY),
            scale: max(lifted.height / max(chip.height, 1), 1),
            opacity: 1,
            animation: reduceMotion ? nil : Self.opening
        )
    }

    /// A team slides a little way out from the letter and fades in, after the ones nearer the letter.
    private func arrival(team chip: CGRect, from home: CGRect) -> Arrival {
        let distance = abs(chip.midX - home.midX)
        let rank = (distance / (chip.width + PopupLayout.gap)).rounded()
        return Arrival(
            open: open,
            offset: CGSize(width: (home.midX - chip.midX) * 0.35, height: 0),
            scale: 0.9,
            opacity: 0,
            animation: reduceMotion ? nil : Self.opening.delay(0.04 + Self.stagger * max(rank - 1, 0))
        )
    }
}

/// Where a popup tile starts before the popup has opened, and how it gets to its place.
private struct Arrival: ViewModifier {
    var open: Bool
    var offset: CGSize
    var scale: CGFloat
    var opacity: Double
    var animation: Animation?

    func body(content: Content) -> some View {
        content
            .scaleEffect(open ? 1 : scale)
            .offset(open ? .zero : offset)
            .opacity(open ? 1 : opacity)
            .animation(animation, value: open)
    }
}

private struct PopupChip: View {
    var text: String
    var cursive: Bool
    var chosen: Bool
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ColoredWord(word: text, size: 20, cursive: cursive)
            .minimumScaleFactor(0.6)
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
            .background {
                if !chosen { shape.fill(palette.tileEdge).offset(y: 2) }
            }
            .overlay {
                if chosen { shape.strokeBorder(palette.vowel, lineWidth: 3) }
            }
            // The tile under the finger rises a little, so sliding across the teams is felt as well as seen.
            .scaleEffect(chosen && !reduceMotion ? 1.06 : 1, anchor: .bottom)
            .animation(.spring(duration: 0.16, bounce: 0.2), value: chosen)
    }
}

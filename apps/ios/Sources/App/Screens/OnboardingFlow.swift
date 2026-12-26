import MontessoriUI
import SwiftUI

/// First launch: Welcome, Turn it on, Make it yours, Try it. Done lands in Settings without the gate, since a grown-up is holding the phone.
struct OnboardingFlow: View {
    enum Step: Hashable { case setup, choose, tryIt }

    @Environment(AppModel.self) private var model
    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView { path.append(.setup) }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .setup: SetupView { path.append(.choose) }
                    case .choose: ChooseView { path.append(.tryIt) }
                    case .tryIt:
                        TryItView {
                            model.unlocked = true
                            model.onboarded = true
                        }
                    }
                }
        }
    }
}

struct WelcomeView: View {
    var next: () -> Void
    @Environment(\.palette) private var palette
    /// An iPad, or the open iPhone Duo: the page fills the screen instead of sitting in a phone-sized column.
    @State private var wide = false
    /// A short screen: the folded iPhone Duo or an iPhone SE.
    @State private var short = false

    /// Wide from here: the open Duo (669pt) stays a phone page, every iPad (744pt and up) fills.
    static let wideWidth: CGFloat = 700

    var body: some View {
        Group {
            if wide {
                // Centered while it fits; at a large Dynamic Type size it scrolls rather than run off the screen.
                ViewThatFits(in: .vertical) {
                    widePage
                    ScrollView { widePage }
                }
            } else {
                phonePage
            }
        }
        .onGeometryChange(for: Bool.self) {
            $0.size.width >= Self.wideWidth
        } action: {
            wide = $0
        }
        .onGeometryChange(for: Bool.self) {
            $0.size.height < 720
        } action: {
            short = $0
        }
        .pageBackground(palette.paper)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The phone page. On a short screen (the folded iPhone Duo, 678pt tall, or an iPhone SE) the tiles and gaps
    /// shrink so it all fits; past that, or at a large Dynamic Type size, it scrolls rather than cut lines short, and
    /// the button stays at the bottom either way.
    private var phonePage: some View {
        ScrollView {
            VStack(spacing: short ? 18 : 30) {
                TileTrio(size: short ? 52 : 70).padding(.top, short ? 28 : 40)
                heading(large: false)
                VStack(alignment: .leading, spacing: short ? 12 : 18) {
                    ForEach(Self.points, id: \.title) { point($0, large: false) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .readableWidth()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            start(large: false)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .readableWidth()
                .background(palette.paper)
        }
    }

    /// The same page at iPad scale: bigger tiles and type, the four points as cards in two columns, and the whole
    /// page centered in the screen's height, so it fills an iPad rather than its top third.
    private var widePage: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(spacing: 48) {
                TileTrio(size: 112)
                heading(large: true)
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16
                ) {
                    ForEach(Self.points, id: \.title) { point($0, large: true) }
                }
                start(large: true)
                    .frame(maxWidth: 440)
            }
            .frame(maxWidth: 860)
            Spacer(minLength: 24)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }

    private func heading(large: Bool) -> some View {
        ScreenHeading(
            title: "A keyboard for\nyoung learners", subtitle: "The moveable alphabet, as a keyboard for every app",
            centered: true, large: large)
    }

    private func start(large: Bool) -> some View {
        VStack(spacing: 10) {
            Text("Takes about a minute").font(TileFont.text(large ? 16 : 13.5)).foregroundStyle(palette.muted)
            PrimaryButton("Set up keyboard", action: next)
        }
    }

    private enum Icon { case ab, tile, symbol(String) }

    private struct Point {
        var icon: Icon
        var title: String
        var detail: String
    }

    private static var points: [Point] {
        [
            Point(icon: .ab, title: "Blue vowels, red consonants", detail: "The same colors as the classroom box."),
            Point(icon: .tile, title: "Big, clear tiles", detail: "Lowercase print, like the moveable alphabet."),
            Point(
                icon: .symbol("lock"), title: "Nothing collected",
                detail: "No ads, no accounts. Nothing leaves this \(Device.name)."),
            Point(icon: .symbol("heart"), title: "Open source", detail: "Made by Renaissance. The code is public."),
        ]
    }

    @ViewBuilder private func icon(_ icon: Icon, large: Bool) -> some View {
        switch icon {
        case .ab: abIcon(size: large ? 22 : 17)
        case .tile: DecorTile(letter: "m", size: large ? 24 : 18)
        case .symbol(let name): Image(systemName: name)
        }
    }

    private func abIcon(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("a").foregroundStyle(palette.vowel)
            Text("b").foregroundStyle(palette.consonant)
        }
        .font(TileFont.tile(size: size, cursive: false))
    }

    private func point(_ point: Point, large: Bool) -> some View {
        HStack(alignment: .top, spacing: large ? 18 : 14) {
            icon(point.icon, large: large)
                .font(TileFont.text(large ? 21 : 16, weight: .semibold))
                .foregroundStyle(palette.icon)
                // Decoration in a fixed square, so it stops growing where it would spill out.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: large ? 44 : 32, height: large ? 44 : 32)
                .background(
                    palette.iconBackground, in: RoundedRectangle(cornerRadius: large ? 11 : 8, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: large ? 4 : 2) {
                Text(point.title).font(TileFont.text(large ? 19 : 15, weight: .semibold)).foregroundStyle(palette.ink)
                Text(point.detail).font(TileFont.text(large ? 17 : 14)).foregroundStyle(palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(large ? 20 : 0)
        .frame(maxHeight: large ? .infinity : nil, alignment: .top)
        .background {
            if large { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.card) }
        }
        .accessibilityElement(children: .combine)
    }
}

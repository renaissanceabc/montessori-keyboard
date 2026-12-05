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

    var body: some View {
        VStack(spacing: 30) {
            TileTrio().padding(.top, 40)
            ScreenHeading(
                title: "A keyboard for\nyoung learners", subtitle: "The moveable alphabet, as a keyboard for every app",
                centered: true)
            VStack(alignment: .leading, spacing: 18) {
                point(
                    icon: AnyView(abIcon), title: "Blue vowels, red consonants",
                    detail: "The same colors as the classroom box.")
                point(
                    icon: AnyView(DecorTile(letter: "m", size: 18)), title: "Big, clear tiles",
                    detail: "Lowercase print, like the moveable alphabet.")
                point(
                    icon: AnyView(Image(systemName: "lock")), title: "Nothing collected",
                    detail: "No ads, no accounts. Nothing leaves this \(Device.name).")
                point(
                    icon: AnyView(Image(systemName: "heart")), title: "Open source",
                    detail: "Made by Renaissance. The code is public.")
            }
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Text("Takes about a minute").font(TileFont.text(13.5)).foregroundStyle(palette.muted)
                PrimaryButton("Set up keyboard", action: next)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .readableWidth()
        .pageBackground(palette.paper)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var abIcon: some View {
        HStack(spacing: 0) {
            Text("a").foregroundStyle(palette.vowel)
            Text("b").foregroundStyle(palette.consonant)
        }
        .font(TileFont.tile(size: 17, cursive: false))
    }

    private func point(icon: AnyView, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            icon
                .font(TileFont.text(16, weight: .semibold))
                .foregroundStyle(palette.icon)
                .frame(width: 32, height: 32)
                .background(palette.iconBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(TileFont.text(15, weight: .semibold)).foregroundStyle(palette.ink)
                Text(detail).font(TileFont.text(14)).foregroundStyle(palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

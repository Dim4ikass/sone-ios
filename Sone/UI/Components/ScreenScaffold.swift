import SwiftUI

/// Common frame of all screens: wallpaper, scrolling content and the floating player.
struct ScreenScaffold<Content: View>: View {
    let title: String
    let showsMiniPlayer: Bool
    let content: Content

    init(title: String, showsMiniPlayer: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.showsMiniPlayer = showsMiniPlayer
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, Metrics.gap)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsMiniPlayer { MiniPlayer() }
        }
        .background { WallpaperView() }
        .navigationTitle(title)
    }
}

/// Headline with content below it.
struct SectionView<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Explains an empty list and offers the next step.
struct EmptyStateView: View {
    let symbolName: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbolName)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, Metrics.margin)
    }
}

/// Filled button in the accent color.
struct AccentButton: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let symbolName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.onAccent(for: colorScheme))
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .background(theme.accent(for: colorScheme), in: Capsule())
        }
        .buttonStyle(.pressable)
    }
}

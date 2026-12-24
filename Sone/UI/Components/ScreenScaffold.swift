import SwiftUI

/// Common frame of all screens that open on top of a tab: background, title and scrolling content.
struct ScreenScaffold<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            ScreenStack { content }
        }
        .scrollDismissesKeyboard(.interactively)
        .clearsBars()
        .tabEntrance()
        .background { AppBackground() }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// First screen of a tab: a large title with its buttons, always at hand while the content scrolls below.
struct TabScaffold<Actions: View, Content: View>: View {
    let title: String
    let actions: Actions
    let content: Content

    @State private var isScrolled = false

    init(title: String, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        self.title = title
        self.actions = actions()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            ScreenStack { content }
        }
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 4
        } action: { _, newValue in
            isScrolled = newValue
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .clearsBars()
        .tabEntrance()
        .background { AppBackground() }
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .background {
            // One blur for the whole screen. It fades out below, so that no edge cuts through the content.
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask {
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: .black, location: 0),
                            Gradient.Stop(color: .black, location: 0.8),
                            Gradient.Stop(color: .clear, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .padding(.bottom, -14)
                .ignoresSafeArea(edges: .top)
                .opacity(isScrolled ? 1 : 0)
                .animation(Motion.reveal, value: isScrolled)
                .allowsHitTesting(false)
        }
    }
}

private struct ScreenStack<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.margin)
        .padding(.top, Metrics.gap)
        .padding(.bottom, Metrics.sectionSpacing)
    }
}

/// Headline with content below it and, on request, a button beside it.
struct SectionView<Accessory: View, Content: View>: View {
    let title: String
    let accessory: Accessory
    let content: Content

    init(_ title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.gap) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                // A long title breaks into two lines, the button stays as it is.
                accessory.fixedSize()
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SectionView where Accessory == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(title, accessory: { EmptyView() }, content: content)
    }
}

/// Small text button at the end of a headline.
struct SectionLink: View {
    let title: String
    let route: AppRoute

    var body: some View {
        NavigationLink(value: route) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

/// Arrow that turns while something is being refreshed.
struct RefreshButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isRunning: Bool
    let action: () -> Void

    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            HStack(spacing: 6) {
                TimelineView(.animation(paused: !isRunning || reduceMotion)) { context in
                    let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(isRunning && !reduceMotion ? turn * 360 : 0))
                }
                Text(localization[isRunning ? .loading : .refresh])
                    .contentTransition(.opacity)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
            .animation(Motion.snappy, value: isRunning)
        }
        .buttonStyle(.pressable)
        .disabled(isRunning)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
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
        .buttonStyle(.pressable(haptic: true))
    }
}

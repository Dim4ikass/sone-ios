import SwiftUI

/// Common frame of all screens that open on top of a tab: background, title and scrolling content.
struct ScreenScaffold<Content: View>: View {
    let title: String
    let content: Content
    let artworkInset: CGFloat?

    init(title: String, artworkInset: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.artworkInset = artworkInset
        self.title = title
        self.content = content()
    }

    var body: some View {
        scroll
            .navigationTopEdge(title: title)
            .safeAreaPadding(.top, artworkInset ?? 0)
            .ignoresSafeArea(edges: artworkInset == nil ? [] : .top)
            .clearsBars()
            .tabEntrance()
            .background { AppBackground() }
    }

    private var scroll: some View {
        ScrollView {
            ScreenStack { content }.background { FeedMomentum() }
        }
        .dismissesKeyboard()
    }
}

/// The title and profile actions scroll with their tab.
struct TabScaffold<Actions: View, Content: View>: View {
    let tab: AppTab
    let homeRefresh: Binding<Int>?
    let title: String
    let actions: Actions
    let content: Content

    init(_ tab: AppTab, title: String, homeRefresh: Binding<Int>? = nil, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        self.tab = tab
        self.homeRefresh = homeRefresh
        self.title = title
        self.actions = actions()
        self.content = content()
    }

    private var tabScroll: some View {
        ScrollView {
            VStack(spacing: 0) {
                header.frame(minHeight: 52)
                ScreenStack { content }
            }
            .background { FeedMomentum() }
        }
        .sheetScrollEdges()
        .dismissesKeyboard()
    }

    var body: some View {
        Group {
            if let homeRefresh {
                tabScroll.modifier(HomeRefresh(refreshCount: homeRefresh))
            } else {
                tabScroll
            }
        }
        .clearsBars()
        .tabEntrance()
        .background {
            AppBackground(allowsVideo: true)
                .modifier(StillBackground(tab: tab))
        }
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }

    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design

    private func greeting(at date: Date) -> L10nKey {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return .blockMorning
        case 12..<18: return .blockDay
        case 18..<23: return .blockEvening
        default: return .blockNight
        }
    }

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            if tab == .home {
                TimelineView(.animation(minimumInterval: 60, paused: !isActiveTab)) { context in
                    headline(localization[greeting(at: context.date)])
                }
            } else {
                headline(title)
            }
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, -6)
        .padding(.bottom, 12)
        .frame(minHeight: 50)
    }

    @Environment(\.isActiveTab) private var isActiveTab

    @ViewBuilder
    private func headline(_ text: String) -> some View {
        if design == .blockworld {
            BlockTitle(text: text, size: tab == .home ? 19 : 21).accessibilityAddTraits(.isHeader)
        } else {
            Text(text)
                .font((tab == .home ? Font.title : .largeTitle).weight(ActiveDesign.tokens.titleWeight))
                .tracking(ActiveDesign.tokens.titleTracking)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// The column of sections in a scrolling screen.
struct ScreenStack<Content: View>: View {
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
            if ActiveDesign.tokens.hasRules { Rectangle().fill(Color.primary.opacity(0.5)).frame(height: 1) }
            HStack(spacing: Metrics.gap) {
                if ActiveDesign.shared.style == .blockworld {
                    BlockTitle(text: title, size: 15).accessibilityAddTraits(.isHeader)
                } else {
                    Text(title)
                    .tracking(ActiveDesign.tokens.titleTracking / 2)
                    .sectionLabel()
                    .accessibilityAddTraits(.isHeader)
                }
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
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

/// Arrow that turns while something is being refreshed.
struct RefreshButton: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.visualsPaused) private var covered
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
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isRunning || reduceMotion || covered || phase != .active)) { context in
                    let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(isRunning && !reduceMotion ? turn * 360 : 0))
                }
                Text(localization[isRunning ? .loading : .refresh])
                    .contentTransition(.opacity)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : Motion.snappy, value: isRunning)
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
                .background(theme.accent(for: colorScheme), in: ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
    }
}

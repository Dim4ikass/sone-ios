import SwiftUI

extension AppTab {
    var titleKey: L10nKey {
        switch self {
        case .home: return .home
        case .search: return .search
        case .library: return .library
        }
    }

    var symbolName: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .library: return "square.stack.fill"
        }
    }
}

/// [Home | Search | Library | +] in one capsule, in this order on every screen. The lens lies over the current tab,
/// goes along with a swipe between the pages and follows a finger that moves over the bar.
struct TabBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var pager: TabPager

    private enum Item: Hashable {
        case tab(AppTab)
        case add
    }

    /// Width of the bars with their margin at both sides, for iPads.
    static let maxWidth: CGFloat = 560
    static let margin: CGFloat = Metrics.gap
    static let height: CGFloat = 60
    static let studioHeight: CGFloat = 54
    static let spacing: CGFloat = 8

    // Leave room for the home indicator and keep the original position on flat screens.
    nonisolated static func drop(for bottomInset: CGFloat, studio: Bool = false) -> CGFloat {
        min(studio ? 16 : 15, max(0, bottomInset - (studio ? 18 : 19)))
    }

    /// Keep a full-size cover, the gap and at least 64 points of text alongside the controls.
    nonisolated static func fitsMiniActions(width: CGFloat, studio: Bool) -> Bool {
        let controls = Metrics.touchTarget * (studio ? 4 : 5)
        let insets: CGFloat = studio ? 16 : 24
        return width >= insets + 44 + 8 + 64 + controls
    }

    private static let items = AppTab.allCases.map { Item.tab($0) } + [.add]

    init(pager: TabPager) {
        self.pager = pager
    }

    var body: some View {
        let bar = LensBar(
            items: Self.items,
            selection: .tab(router.tab),
            height: Self.height,
            lean: -pager.shift / pager.width,
            isNavigation: true,
            onSelect: select,
            cell: cell
        )
        Group {
            if design == .aero {
                bar.background { AeroChrome(shape: Capsule()) }
            } else {
                bar.bottomBarSurface(in: ControlShape())
            }
        }
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityAddTraits(.isTabBar)
    }

    private func select(_ item: Item) {
        pager.cancelSwipe()
        switch item {
        case .tab(let tab): router.select(tab)
        case .add: router.quickAdd = .menu
        }
    }

    @ViewBuilder
    private func cell(_ item: Item, isMarked: Bool) -> some View {
        if design == .blockworld {
            contents(item, isMarked: isMarked)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if !isMarked { Color.white.opacity(0.24) }
                }
                .overlay(alignment: .top) { Color.white.opacity(0.3).frame(height: 2) }
                .overlay(alignment: .bottom) { Color.black.opacity(0.4).frame(height: 3) }
                .padding(1)
        } else {
            contents(item, isMarked: isMarked)
        }
    }

    private func ink(_ isMarked: Bool) -> AnyShapeStyle {
        if design == .aero { return AnyShapeStyle(isMarked ? Color.white : RGB(0x143464).color) }
        if design == .blockworld { return AnyShapeStyle(Color.white) }
        return isMarked ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.74))
    }

    @ViewBuilder
    private func contents(_ item: Item, isMarked: Bool) -> some View {
        switch item {
        case .tab(let tab):
            VStack(spacing: 3) {
                Image(systemName: design == .aero ? tab.symbolName.replacingOccurrences(of: ".fill", with: "") : tab.symbolName)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(height: 22)
                Text(localization[tab.titleKey])
                    .font(.system(size: 10.5, weight: isMarked ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ink(isMarked))
        case .add:
            VStack(spacing: 3) {
                Image(systemName: design == .aero ? "plus.square" : "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(height: 22)
                Text(localization[.create])
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(ink(isMarked))
            .accessibilityLabel(localization[.quickAdd])
        }
    }
}

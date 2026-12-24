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
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var pager: TabPager

    private enum Item: Hashable {
        case tab(AppTab)
        case add
    }

    /// Width of the bars with their margin at both sides, for iPads.
    static let maxWidth: CGFloat = 560
    static let margin: CGFloat = Metrics.gap
    private static let height: CGFloat = 60
    private static let items = AppTab.allCases.map { Item.tab($0) } + [.add]

    init(pager: TabPager) {
        self.pager = pager
    }

    var body: some View {
        LensBar(
            items: Self.items,
            selection: .tab(router.tab),
            height: Self.height,
            lean: -pager.shift / pager.width,
            onSelect: select,
            cell: cell
        )
        .glassSurface(in: ControlShape(), interactive: true, isDense: true)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityAddTraits(.isTabBar)
    }

    private func select(_ item: Item) {
        switch item {
        case .tab(let tab): router.select(tab)
        case .add: router.quickAdd = .menu
        }
    }

    @ViewBuilder
    private func cell(_ item: Item, isMarked: Bool) -> some View {
        switch item {
        case .tab(let tab):
            VStack(spacing: 3) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(height: 22)
                Text(localization[tab.titleKey])
                    .font(.system(size: 10.5, weight: isMarked ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isMarked ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.74)))
        case .add:
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isMarked ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.74)))
                .accessibilityLabel(localization[.quickAdd])
        }
    }
}

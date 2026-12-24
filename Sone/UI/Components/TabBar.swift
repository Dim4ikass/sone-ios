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

/// [Home | Search] [Library] [+], in this order on every screen.
struct TabBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Namespace private var namespace

    /// Width of the bars with their margin at both sides, for iPads.
    static let maxWidth: CGFloat = 560
    static let margin: CGFloat = Metrics.gap
    private static let height: CGFloat = 58
    private static let spacing: CGFloat = 8

    var body: some View {
        GlassGroup(spacing: Self.spacing) {
            HStack(spacing: Self.spacing) {
                HStack(spacing: 0) {
                    item(.home)
                    item(.search)
                }
                .padding(4)
                .glassSurface(in: Capsule(), interactive: true)

                item(.library)
                    .padding(4)
                    .glassSurface(in: Capsule(), interactive: true)
                    // A third of what the round button leaves. The first capsule takes the other two.
                    .containerRelativeFrame(.horizontal) { width, _ in
                        (min(width, Self.maxWidth) - 2 * Self.margin - Self.height - 2 * Self.spacing) / 3
                    }

                addButton
            }
        }
        .frame(height: Self.height)
        .animation(Motion.snappy, value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func item(_ tab: AppTab) -> some View {
        let isSelected = router.tab == tab
        return Button {
            router.select(tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(height: 22)
                Text(localization[tab.titleKey])
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                // One and the same shape for all tabs, so it flows from one to the other.
                if isSelected {
                    Capsule()
                        .fill(Color.primary.opacity(0.13))
                        .matchedGeometryEffect(id: "selection", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var addButton: some View {
        Button {
            router.quickAdd = .menu
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 21, weight: .semibold))
                .frame(width: Self.height, height: Self.height)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable(haptic: true))
        .glassSurface(in: Circle(), interactive: true)
        .accessibilityLabel(localization[.quickAdd])
    }
}

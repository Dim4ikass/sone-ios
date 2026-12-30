import SwiftUI

extension StudioHome.Section {
    var title: L10nKey {
        switch self {
        case .all: return .filterAll
        case .music: return .studioMusic
        case .following: return .following
        case .playlists: return .playlists
        }
    }
}

/// One moving mask reveals green and its black ink together, even across intervening labels.
struct StudioHomeFilters: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 30
    @State private var frames: [StudioHome.Section: CGRect] = [:]
    @Binding var section: StudioHome.Section

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(StudioHome.Section.allCases, id: \.self) { item in
                        Button { section = item } label: { label(item).foregroundStyle(Color.white) }
                            .buttonStyle(.pressable)
                            .accessibilityAddTraits(section == item ? .isSelected : [])
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("studio.filters")) } action: {
                                frames[item] = $0
                            }
                            .id(item)
                    }
                }
                .coordinateSpace(.named("studio.filters"))
                .overlay { selection }
                .padding(.horizontal, 3)
                .background { Capsule().fill(Studio.badge).frame(height: height + 6) }
                .padding(.trailing, Studio.margin)
            }
            .onChange(of: section) { _, selected in
                withAnimation(reduced ? nil : Motion.tab) {
                    reader.scrollTo(selected, anchor: .center)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: section)
    }

    @ViewBuilder private var selection: some View {
        if let frame = frames[section] {
            HStack(spacing: 0) {
                ForEach(StudioHome.Section.allCases, id: \.self) { label($0) }
            }
            .foregroundStyle(Color.black)
            .background { Studio.green }
            .mask(alignment: .leading) {
                Capsule()
                    .frame(width: frame.width, height: height)
                    .offset(x: frame.minX)
                    .animation(reduced ? nil : Motion.tab, value: section)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func label(_ item: StudioHome.Section) -> some View {
        Text(localization[item.title])
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .frame(minWidth: Metrics.touchTarget, minHeight: max(Metrics.touchTarget, height + 6))
            .contentShape(Rectangle())
    }
}

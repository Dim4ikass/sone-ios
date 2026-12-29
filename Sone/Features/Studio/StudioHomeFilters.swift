import SwiftUI

/// The active shape moves, while the labels and their tap targets retain their width.
struct StudioHomeFilters: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var slider
    @Binding var section: StudioHome.Section

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    segment(.all, .filterAll)
                    segment(.music, .studioMusic)
                    segment(.following, .following)
                    segment(.playlists, .playlists)
                }
                .padding(.horizontal, 3)
                .background { Capsule().fill(Studio.badge).frame(height: 36) }
                .animation(reduced ? nil : Motion.snappy, value: section)
                .padding(.trailing, Studio.margin)
            }
            .onChange(of: section) { _, selected in
                withAnimation(reduced ? nil : Motion.snappy) {
                    reader.scrollTo(selected, anchor: .center)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: section)
    }

    private func segment(_ item: StudioHome.Section, _ title: L10nKey) -> some View {
        let active = section == item
        return Button {
            if section != item { section = item }
        } label: {
            Text(localization[title])
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? Color.black : Color.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .background {
                    if active {
                        Capsule().fill(Studio.green)
                            .frame(height: 30)
                            .matchedGeometryEffect(id: "selection", in: slider)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(active ? .isSelected : [])
        .id(item)
    }
}

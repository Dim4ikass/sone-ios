import SwiftUI

/// The four designs as small screens. A tap changes the whole app at once.
struct DesignPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(localization[.design]).font(.subheadline.weight(.semibold))
            LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
                ForEach(AppDesignStyle.allCases) { design in tile(for: design) }
            }
            Text(localization[.designHint])
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .sensoryFeedback(.selection, trigger: appearance.design)
    }

    private func tile(for design: AppDesignStyle) -> some View {
        let isSelected = appearance.design == design
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)

        return Button {
            withAnimation(Motion.smooth) { appearance.design = design }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                DesignPreview(design: design)
                    .frame(height: 124)
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.15)),
                            lineWidth: isSelected ? 3 : 1
                        )
                    }
                    .padding(.bottom, 4)
                Text(localization[design.titleKey])
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Text(localization[design.hintKey])
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

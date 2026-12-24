import SwiftUI

/// A large button of the "+" menu: symbol, title and a line that explains it.
struct QuickAddOption: View {
    static var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous) }

    let title: String
    let hint: String
    let symbolName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metrics.margin) {
                Image(systemName: symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(Metrics.margin)
            .insetSurface(in: Self.cardShape)
            .contentShape(Self.cardShape)
        }
        .buttonStyle(.pressable(haptic: true))
    }
}

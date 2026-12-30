import SwiftUI

/// A large button of the "+" menu: symbol, title and a line that explains it.
struct QuickAddOption: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore

    static var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous) }

    private let title: L10nKey
    private let hint: L10nKey
    private let symbolName: String
    private let action: () -> Void

    init(_ title: L10nKey, hint: L10nKey, symbolName: String, action: @escaping () -> Void) {
        self.title = title
        self.hint = hint
        self.symbolName = symbolName
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metrics.margin) {
                Image(systemName: symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[title]).font(.headline)
                    Group {
                        if title == .importMusic && library.isImporting {
                            ImportText(meter: library.meter, placeholder: localization[.importPreparing])
                        } else { Text(localization[hint]) }
                    }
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

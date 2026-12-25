import SwiftUI

/// Hands the diagnostic log out: into the clipboard or as a text file.
struct DiagnosticsSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var toasts: ToastCenter

    @State private var count = 0
    /// Nil while there is nothing to share.
    @State private var file: URL?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(alignment: .firstTextBaseline) {
                Label(localization[.diagnostics], systemImage: "stethoscope").font(.headline)
                Spacer(minLength: Metrics.gap)
                Text(String(format: localization[.diagnosticsCount], count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            VStack(spacing: 0) {
                Button(action: copy) { row(.diagnosticsCopy, symbolName: "doc.on.doc") }
                Divider()
                if let file {
                    ShareLink(item: file) { row(.diagnosticsExport, symbolName: "square.and.arrow.up") }
                } else {
                    row(.diagnosticsExport, symbolName: "square.and.arrow.up").opacity(0.4)
                }
                Divider()
                Button(action: clear) { row(.diagnosticsClear, symbolName: "trash") }
            }
            .buttonStyle(.pressable(haptic: true))
            .disabled(count == 0)
            .padding(.horizontal, Metrics.margin)
            .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            Text(localization[.diagnosticsHint]).font(.footnote).foregroundStyle(.secondary)
        }
        .animation(Motion.smooth, value: count)
        .task { await refresh() }
    }

    private func row(_ title: L10nKey, symbolName: String) -> some View {
        HStack(spacing: Metrics.gap) {
            Image(systemName: symbolName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(localization[title]).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }

    /// The share sheet wants a finished file, so it is written before anybody asks for it.
    private func refresh() async {
        let log = DiagnosticLog.shared
        count = log.count
        file = await Task.detached(priority: .userInitiated) { log.export() }.value
    }

    private func copy() {
        UIPasteboard.general.string = DiagnosticLog.shared.report()
        toasts.show(localization[.diagnosticsCopied], symbolName: "doc.on.doc.fill")
        Task { await refresh() }
    }

    private func clear() {
        DiagnosticLog.shared.clear()
        Task { await refresh() }
    }
}

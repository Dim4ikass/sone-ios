import SwiftUI

/// What the music from the internet takes on the device, the buttons that empty the caches, and the cache for Wi-Fi.
struct StorageSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var toasts: ToastCenter

    /// Nil until it was measured for the first time.
    @State private var usage: StorageUsage?
    @State private var clearing: StorageUsage.Kind?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(alignment: .firstTextBaseline) {
                Label(localization[.storage], systemImage: "internaldrive").font(.headline)
                Spacer(minLength: Metrics.gap)
                size(usage?.total).font(.headline)
            }
            VStack(spacing: 0) {
                row(.downloads, title: .storageDownloads, symbolName: "arrow.down.circle")
                OfflineQuotaRow(used: usage?[.downloads])
                Divider()
                row(.audio, title: .storageAudio, symbolName: "waveform")
                Divider()
                row(.covers, title: .storageCovers, symbolName: "photo.on.rectangle")
            }
            .padding(.horizontal, Metrics.margin)
            .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            Text(localization[.storageHint]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
            AutoCacheSettings()
        }
        .animation(Motion.smooth, value: usage)
        // Again after every download and every reset.
        .task(id: library.data.downloads) { await measure() }
    }

    private func row(_ kind: StorageUsage.Kind, title: L10nKey, symbolName: String) -> some View {
        HStack(spacing: Metrics.gap) {
            Image(systemName: symbolName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(localization[title]).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                size(usage?[kind]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
            }
            Spacer(minLength: 0)
            if kind != .downloads { clearButton(kind, title: title) }
        }
        .frame(minHeight: 60)
    }

    private func size(_ bytes: Int64?) -> some View {
        Text(bytes.map(Self.text) ?? "–")
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private func clearButton(_ kind: StorageUsage.Kind, title: L10nKey) -> some View {
        Button { Task { await clear(kind) } } label: {
            ZStack {
                Text(localization[.clear]).opacity(clearing == kind ? 0 : 1)
                if clearing == kind { ProgressView() }
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .insetSurface(in: ControlShape())
            // The finger gets more room than the eye sees.
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(clearing != nil || (usage?[kind] ?? 0) == 0)
        .accessibilityLabel("\(localization[.clear]): \(localization[title])")
    }

    private static let formatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useMB, .useGB]
        // "0 MB" instead of "Zero KB".
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    /// Decimal units, the same that the limit of the downloads counts in.
    static func text(_ bytes: Int64) -> String { formatter.string(fromByteCount: bytes) }

    private func measure() async {
        let measured = await StorageUsage.measure()
        if !Task.isCancelled { usage = measured }
    }

    private func clear(_ kind: StorageUsage.Kind) async {
        guard clearing == nil else { return }
        clearing = kind
        let before = usage?[kind] ?? 0
        await StorageUsage.clear(kind)
        let after = await StorageUsage.measure()
        usage = after
        clearing = nil
        let freed = Self.text(max(0, before - after[kind]))
        toasts.show(String(format: localization[.storageCleared], freed), symbolName: "trash.fill")
    }
}

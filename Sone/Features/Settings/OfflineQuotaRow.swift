import SwiftUI

/// The limit of the downloads under their size: a menu with the choices, the share that is taken, and the songs that
/// did not fit.
struct OfflineQuotaRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var downloads: OfflineDownloadManager

    /// Size of the downloads, nil until it was measured.
    private let used: Int64?

    init(used: Int64?) {
        self.used = used
    }

    var body: some View {
        let refused = downloads.failed.values.filter { downloads.overLimit.contains($0.id) }
        VStack(alignment: .leading, spacing: 6) {
            menu
            if let limit = downloads.quota.byteLimit, let used {
                meter(used: used, limit: limit)
            }
            if !refused.isEmpty {
                HStack(spacing: Metrics.gap) {
                    Text(String(format: localization[.quotaRefused], refused.count))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button(localization[.tryAgain]) { downloads.download(refused) }
                        .fontWeight(.semibold)
                        .frame(minHeight: Metrics.touchTarget)
                }
                .font(.footnote)
            }
        }
        // In one line with the texts of the rows, behind their symbols.
        .padding(.leading, 26 + Metrics.gap)
        .padding(.bottom, 10)
        .animation(Motion.smooth, value: downloads.quota)
        .animation(Motion.smooth, value: refused.count)
    }

    private var menu: some View {
        Menu {
            Picker(localization[.quotaLimit], selection: $downloads.quota) {
                ForEach(OfflineQuota.allCases) { quota in
                    Text(title(of: quota)).tag(quota)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(localization[.quotaLimit]).foregroundStyle(.secondary)
                Spacer(minLength: Metrics.gap)
                Text(title(of: downloads.quota)).fontWeight(.semibold).monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(localization[.quotaLimit])
        .accessibilityValue(title(of: downloads.quota))
    }

    private func meter(used: Int64, limit: Int64) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(.tint)
                        .scaleEffect(x: min(1, CGFloat(used) / CGFloat(limit)), anchor: .leading)
                }
                // The text below says the same.
                .accessibilityHidden(true)
            Text(String(format: localization[.quotaUsed], StorageSection.text(used), StorageSection.text(limit)))
                .monospacedDigit()
            if used >= limit { Text(localization[.quotaFull]) }
        }
        .font(.footnote)
        .foregroundStyle(Color.primary.opacity(0.82))
    }

    private func title(of quota: OfflineQuota) -> String {
        quota.byteLimit.map(StorageSection.text) ?? localization[.quotaUnlimited]
    }
}

import SwiftUI

/// Takes the place of the results when a link to a playlist was pasted into the search field: one tap brings it into
/// the library.
struct LinkImportCard: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    let link: String

    @State private var isRunning = false
    @State private var result: PlaylistImportResult?
    @State private var problem: L10nKey?

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Button(action: tap) {
                HStack(spacing: Metrics.margin) {
                    Image(systemName: result == nil ? "square.and.arrow.down" : "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.tint)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(localization[result == nil ? .linkImport : .openPlaylist]).font(.headline)
                        Group {
                            if isRunning {
                                ImportText(meter: library.meter, placeholder: subtitle)
                            } else {
                                Text(subtitle)
                            }
                        }
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if isRunning {
                        ProgressView()
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(Metrics.margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .disabled(isRunning)
            .glassSurface(in: RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous), interactive: true)

            if isRunning, isLong {
                CancelImportButton()
                    .padding(.horizontal, Metrics.margin)
                    .transition(.opacity)
            }
            if let problem {
                Text(localization[problem])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Metrics.margin)
                    .transition(.opacity)
                if problem == .playlistBlocked {
                    AccentButton(title: localization[.songList], symbolName: "text.badge.plus") { router.quickAdd = .names }
                        .padding(.horizontal, Metrics.margin)
                        .transition(.opacity)
                }
            }
        }
        .animation(Motion.smooth, value: isRunning)
        .animation(Motion.smooth, value: problem)
        .animation(Motion.smooth, value: result)
        .onChange(of: link) { _, _ in
            result = nil
            problem = nil
        }
    }

    /// The songs of VK are looked for one by one. Everything else is there before anybody could cancel it.
    private var isLong: Bool {
        if case .vk = PlaylistLink(link) { return true }
        return false
    }

    private var subtitle: String {
        if let result { return localization.summary(of: result) }
        guard let link = PlaylistLink(link) else { return self.link.trimmingCharacters(in: .whitespacesAndNewlines) }
        return "\(link.site?.title ?? "VK") · \(link.canonical.replacingOccurrences(of: "https://", with: ""))"
    }

    private func tap() {
        if let result {
            router.openPlaylist(result.playlistID)
            return
        }
        guard !isRunning else { return }
        let address = link
        isRunning = true
        problem = nil
        Task {
            let imported = await library.importPlaylist(link: address)
            isRunning = false
            // Another link may be in the field by now.
            guard address == link else { return }
            result = imported
            if imported == nil { problem = library.playlistError ?? .playlistImportFailed }
        }
    }
}

import SwiftUI

/// What came out of an import.
struct ImportOutcome: Equatable {
    let text: String
    var playlistID: String? = nil
    /// VK keeps the list to itself, but the user can bring it as a text.
    var needsNames = false
}

extension LibraryStore {
    /// The answer to an import that has just ended.
    func outcome(of report: ImportReport?, _ localization: LocalizationManager) -> ImportOutcome? {
        if let report { return ImportOutcome(text: localization.summary(of: report), playlistID: report.playlistID) }
        return playlistError.map { ImportOutcome(text: localization[$0], needsNames: $0 == .playlistBlocked) }
    }
}

/// Ends the running import. Songs that it has saved stay in the library.
struct CancelImportButton: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        Button { library.cancelImport() } label: {
            Text(localization[.cancel])
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: Metrics.touchTarget)
                .insetSurface(in: ControlShape())
                .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
    }
}

/// The running import, or what it has brought.
struct ImportStatus: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    let outcome: ImportOutcome?
    var onNames: (() -> Void)? = nil

    var body: some View {
        if library.isImporting {
            ImportBar(meter: library.meter).transition(.opacity)
        } else if library.isBusy {
            HStack(spacing: Metrics.gap) {
                ProgressView()
                Text(localization[.importing]).font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .transition(.opacity)
        } else if let outcome {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                Text(outcome.text)
                    .font(.footnote)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                if let id = outcome.playlistID {
                    AccentButton(title: localization[.openPlaylist], symbolName: "music.note.list") { router.openPlaylist(id) }
                } else if outcome.needsNames, let onNames {
                    AccentButton(title: localization[.songList], symbolName: "text.badge.plus", action: onNames)
                }
            }
            .transition(.opacity)
        }
    }
}

/// How far the running import is. Changes with every song, so nothing else is in it.
private struct ImportBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @ObservedObject private var meter: ImportMeter

    init(meter: ImportMeter) {
        self.meter = meter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = meter.progress { ProgressView(value: progress.share) }
            HStack(spacing: Metrics.gap) {
                if let progress = meter.progress {
                    text(localization.text(of: progress))
                } else {
                    ProgressView()
                    text(localization[.loading])
                }
                Spacer(minLength: 0)
                CancelImportButton()
            }
        }
        .animation(Motion.smooth, value: meter.progress)
    }

    private func text(_ text: String) -> some View {
        Text(text).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
    }
}

/// The same as one line of text, for `LinkImportCard`.
struct ImportText: View {
    @EnvironmentObject private var localization: LocalizationManager
    @ObservedObject private var meter: ImportMeter
    private let placeholder: String

    /// - Parameter placeholder: Stands there until the first song.
    init(meter: ImportMeter, placeholder: String) {
        self.meter = meter
        self.placeholder = placeholder
    }

    var body: some View {
        Text(meter.progress.map { localization.text(of: $0) } ?? placeholder)
    }
}

import SwiftUI
#if canImport(UserNotifications)
import UserNotifications
#endif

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
    @State private var confirming = false

    var body: some View {
        Button { confirming = true } label: {
            Text(localization[.cancel])
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: Metrics.touchTarget)
                .insetSurface(in: ControlShape())
                .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[.importCancelAction])
        .alert(localization[.importConfirm], isPresented: $confirming) {
            Button(localization[.importCancelAction], role: .destructive) { library.cancelImport() }
            Button(localization[.importContinue], role: .cancel) {}
        } message: { Text(localization[.importKeep]) }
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
        ImportBar(meter: library.meter).transition(.opacity)
        if !library.isImporting && library.isBusy {
            HStack(spacing: Metrics.gap) {
                ProgressView()
                Text(localization[.importing]).font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .transition(.opacity)
        } else if !library.isImporting, let outcome {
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

/// Only this panel observes checkpoint counts. The library, player and navigation stay idle.
private struct ImportBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @ObservedObject private var meter: ImportMeter
    @State private var report = false
    @State private var snapshot: ImportJob?
    @State private var ask = false

    init(meter: ImportMeter) {
        self.meter = meter
    }

    var body: some View {
        if let value = meter.progress {
            VStack(alignment: .leading, spacing: 8) {
                if library.isImporting || value.canResume {
                    ImportFigures(value: value)
                    actions(value)
                }
                Button { snapshot = nil; report = true } label: {
                    Label(localization[.importReport], systemImage: "doc.text")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                if value.canRetry && !library.isImporting {
                    let incomplete = value.incompleteRetryCount ?? value.incomplete
                    if incomplete > 0 {
                        AccentButton(title: localization[.importRetryIncomplete], symbolName: "arrow.clockwise") {
                            Task { await library.retryUnmatched(incompleteOnly: true) }
                        }
                        .disabled(library.isBusy)
                    }
                    if value.retryCount > incomplete {
                        AccentButton(title: localization[.importRetry], symbolName: "arrow.clockwise") {
                            Task { await library.retryUnmatched() }
                        }
                        .disabled(library.isBusy)
                    }
                }
            }
            .padding(.horizontal, Metrics.cardPadding)
            .padding(.vertical, library.isImporting ? 12 : 4)
            .insetSurface(in: QuickAddOption.cardShape)
            .sheet(isPresented: $report) { summary(value) }
        } else if library.isImporting {
            HStack { ProgressView(); Text(localization[.importPreparing]); Spacer(); CancelImportButton() }
        }
    }

    @ViewBuilder private func actions(_ value: ImportProgress) -> some View {
        HStack(spacing: 8) {
            if value.canResume && value.phase != .offline && value.phase != .rateLimited {
                AccentButton(title: localization[.importResume], symbolName: "play.fill") {
                    Task { await library.resumeImport() }
                }
            } else {
                AccentButton(title: localization[.pause], symbolName: "pause.fill") { library.pauseImport() }
            }
            Spacer(minLength: 0)
            CancelImportButton()
        }
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            ask = settings.authorizationStatus == .notDetermined
        }
        if ask {
            Button {
                ask = false
                Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) }
            } label: {
                Label(localization[.importNotify], systemImage: "bell")
                    .font(.footnote.weight(.semibold)).frame(minHeight: Metrics.touchTarget)
            }
            .buttonStyle(.pressable)
        }
    }

    private func summary(_ value: ImportProgress) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                HStack {
                    Text(localization[.importReport]).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button(localization[.done]) { report = false }.frame(minHeight: Metrics.touchTarget)
                }
                ImportFigures(value: value)
                if let snapshot {
                    Divider()
                    Text(String(format: localization[.importReportDetails], snapshot.searches, snapshot.cacheHits))
                        .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .padding(20)
        }
        .sheetScrollEdges()
        .task { snapshot = try? await library.db.importJob() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }
}

private struct ImportFigures: View {
    @EnvironmentObject private var strings: LocalizationManager
    let value: ImportProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(strings[value.phase.importLabel]).font(.headline)
                Spacer(minLength: 0)
                Text(verbatim: "\(Int(value.share * 100))%").font(.title2.weight(.bold))
            }
            ProgressView(value: value.share)
            if value.listCount > 1 && value.listNumber > 0 {
                Text(String(format: strings[.importListNumber], value.listNumber, value.listCount))
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            if let playlist = value.playlist, !playlist.isEmpty {
                Text(verbatim: playlist).font(.subheadline.weight(.semibold)).lineLimit(2)
            } else if value.listNumber > 0 {
                Text(strings[.favorites]).font(.subheadline.weight(.semibold))
            }
            metric(.importProcessed, "\(value.done) / \(value.total)")
            metric(.importRemaining, String(value.remaining))
            Divider()
            metric(.importFound, String(value.found))
            metric(.importExisting, String(value.existing))
            metric(.importMissing, String(value.missing))
            if value.incomplete > 0 { metric(.importIncomplete, String(value.incomplete)) }
            if value.phase == .running || value.phase == .completed {
                Divider()
                let speed = value.songsPerSecond.formatted(.number.precision(.fractionLength(1)).locale(strings.locale))
                metric(.importSpeed, value.songsPerSecond > 0 ? String(format: strings[.importPerSecond], speed) : "—")
                if value.phase == .running { metric(.importETA, remainingTime) }
            }
        }
        .monospacedDigit()
    }

    private var remainingTime: String {
        guard let eta = value.eta, eta.isFinite, eta >= 0, eta < Double(Int.max) else { return "—" }
        let s = Int(eta.rounded(.up))
        return String(format: "%ld:%02ld:%02ld", s / 3600, s / 60 % 60, s % 60)
    }

    private func metric(_ key: L10nKey, _ number: String) -> some View {
        HStack(spacing: Metrics.gap) {
            Text(strings[key]).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(verbatim: number).fontWeight(.semibold)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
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
        Text(meter.progress.map { value in
            value.phase == .running ? localization.text(of: value) : localization[value.phase.importLabel]
        } ?? placeholder)
    }
}

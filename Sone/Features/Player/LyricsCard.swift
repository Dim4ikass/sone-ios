import SwiftUI

/// The lyrics of the current track, for the card in the player and the full screen.
@MainActor
final class LyricsModel: ObservableObject {
    struct Request: Equatable {
        let track: Track.ID?
        let attempt: Int
    }

    enum Content: Equatable {
        case loading
        case failed(isOffline: Bool)
        case lines([LyricLine])
    }

    @Published private var content = Content.loading
    private var owner: Track.ID?
    private var generation = 0
    /// Changes with every text, so that a new one never starts at the scroll position of the last.
    @Published private(set) var textID = UUID()
    /// Goes up when the user wants to try again.
    @Published private(set) var attempt = 0

    /// Hide the old text immediately, even before SwiftUI starts the next loading task.
    func content(for song: Track.ID?) -> Content {
        owner == song ? content : .loading
    }

    func retry() { attempt += 1 }

    /// The old text must not stand below a new title.
    func clear() {
        generation += 1
        owner = nil
        if content != .loading { content = .loading }
    }

    func load(for track: Track?) async {
        clear()
        let current = generation
        guard let track else {
            content = .lines([])
            return
        }
        owner = track.id
        do {
            let lines = try await LyricsLoader.lines(for: track)
            guard !Task.isCancelled, generation == current else { return }
            textID = UUID()
            content = .lines(lines)
        } catch {
            if !Task.isCancelled, generation == current { content = .failed(isOffline: error is URLError) }
        }
    }
}

extension [LyricLine] {
    /// For the clipboard and other apps.
    var joinedText: String { map(\.text).joined(separator: "\n") }
    var isSynced: Bool { first?.time != nil }
}

/// Looks for the active line several times a second. Whoever shows the lines is drawn again only when it changes.
struct LyricsClock: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var scenePhase

    let lines: [LyricLine]
    @Binding var active: LyricLine.ID?

    /// Lines light up a little early, so that they can be read in time.
    static let lead: TimeInterval = 0.2

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !lines.isSynced || !audio.isPlaying || visualsPaused || scenePhase != .active)) { _ in
            Color.clear.onChange(
                of: LyricsParser.activeLine(lines, at: audio.currentTime + Self.lead), initial: true
            ) { _, line in
                active = line
            }
        }
        .accessibilityHidden(true)
    }
}

/// The lines that are sung now. A tap opens the whole text. The card is as high while the text is on its way or missing,
/// so that nothing below it moves when the track changes.
struct LyricsCard: View {
    @EnvironmentObject private var localization: LocalizationManager

    let content: LyricsModel.Content
    let textID: UUID
    let shareTitle: String
    let onExpand: () -> Void

    fileprivate static let count = 5
    fileprivate static let spacing: CGFloat = 10

    private var lines: [LyricLine] {
        if case .lines(let lines) = content { return lines }
        return []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: 4) {
                Text(localization[.lyrics])
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                ShareLink(item: shareTitle + "\n\n" + lines.joinedText) { icon("square.and.arrow.up") }
                    .buttonStyle(.pressable(haptic: true))
                    .accessibilityLabel(localization[.share])
                    .opacity(lines.isEmpty ? 0 : 1)
                    .disabled(lines.isEmpty)
                Button(action: onExpand) { icon("arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.pressable(haptic: true))
                    .accessibilityLabel(localization[.expand])
            }

            Button(action: onExpand) {
                room
                    .overlay(alignment: .topLeading) { text }
                    .animation(content == .loading ? nil : Motion.reveal, value: content)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.expand])
        }
        .padding(Metrics.margin)
        .clipped()
        .glassPanel()
    }

    /// The height of all lines, whatever stands there and however large the user has set the text.
    private var room: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(0..<Self.count, id: \.self) { _ in Text(verbatim: " ").font(.title3.weight(.bold)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var text: some View {
        switch content {
        case .loading: note(.lyricsLoading)
        case .failed: note(.lyricsFailed)
        case .lines(let lines):
            if lines.isEmpty {
                note(.lyricsMissing)
            } else {
                LyricsPreview(lines: lines).id(textID).transition(.opacity)
            }
        }
    }

    private func note(_ key: L10nKey) -> some View {
        Text(localization[key])
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .transition(.opacity)
    }

    private func icon(_ symbolName: String) -> some View {
        Image(systemName: symbolName)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 36, height: 36)
            .insetSurface(in: ControlShape())
            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
            .contentShape(Circle())
    }
}

/// A new line does not build the card around it again.
private struct LyricsPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let lines: [LyricLine]

    @State private var active: LyricLine.ID?

    init(lines: [LyricLine]) {
        self.lines = lines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LyricsCard.spacing) {
            ForEach(preview) { line in
                Text(line.text.isEmpty ? "♪" : line.text)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .opacity(line.id == active || !lines.isSynced ? 1 : 0.45)
                    .transition(change)
            }
        }
        .animation(Motion.lyrics, value: active)
        .background { LyricsClock(lines: lines, active: $active) }
    }

    /// One line back, the rest ahead. At the end the last lines stay.
    private var preview: ArraySlice<LyricLine> {
        let index = active.flatMap { lines.indices.contains($0) ? $0 : nil } ?? 0
        let start = max(0, min(index - 1, lines.count - LyricsCard.count))
        return lines[start..<min(lines.count, start + LyricsCard.count)]
    }

    private var change: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }
}

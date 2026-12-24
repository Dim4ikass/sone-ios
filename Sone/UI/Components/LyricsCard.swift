import SwiftUI

/// The lyrics of the current track, for the card in the player and the full screen.
@MainActor
final class LyricsModel: ObservableObject {
    enum Content: Equatable {
        case loading
        case failed(isOffline: Bool)
        case lines([LyricLine])
    }

    @Published private(set) var content = Content.loading
    /// Changes with every text, so that a new one never starts at the scroll position of the last.
    @Published private(set) var textID = UUID()
    /// Goes up when the user wants to try again.
    @Published private(set) var attempt = 0

    /// Empty while there is nothing to read.
    var lines: [LyricLine] {
        if case .lines(let lines) = content { return lines }
        return []
    }

    func retry() { attempt += 1 }

    func load(for track: Track?) async {
        content = .loading
        guard let track, track != .testTone else {
            content = .lines([])
            return
        }
        do {
            let lyrics = try await LyricsLoader.lyrics(for: track)
            guard !Task.isCancelled else { return }
            textID = UUID()
            content = .lines(LyricsParser.lines(lyrics?.synced ?? lyrics?.plain ?? ""))
        } catch {
            if !Task.isCancelled { content = .failed(isOffline: error is URLError) }
        }
    }
}

extension [LyricLine] {
    /// For the clipboard and other apps.
    var joinedText: String { map(\.text).joined(separator: "\n") }
    var isSynced: Bool { contains { $0.time != nil } }
}

/// Looks for the active line several times a second. Whoever shows the lines is drawn again only when it changes.
struct LyricsClock: View {
    @EnvironmentObject private var audio: AudioEngineManager

    let lines: [LyricLine]
    @Binding var active: LyricLine.ID?

    /// Lines light up a little early, so that they can be read in time.
    static let lead: TimeInterval = 0.2

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !audio.isPlaying)) { _ in
            Color.clear.onChange(
                of: LyricsParser.activeLine(lines, at: audio.currentTime + Self.lead), initial: true
            ) { _, line in
                active = line
            }
        }
        .accessibilityHidden(true)
    }
}

/// The lines that are sung now. A tap opens the whole text.
struct LyricsCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let lines: [LyricLine]
    let shareTitle: String
    let onExpand: () -> Void

    @State private var active: LyricLine.ID?

    private static let count = 5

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
                Button(action: onExpand) { icon("arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.pressable(haptic: true))
                    .accessibilityLabel(localization[.expand])
            }

            Button(action: onExpand) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(preview) { line in
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .opacity(line.id == active || !lines.isSynced ? 1 : 0.45)
                            .transition(change)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(Motion.lyrics, value: active)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.expand])
        }
        .padding(Metrics.margin)
        .clipped()
        .glassPanel()
        .background { LyricsClock(lines: lines, active: $active) }
    }

    /// One line back, the rest ahead. At the end the last lines stay.
    private var preview: ArraySlice<LyricLine> {
        let index = active.flatMap { id in lines.firstIndex { $0.id == id } } ?? 0
        let start = max(0, min(index - 1, lines.count - Self.count))
        return lines[start..<min(lines.count, start + Self.count)]
    }

    private var change: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }

    private func icon(_ symbolName: String) -> some View {
        Image(systemName: symbolName)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 36, height: 36)
            .insetSurface(in: Circle())
            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
            .contentShape(Circle())
    }
}

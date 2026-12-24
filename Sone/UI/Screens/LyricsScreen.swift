import SwiftUI

/// Lyrics of the current track. Lines with times follow the music, a tap jumps to a line.
struct LyricsScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private enum Content: Equatable {
        case loading, failed
        case lines([LyricLine])
    }

    /// Lines light up a little early, so that they can be read in time.
    private static let lead: TimeInterval = 0.2
    /// After scrolling by hand the text stays where it is for a moment.
    private static let pause: TimeInterval = 4

    @State private var content = Content.loading
    @State private var attempt = 0
    @State private var heldUntil = Date.distantPast

    private struct Request: Equatable {
        let track: Track.ID?
        let attempt: Int
    }

    var body: some View {
        Group {
            switch content {
            case .loading:
                VStack(spacing: Metrics.gap) {
                    ProgressView()
                    Text(localization[.lyricsLoading]).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: Metrics.gap) {
                    Text(localization[.lyricsFailed]).foregroundStyle(.secondary)
                    Button(localization[.tryAgain]) { attempt += 1 }.frame(minHeight: Metrics.touchTarget)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .lines(let lines):
                if lines.isEmpty {
                    Text(localization[.lyricsMissing])
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    text(lines)
                }
            }
        }
        .background { WallpaperView() }
        .navigationTitle(audio.currentTrack.map { localization.title(of: $0) } ?? localization[.lyrics])
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(localization[.done]) { dismiss() }
            }
        }
        .task(id: Request(track: audio.currentTrack?.id, attempt: attempt)) { await load() }
    }

    private func load() async {
        content = .loading
        guard let track = audio.currentTrack, track != .testTone else {
            content = .lines([])
            return
        }
        do {
            let lyrics = try await LyricsLoader.lyrics(for: track)
            guard !Task.isCancelled else { return }
            content = .lines(LyricsParser.lines(lyrics?.synced ?? lyrics?.plain ?? ""))
        } catch {
            if !Task.isCancelled { content = .failed }
        }
    }

    private func text(_ lines: [LyricLine]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                TimelineView(.animation(minimumInterval: 0.1, paused: !audio.isPlaying)) { _ in
                    let active = LyricsParser.activeLine(lines, at: audio.currentTime + Self.lead)
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(lines) { line in row(line, isActive: line.id == active) }
                    }
                    .onChange(of: active, initial: true) { _, line in
                        guard let line, Date() >= heldUntil else { return }
                        withAnimation(reduceMotion ? nil : Motion.standard) { proxy.scrollTo(line, anchor: .center) }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { heldUntil = Date().addingTimeInterval(Self.pause) }
            }
        }
    }

    @ViewBuilder
    private func row(_ line: LyricLine, isActive: Bool) -> some View {
        let label = Text(line.text.isEmpty && line.time != nil ? "♪" : line.text)
            .font(.title3.weight(.semibold))
            .foregroundStyle(isActive || line.time == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
        if let time = line.time {
            Button {
                heldUntil = .distantPast
                audio.seek(to: time)
            } label: {
                label.contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .id(line.id)
        } else {
            label
        }
    }
}

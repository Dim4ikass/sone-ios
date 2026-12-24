import SwiftUI
import UIKit

/// Lyrics of the current track over the whole screen, with the controls below. Lines with times
/// follow the music.
struct LyricsScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    private enum Content: Equatable {
        case loading
        case failed(isOffline: Bool)
        case lines([LyricLine])
    }

    private struct Request: Equatable {
        let track: Track.ID?
        let attempt: Int
    }

    @State private var content = Content.loading
    /// Changes with every text, so that a new one never starts at the scroll position of the last.
    @State private var textID = UUID()
    @State private var attempt = 0
    @State private var copyCount = 0
    @State private var isCopied = false

    private let sideMargin: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, Metrics.gap)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(Motion.reveal, value: content)
            controls
                .padding(.horizontal, sideMargin)
                .padding(.bottom, Metrics.gap)
        }
        .background { PlayerBackdrop() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task(id: Request(track: audio.currentTrack?.id, attempt: attempt)) { await load() }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: audio.currentTrack, cornerRadius: 10)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 1) {
                Text(audio.currentTrack.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.headline)
                Text(audio.currentTrack.map { localization.artist(of: $0) } ?? " ")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if let text = copyableText { copyButton(text) }
            RoundGlassButton(symbolName: "chevron.down", title: localization[.done], shift: 1) { dismiss() }
        }
    }

    private func copyButton(_ text: String) -> some View {
        RoundGlassButton(
            symbolName: isCopied ? "checkmark" : "doc.on.doc",
            title: localization[isCopied ? .lyricsCopied : .copyLyrics]
        ) {
            UIPasteboard.general.string = text
            isCopied = true
            copyCount += 1
        }
        .sensoryFeedback(.success, trigger: copyCount)
        .task(id: copyCount) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isCopied = false }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch content {
        case .loading:
            VStack(spacing: Metrics.gap) {
                ProgressView()
                Text(localization[.lyricsLoading])
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .transition(.opacity)
        case .failed(let isOffline):
            EmptyStateView(
                symbolName: isOffline ? "wifi.slash" : "exclamationmark.triangle",
                title: localization[.lyricsFailed],
                text: isOffline ? localization[.checkConnection] : String(format: localization[.searchPartly], "LRCLIB"),
                retry: { attempt += 1 }
            )
            .transition(.opacity)
        case .lines(let lines):
            if lines.isEmpty {
                EmptyStateView(
                    symbolName: "quote.bubble",
                    title: localization[.lyricsMissing],
                    text: localization[.lyricsMissingText],
                    retry: { attempt += 1 }
                )
                .transition(.opacity)
            } else if lines.contains(where: { $0.time != nil }) {
                SyncedLyrics(lines: lines, sideMargin: sideMargin)
                    .id(textID)
                    .transition(.opacity)
            } else {
                plainText(lines)
                    .id(textID)
                    .transition(.opacity)
            }
        }
    }

    /// Text without times is there to be read, so nothing in it is dimmed.
    private func plainText(_ lines: [LyricLine]) -> some View {
        ScrollView {
            Text(Self.joined(lines))
                .font(.title3.weight(.medium))
                .lineSpacing(8)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, sideMargin)
                .padding(.vertical, 32)
        }
        .scrollIndicators(.hidden)
        .mask { LyricsFade() }
    }

    private var controls: some View {
        VStack(spacing: 4) {
            SeekBar()
            HStack(spacing: 28) {
                SkipButton(direction: .back, iconSize: 22, targetSize: 52)
                PlayPauseButton(iconSize: 28, targetSize: 60)
                SkipButton(direction: .forward, iconSize: 22, targetSize: 52)
            }
        }
        .frame(maxWidth: 480)
    }

    // MARK: - Text

    private var copyableText: String? {
        guard case .lines(let lines) = content, !lines.isEmpty else { return nil }
        return Self.joined(lines)
    }

    private static func joined(_ lines: [LyricLine]) -> String {
        lines.map(\.text).joined(separator: "\n")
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
            textID = UUID()
            content = .lines(LyricsParser.lines(lyrics?.synced ?? lyrics?.plain ?? ""))
        } catch {
            if !Task.isCancelled { content = .failed(isOffline: error is URLError) }
        }
    }
}

/// Keeps the active line in the upper third. After scrolling by hand the text stays where it is
/// for a moment. A tap on a line jumps to it.
private struct SyncedLyrics: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Hold: Equatable {
        case none
        /// The text is moving under the finger or still rolling.
        case scrolling
        /// It has come to rest and goes back to the music soon.
        case resting
    }

    private struct Rest: Equatable {
        let hold: Hold
        let isPlaying: Bool
    }

    /// Lines light up a little early, so that they can be read in time.
    private static let lead: TimeInterval = 0.2
    /// Place of the active line as a share of the height.
    private static let focus: CGFloat = 0.3

    @State private var active: LyricLine.ID?
    @State private var hold = Hold.none

    private let lines: [LyricLine]
    private let sideMargin: CGFloat

    init(lines: [LyricLine], sideMargin: CGFloat) {
        self.lines = lines
        self.sideMargin = sideMargin
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: the exact height of every line is needed to scroll to one of them.
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(lines) { line in row(line) }
                    }
                    .padding(.horizontal, sideMargin)
                    .padding(.top, geometry.size.height * Self.focus)
                    .padding(.bottom, geometry.size.height * (1 - Self.focus))
                }
                .scrollIndicators(.hidden)
                .mask { LyricsFade() }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting {
                        hold = .scrolling
                    } else if phase == .idle, hold == .scrolling {
                        hold = .resting
                    }
                }
                .onAppear { follow(proxy, isAnimated: false) }
                .onChange(of: active) { _, _ in follow(proxy, isAnimated: true) }
                .onChange(of: hold) { _, _ in follow(proxy, isAnimated: true) }
            }
        }
        .background { clock }
        // While the music is paused nobody sings along, and the text waits as well.
        .task(id: Rest(hold: hold, isPlaying: audio.isPlaying)) {
            guard hold == .resting, audio.isPlaying else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { hold = .none }
        }
    }

    /// Looks for the active line several times a second. The rows are drawn again only when it changes.
    private var clock: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !audio.isPlaying)) { _ in
            Color.clear.onChange(of: currentLine, initial: true) { _, line in active = line }
        }
        .accessibilityHidden(true)
    }

    private var currentLine: LyricLine.ID? {
        LyricsParser.activeLine(lines, at: audio.currentTime + Self.lead)
    }

    private func follow(_ proxy: ScrollViewProxy, isAnimated: Bool) {
        // Before the first line the text waits at its beginning.
        guard hold == .none, let line = currentLine ?? lines.first?.id else { return }
        withAnimation(isAnimated && !reduceMotion ? Motion.lyrics : nil) {
            proxy.scrollTo(line, anchor: UnitPoint(x: 0.5, y: Self.focus))
        }
    }

    private func row(_ line: LyricLine) -> some View {
        let isActive = line.id == active
        return Button {
            guard let time = line.time else { return }
            hold = .none
            audio.seek(to: time)
        } label: {
            words(of: line)
                .font(.title.weight(.bold))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Scaling keeps the line breaks. Another font size would move the whole text.
                .scaleEffect(isActive ? 1 : 0.88, anchor: .leading)
                .opacity(isActive ? 1 : (hold == .none ? 0.4 : 0.7))
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .animation(reduceMotion ? nil : Motion.lyrics, value: isActive)
                .animation(Motion.reveal, value: hold)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .id(line.id)
    }

    @ViewBuilder
    private func words(of line: LyricLine) -> some View {
        if line.text.isEmpty {
            Image(systemName: "music.note")
                .accessibilityLabel(localization[.lyricsInterlude])
        } else {
            Text(line.text)
        }
    }
}

/// Lets the text fade out at the upper and lower edge.
private struct LyricsFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                Gradient.Stop(color: .clear, location: 0),
                Gradient.Stop(color: .black, location: 0.07),
                Gradient.Stop(color: .black, location: 0.86),
                Gradient.Stop(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

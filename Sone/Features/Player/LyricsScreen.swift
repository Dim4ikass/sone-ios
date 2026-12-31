import SwiftUI
import UIKit

/// Keep ink legible on a patterned page without covering the page itself.
extension View {
    @ViewBuilder func playerPaperLabel(_ enabled: Bool) -> some View {
        if enabled {
            self.foregroundStyle(RGB(0x38291E).color).padding(.horizontal, 4).background { RGB(0xFFF1D9).color }
        } else { self }
    }
}

/// Synced lyrics follow the music, both inline and in the full-screen reader.
struct LyricsScreen: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    /// Loaded by the player, which shows a part of the text itself.
    @ObservedObject var model: LyricsModel
    var inline = false

    @State private var copyCount = 0
    @State private var isCopied = false

    private let sideMargin: CGFloat = 28
    private var content: LyricsModel.Content { model.content(for: audio.currentTrack?.id) }

    var body: some View {
        if inline { page } else { standalone }
    }

    private var standalone: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, Metrics.gap)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(content == .loading ? nil : Motion.reveal, value: content)
            controls
                .padding(.horizontal, sideMargin)
                .padding(.bottom, Metrics.gap)
        }
        .background { PlayerBackdrop() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: audio.currentTrack, cornerRadius: Metrics.rowRadius, size: .row)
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

            if case .lines(let lines) = content, !lines.isEmpty { copyButton(lines.joinedText) }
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
                Image(systemName: "quote.bubble").accessibilityHidden(true)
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
                retry: { model.retry() }
            )
            .transition(.opacity)
        case .lines(let lines):
            if lines.isEmpty {
                EmptyStateView(
                    symbolName: "quote.bubble",
                    title: localization[.lyricsMissing],
                    text: localization[.lyricsMissingText],
                    retry: { model.retry() }
                )
                .transition(.opacity)
            } else if lines.isSynced {
                SyncedLyrics(lines: lines, sideMargin: sideMargin, paper: inline && design == .scrapbook)
                    .id(model.textID)
                    .transition(.opacity)
            } else {
                plainText(lines)
                    .id(model.textID)
                    .transition(.opacity)
            }
        }
    }

    /// Text without times is there to be read, so nothing in it is dimmed.
    private func plainText(_ lines: [LyricLine]) -> some View {
        ScrollView {
            Text(lines.joinedText)
                .font(.title3.weight(.medium))
                .lineSpacing(8)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .playerPaperLabel(inline && design == .scrapbook)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, sideMargin)
                .padding(.vertical, 32)
        }
        .scrollIndicators(.hidden)
        .sheetScrollEdges()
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

    /// Place of the active line as a share of the height.
    private static let focus: CGFloat = 0.3

    @State private var active: LyricLine.ID?
    @State private var hold = Hold.none

    private let lines: [LyricLine]
    private let sideMargin: CGFloat

    private let paper: Bool

    init(lines: [LyricLine], sideMargin: CGFloat, paper: Bool) {
        self.paper = paper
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
                .sheetScrollEdges()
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
        .background { LyricsClock(lines: lines, active: $active) }
        // While the music is paused nobody sings along, and the text waits as well.
        .task(id: Rest(hold: hold, isPlaying: audio.isPlaying)) {
            guard hold == .resting, audio.isPlaying else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { hold = .none }
        }
    }

    private var currentLine: LyricLine.ID? {
        LyricsParser.activeLine(lines, at: audio.currentTime + LyricsClock.lead)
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
                .playerPaperLabel(paper)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Scaling keeps the line breaks. Another font size would move the whole text.
                .scaleEffect(isActive ? 1 : 0.88, anchor: .leading)
                .opacity(isActive ? 1 : (paper ? 0.85 : (hold == .none ? 0.4 : 0.7)))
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

import SwiftUI

/// Full-screen player. It is a sheet, so it can be pulled down at any moment and springs back when
/// the finger changes its mind. The controls fill the first page, lyrics and technical details follow below.
struct PlayerScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var sound: SoundStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var isEqualizerPresented = false
    @State private var isLyricsPresented = false
    @State private var isQueuePresented = false
    /// The page of the track on its site.
    @State private var page: URL?
    @StateObject private var lyrics = LyricsModel()

    private struct LyricsRequest: Equatable {
        let track: Track.ID?
        let attempt: Int
    }

    private static let sideMargin: CGFloat = 24
    /// Height of everything on the first page except the cover, and the part of the next card that looks out
    /// from below.
    private static let controlsHeight: CGFloat = 388

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 22) {
                        cover(side: coverSide(in: geometry.size))
                        titles
                        SeekBar()
                        transport
                        services
                        if !lyrics.lines.isEmpty {
                            LyricsCard(lines: lyrics.lines, shareTitle: shareText) { isLyricsPresented = true }
                                .id(lyrics.textID)
                                .transition(.opacity)
                        }
                        statusPanel
                    }
                    .padding(.horizontal, Self.sideMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .animation(Motion.smooth, value: lyrics.content)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background { PlayerBackdrop() }
        .tint(theme.accent(for: colorScheme))
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .task(id: LyricsRequest(track: audio.currentTrack?.id, attempt: lyrics.attempt)) {
            await lyrics.load(for: audio.currentTrack)
        }
        .task(id: audio.currentTrack?.id) {
            page = nil
            guard let track = audio.currentTrack else { return }
            let found = try? await LibraryDatabase.shared.page(of: track.id)
            if !Task.isCancelled { page = found ?? nil }
        }
        .sheet(isPresented: $isEqualizerPresented) {
            NavigationStack { EqualizerScreen(isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isLyricsPresented) {
            LyricsScreen(model: lyrics)
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isQueuePresented) {
            QueueSheet()
                .tint(theme.accent(for: colorScheme))
        }
    }

    // MARK: - Parts

    /// The player closes with a swipe down. The bar is a button as well, for everybody who cannot swipe.
    private var header: some View {
        Button { dismiss() } label: {
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.primary.opacity(0.35))
                    .frame(width: 38, height: 5)
                Text(localization[audio.currentTrack == nil ? .nothingPlaying : .nowPlaying])
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[.closePlayer])
    }

    /// Steps back while paused, like a record that has been put down.
    private func cover(side: CGFloat) -> some View {
        ZStack {
            CoverView(track: audio.currentTrack, cornerRadius: Metrics.panelRadius, showsProgress: true)
                .id(audio.currentTrack?.id)
                .transition(coverChange)
        }
        .frame(width: side, height: side)
        .animation(Motion.smooth, value: audio.currentTrack?.id)
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 18, y: 10)
        .scaleEffect(audio.isActive || reduceMotion ? 1 : 0.9)
        .animation(Motion.smooth, value: audio.isActive)
    }

    private var coverChange: AnyTransition {
        if reduceMotion { return .opacity }
        return .scale(scale: 0.94).combined(with: .opacity)
    }

    private func coverSide(in size: CGSize) -> CGFloat {
        max(200, min(size.width - Self.sideMargin * 2, 512, size.height - Self.controlsHeight))
    }

    private var titles: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(audio.currentTrack.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                artistName
            }
            .contentTransition(.opacity)
            .animation(Motion.smooth, value: audio.currentTrack?.id)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let track = audio.currentTrack, track != .testTone {
                DislikeButton(track: track, skips: true)
                LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
            }
        }
    }

    /// Leads to the page of the artist.
    @ViewBuilder
    private var artistName: some View {
        let label = Text(audio.currentTrack.map { localization.artist(of: $0) } ?? " ")
            .font(.title3)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        if let name = audio.currentTrack?.artist.flatMap(Credits.primary) {
            Button { router.open(.artist(ArtistLink(name: name))) } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
        } else {
            label
        }
    }

    private var transport: some View {
        HStack(spacing: 0) {
            ShuffleButton()
            Spacer(minLength: 0)
            SkipButton(direction: .back, iconSize: 26, targetSize: 60)
            Spacer(minLength: 0)
            PlayPauseButton(iconSize: 32, targetSize: 78)
                .glassSurface(in: Circle(), interactive: true)
            Spacer(minLength: 0)
            SkipButton(direction: .forward, iconSize: 26, targetSize: 60)
            Spacer(minLength: 0)
            RepeatButton()
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    private var services: some View {
        HStack(spacing: 10) {
            OutputPill()
            Spacer(minLength: 0)
            GlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer]) {
                        isEqualizerPresented = true
                    }
                    .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    RoundShareButton(url: page, text: shareText, title: localization[.share])
                        .disabled(audio.currentTrack == nil)
                    RoundGlassButton(symbolName: "list.bullet", title: localization[.queue]) { isQueuePresented = true }
                }
            }
            .fixedSize()
        }
    }

    private var shareText: String {
        guard let track = audio.currentTrack else { return "" }
        return "\(localization.title(of: track)) – \(localization.artist(of: track))"
    }

    private var statusPanel: some View {
        EngineStatusView()
            .padding(Metrics.margin)
            .glassPanel()
    }
}

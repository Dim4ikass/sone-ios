import SwiftUI

/// Keep the flight anchor on the centre cover. Adjacent previews remain inside the artwork column.
struct StudioFocusedArtwork: View {
    @EnvironmentObject private var audio: AudioEngineManager
    let layout: StudioLayout

    var body: some View {
        InteractiveCover(side: layout.focusedSide, peeks: true) { track in
            if let track {
                StudioCover(track: track, size: track.id == audio.currentTrack?.id ? .full : .card)
                    .frame(width: layout.focusedSide, height: layout.focusedSide)
            }
        }
        .modifier(ArtworkEndpoint())
        .frame(width: layout.coverViewport, height: layout.cover)
        .clipped()
    }
}

struct StudioTrackTitle: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17

    var body: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 3) {
                if let station = radio.station {
                    credit(station.name).font(.title3.weight(.bold))
                    Text(localization[radio.state.messageKey ?? (radio.isActive ? .radioLive : .statePaused)])
                        .font(.subheadline).foregroundStyle(Studio.secondary)
                } else if let track = audio.currentTrack {
                    credit(localization.title(of: track)).font(.title3.weight(.bold))
                    if case .failed(let reason) = audio.state {
                        Text(localization[reason.messageKey]).font(.subheadline).foregroundStyle(Studio.secondary)
                    } else if let name = track.artist.flatMap(Credits.primary) {
                        Button { router.open(.artist(ArtistLink(name: name))) } label: {
                            credit(localization.artist(of: track))
                                .font(.subheadline).foregroundStyle(Color.white.opacity(0.9))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                        .accessibilityHint(localization[.goToArtist])
                    } else {
                        credit(localization.artist(of: track)).font(.subheadline).foregroundStyle(Color.white.opacity(0.9))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if radio.station == nil, audio.radioSource != nil, let track = audio.currentTrack,
               !recommendations.isDisliked(track) {
                StudioButton(symbol: "xmark", title: .dislike) {
                    Task {
                        await recommendations.hide(track, blockArtist: false, from: audio, skips: true,
                                                   toasts: toasts, localization: localization)
                    }
                }
            }
            StudioSave(large: true)
        }
    }

    @ViewBuilder private func credit(_ text: String) -> some View {
        if reduced || bodySize > 22 {
            Text(text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            MarqueeText(text)
        }
    }
}

/// Never share a local file, private path or a previous track's link.
struct StudioShare: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @State private var page: URL?
    @State private var resolvedID: String?
    let track: Track
    var menu = false
    var ready = true

    var body: some View {
        Group {
            if resolvedID == track.id, let page {
                ShareLink(item: page) { icon }
            } else {
                ShareLink(item: "\(localization.title(of: track)) – \(localization.artist(of: track))") { icon }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[.share])
        .task(id: ready ? track.id : nil) {
            guard ready, resolvedID != track.id else { return }
            let id = track.id
            await audio.waitForSkips()
            guard !Task.isCancelled else { return }
            let url = try? await LibraryDatabase.shared.page(of: id)
            guard !Task.isCancelled, menu || audio.currentTrack?.id == id else { return }
            page = url
            resolvedID = id
        }
    }

    @ViewBuilder private var icon: some View {
        if menu { StudioActionLabel(symbol: "square.and.arrow.up", title: localization[.share]) }
        else { StudioIcon(symbol: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle()) }
    }
}

struct StudioDetails: View {
    @EnvironmentObject private var localization: LocalizationManager
    let track: Track
    @Binding var sheet: StudioSheet?
    @ObservedObject var lyrics: LyricsModel
    let ready: Bool

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            let title = "\(localization.title(of: track)) – \(localization.artist(of: track))"
            LyricsCard(content: lyrics.content(for: track.id), textID: lyrics.textID, shareTitle: title) { sheet = .lyrics }
            if ready {
                EngineStatusView()
                    .padding(16)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
                if let name = track.artist.flatMap(Credits.primary) { AboutArtistCard(name: name) }
            }
        }
    }
}

/// One line next to the cover, using the same timed text as the expanded reader.
struct StudioLyricLine: View {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var active: LyricLine.ID?
    private let content: LyricsModel.Content
    private let expand: () -> Void

    init(_ content: LyricsModel.Content, expand: @escaping () -> Void) {
        self.content = content
        self.expand = expand
    }

    var body: some View {
        Button(action: expand) {
            HStack(spacing: 8) {
                Image(systemName: "quote.bubble").accessibilityHidden(true)
                Text(line).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                if case .lines(let lines) = content, lines.isSynced {
                    LyricsClock(lines: lines, active: $active)
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityHint(localization[.expand])
    }

    private var line: String {
        switch content {
        case .loading: return localization[.lyricsLoading]
        case .failed: return localization[.lyricsFailed]
        case .lines(let lines):
            guard !lines.isEmpty else { return localization[.lyricsMissing] }
            let index = active ?? 0
            let text = lines[lines.indices.contains(index) ? index : 0].text
            return text.isEmpty ? "♪" : text
        }
    }
}

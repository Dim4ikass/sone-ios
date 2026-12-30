import SwiftUI

struct StudioTrackTitle: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter

    var body: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 3) {
                if let station = radio.station {
                    MarqueeText(station.name).font(.title3.weight(.bold))
                    Text(localization[radio.state.messageKey ?? (radio.isActive ? .radioLive : .statePaused)])
                        .font(.subheadline).foregroundStyle(Studio.secondary)
                } else if let track = audio.currentTrack {
                    MarqueeText(localization.title(of: track)).font(.title3.weight(.bold))
                    if case .failed(let reason) = audio.state {
                        Text(localization[reason.messageKey]).font(.subheadline).foregroundStyle(Studio.secondary)
                    } else if let name = track.artist.flatMap(Credits.primary) {
                        Button { router.open(.artist(ArtistLink(name: name))) } label: {
                            MarqueeText(localization.artist(of: track)).font(.subheadline).foregroundStyle(Studio.secondary)
                        }
                        .buttonStyle(.pressable)
                        .accessibilityHint(localization[.goToArtist])
                    } else {
                        MarqueeText(localization.artist(of: track)).font(.subheadline).foregroundStyle(Studio.secondary)
                    }
                }
            }
            .lineLimit(1)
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
    @EnvironmentObject private var audio: AudioEngineManager
    let track: Track
    @Binding var sheet: StudioSheet?
    @ObservedObject var lyrics: LyricsModel

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            let title = "\(localization.title(of: track)) – \(localization.artist(of: track))"
            LyricsCard(content: lyrics.content, textID: lyrics.textID, shareTitle: title) { sheet = .lyrics }
            EngineStatusView()
                .padding(16)
                .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
            if let name = track.artist.flatMap(Credits.primary) { AboutArtistCard(name: name) }
            if let position = audio.queue.following {
                let next = audio.queue[position]
                Button { sheet = .queue } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text(localization[.studioNext]).font(.subheadline.weight(.bold))
                            Spacer(minLength: 0)
                            Text(localization[.studioQueue]).font(.caption.weight(.bold)).foregroundStyle(Studio.green)
                        }
                        HStack(spacing: 12) {
                            StudioCover(track: next).frame(width: 48, height: 48)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(localization.title(of: next)).font(.subheadline.weight(.medium))
                                Text(localization.artist(of: next)).font(.caption).foregroundStyle(Studio.secondary)
                            }
                            .lineLimit(1)
                        }
                    }
                    .padding(16)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.pressable)
            }
        }
        .task(id: LyricsModel.Request(track: track.id, attempt: lyrics.attempt)) {
            lyrics.clear()
            await audio.waitForSkips()
            if !Task.isCancelled { await lyrics.load(for: track) }
        }
    }
}

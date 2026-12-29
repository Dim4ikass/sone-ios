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
                    Text(station.name).font(.title3.weight(.bold))
                    Text(localization[radio.state.messageKey ?? (radio.isActive ? .radioLive : .statePaused)])
                        .font(.subheadline).foregroundStyle(Studio.secondary)
                } else if let track = audio.currentTrack {
                    Text(localization.title(of: track)).font(.title3.weight(.bold))
                    if case .failed(let reason) = audio.state {
                        Text(localization[reason.messageKey]).font(.subheadline).foregroundStyle(Studio.secondary)
                    } else if let name = track.artist.flatMap(Credits.primary) {
                        Button { router.open(.artist(ArtistLink(name: name))) } label: {
                            Text(localization.artist(of: track)).font(.subheadline).foregroundStyle(Studio.secondary)
                        }
                        .buttonStyle(.pressable)
                        .accessibilityHint(localization[.goToArtist])
                    } else {
                        Text(localization.artist(of: track)).font(.subheadline).foregroundStyle(Studio.secondary)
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
    @EnvironmentObject private var router: AppRouter
    let track: Track
    @Binding var sheet: StudioSheet?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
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
            Button { sheet = .lyrics } label: {
                HStack {
                    Label(localization[.lyrics], systemImage: "quote.bubble")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                }
                .padding(16)
                .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.pressable)
            EngineStatusView()
                .padding(16)
                .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
            if let name = track.artist.flatMap(Credits.primary) {
                Button { router.open(.artist(ArtistLink(name: name))) } label: {
                    HStack {
                        Text(name).font(.headline)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }
                    .padding(16)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
            }
        }
    }
}

struct StudioLyrics: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @StateObject private var model = LyricsModel()

    var body: some View {
        LyricsScreen(model: model)
            .task(id: LyricsModel.Request(track: audio.currentTrack?.id, attempt: model.attempt)) {
                model.clear()
                await audio.waitForSkips()
                if !Task.isCancelled { await model.load(for: audio.currentTrack) }
            }
    }
}

import SwiftUI

/// A single bar host for all tabs. The resume offer has priority only when nothing is playing.
struct StudioMini: View {
    @Environment(\.accessibilityReduceTransparency) private var solidBars
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        panel
            .animation(Motion.overlay(reduced: reduced), value: audio.currentTrack == nil)
            .animation(Motion.overlay(reduced: reduced), value: radio.station == nil)
            .animation(Motion.overlay(reduced: reduced), value: sync.resume == nil)
    }

    @ViewBuilder private var panel: some View {
        if !car.isPresented {
            if let resume = sync.resume, MiniPlayer.canOffer(audio: audio.state, radio: radio.state) {
                ResumeOffer(resume: resume, padding: 8, coverSide: 44)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
                    .transition(.opacity)
            } else if radio.station != nil || audio.currentTrack != nil {
                HStack(spacing: 0) {
                    StudioMiniTitle()
                    if radio.station == nil {
                        SkipButton(direction: .back, iconSize: 16)
                    }
                    StudioPlay(large: false)
                    if radio.station == nil {
                        SkipButton(direction: .forward, iconSize: 16)
                    }
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 60)
                .modifier(MiniLift())
                .background(StudioPalette.color(theme.coverTones, at: 0.335).opacity(solidBars ? 1 : 0.88), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottom) {
                    if radio.station == nil {
                        StudioProgress(compact: true).padding(.horizontal, 9)
                    }
                }
                .transition(MiniPlayer.entrance(reduced: reduced))
            }
        }
    }
}

private struct StudioMiniTitle: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Button {
            lift.move(open: true, router: router, reduced: reduced)
        } label: {
            Group {
                if let station = radio.station {
                    label(station.name, localization[radio.state.messageKey ?? .radio]) {
                        StationLogo(station: station, cornerRadius: 4, size: .row)
                    }
                } else if let track = audio.currentTrack {
                    StudioSwipe(track: track, compact: true) { visible in
                        label(localization.title(of: visible), subtitle(visible)) {
                            StudioCover(track: visible).modifier(ArtworkEndpoint(mini: true))
                        }
                    }
                    .overlay(alignment: .leading) { MiniArtworkAnchor() }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityHint(localization[.openPlayer])
    }

    private func subtitle(_ track: Track) -> String {
        if track.id == audio.currentTrack?.id, case .failed(let reason) = audio.state { return localization[reason.messageKey] }
        return localization.artist(of: track)
    }

    private func label<Art: View>(_ title: String, _ detail: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 8) {
            art().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                MarqueeText(title, isRunning: !router.isPlayerPresented).font(.subheadline.weight(.semibold))
                MarqueeText(detail, isRunning: !router.isPlayerPresented).font(.caption.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.82))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct StudioSave: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var stations: RadioStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    var large = false

    var body: some View {
        if let station = radio.station {
            let saved = stations.isFavorite(station)
            button(saved, title: saved ? .radioRemoveFavorite : .radioAddFavorite) { stations.toggleFavorite(station) }
        } else if let track = audio.currentTrack {
            let saved = library.data.favorites.contains(track.id)
            button(saved, title: saved ? .unlike : .like) { Task { await library.toggle(track.id) } }
                .disabled(library.isBusy)
        }
    }

    private func button(_ saved: Bool, title: L10nKey, action: @escaping () -> Void) -> some View {
        PlaybackButton(action: action) {
            Image(systemName: saved ? "checkmark.circle.fill" : "plus.circle")
                .font(.system(size: large ? 28 : 21, weight: .medium))
                .foregroundStyle(saved ? Studio.green : Color.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(localization[title])
        .accessibilityAddTraits(saved ? .isSelected : [])
    }
}

struct StudioPlay: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var localization: LocalizationManager
    let large: Bool

    var body: some View {
        let live = radio.station != nil
        let active = live ? radio.isActive : audio.isActive
        let side: CGFloat = large ? 64 : 44
        return PlaybackButton {
            if live { radio.togglePlayPause() } else { audio.togglePlayPause() }
        } label: {
            PlaybackGlyph(active: active, side: large ? 34 : 19, studio: true)
                .foregroundStyle(large ? Color.black : Color.white)
                .frame(width: side, height: side)
                .background(large ? Color.white : Color.clear, in: Circle())
                .contentShape(Rectangle())
        }
        .accessibilityLabel(localization[active ? .pause : .play])
    }
}

/// The native picker alone handles the touch and presents the current device list.
struct StudioOutput: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    var ready = true
    var menu = false

    var body: some View {
        let symbol = audio.outputInfo.kind == .headphones ? "headphones" : "airplayaudio"
        Group {
            if menu {
                StudioActionLabel(symbol: symbol, title: localization[.outputDevice])
                    .accessibilityHidden(true)
            } else {
                StudioIcon(symbol: symbol)
                    .foregroundStyle(audio.outputInfo.kind == .wireless ? Studio.green : Color.white)
                    .frame(width: 44, height: 44)
            }
        }
        .overlay {
            if ready {
                RoutePicker()
                    .accessibilityLabel(localization[.outputDevice])
                    .accessibilityValue(audio.outputInfo.name ?? "")
            }
        }
    }
}

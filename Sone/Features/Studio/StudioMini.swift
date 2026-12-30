import SwiftUI

/// A single bar host for all tabs. The resume offer has priority only when nothing is playing.
struct StudioMini: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var theme: ThemeManager
    @State private var paired = false

    var body: some View {
        if !car.isPresented {
            if let resume = sync.resume, MiniPlayer.canOffer(audio: audio.state, radio: radio.state) {
                ResumeOffer(resume: resume, padding: 8, coverSide: 44)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
            } else if radio.station != nil || audio.currentTrack != nil {
                HStack(spacing: 0) {
                    StudioMiniTitle()
                    StudioOutput()
                    if paired, radio.station == nil, let track = audio.currentTrack {
                        MiniTrackActions(track: track) { StudioPlay(large: false) }
                    } else {
                        StudioSave()
                        StudioPlay(large: false)
                    }
                }
                .padding(.horizontal, 8)
                .frame(minHeight: TabBar.height)
                .modifier(MiniLift())
                .onGeometryChange(for: Bool.self) { TabBar.fitsMiniActions(width: $0.size.width, studio: true) } action: { paired = $0 }
                .background(StudioPalette.color(theme.coverTones, at: 0.335), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottom) {
                    if radio.station == nil, audio.duration > 0 {
                        StudioProgress(compact: true).padding(.horizontal, 9)
                    }
                }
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
                        label(localization.title(of: visible), subtitle(visible)) { StudioCover(track: visible) }
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityHint(localization[.openPlayer])
        .accessibilityActions {
            if radio.station == nil {
                if audio.canSkipToPrevious { Button(localization[.previousTrack]) { audio.skipToPrevious() } }
                if audio.canSkipForward { Button(localization[.nextTrack]) { audio.skipForward() } }
            }
        }
    }

    private func subtitle(_ track: Track) -> String {
        if track.id == audio.currentTrack?.id, case .failed(let reason) = audio.state { return localization[reason.messageKey] }
        return localization.artist(of: track)
    }

    private func label<Art: View>(_ title: String, _ detail: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 8) {
            art().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                MarqueeText(title).font(.caption.weight(.semibold))
                MarqueeText(detail).font(.caption).foregroundStyle(Color.white.opacity(0.78))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Keep the same two track actions beside Play in both shells. Radio keeps its own favorite.
struct MiniTrackActions<Play: View>: View {
    let track: Track
    var classic = false
    @ViewBuilder let play: () -> Play

    var body: some View {
        HStack(spacing: 0) {
            DislikeButton(track: track)
                .frame(width: Metrics.touchTarget)
            StudioSave(classic: classic)
            play()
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
    var classic = false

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
        Button(action: action) {
            Image(systemName: saved ? "checkmark.circle.fill" : "plus.circle")
                .font(.system(size: large ? 28 : 21, weight: .medium))
                .foregroundStyle(ink(saved))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[title])
        .accessibilityAddTraits(saved ? .isSelected : [])
    }

    private func ink(_ saved: Bool) -> AnyShapeStyle {
        if classic { return saved ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary) }
        return AnyShapeStyle(saved ? Studio.green : Color.white)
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
        return Button {
            if live { radio.togglePlayPause() } else { audio.togglePlayPause() }
        } label: {
            Image(systemName: active ? "pause.fill" : "play.fill")
                .font(.system(size: large ? 25 : 19, weight: .semibold))
                .foregroundStyle(large ? Color.black : Color.white)
                .offset(x: active ? 0 : (large ? 2 : 1))
                .frame(width: side, height: side)
                .background(large ? Color.white : Color.clear, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.96, spring: Motion.press))
        .accessibilityLabel(localization[active ? .pause : .play])
    }
}

/// The native picker alone handles the touch and presents the current device list.
struct StudioOutput: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    var ready = true

    var body: some View {
        ZStack {
            StudioIcon(symbol: audio.outputInfo.kind == .headphones ? "headphones" : "airplayaudio")
                .foregroundStyle(audio.outputInfo.kind == .wireless ? Studio.green : Color.white)
            if ready {
                RoutePicker()
                    .accessibilityLabel(localization[.outputDevice])
                    .accessibilityValue(audio.outputInfo.name ?? "")
            }
        }
        .frame(width: 44, height: 44)
    }
}

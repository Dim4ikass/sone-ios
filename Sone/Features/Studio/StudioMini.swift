import SwiftUI

/// A single bar host for all tabs. The resume offer has priority only when nothing is playing.
struct StudioMini: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        if !car.isPresented {
            if let resume = sync.resume, MiniPlayer.canOffer(audio: audio.state, radio: radio.state) {
                ResumeOffer(resume: resume, padding: 8, coverSide: 44)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 8))
            } else if radio.station != nil || audio.currentTrack != nil {
                HStack(spacing: 0) {
                    StudioMiniTitle()
                    StudioOutput()
                    StudioSave()
                    StudioPlay(large: false)
                }
                .padding(.horizontal, 8)
                .frame(minHeight: TabBar.height)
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
    @EnvironmentObject private var lift: StudioLift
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
                    StudioSwipe(track: track) { visible in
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
        .gesture(DirectionalPan(
            axis: .vertical,
            canBegin: { value, _ in value.velocity.y < 0 && StudioMotion.vertical(value.velocity) },
            onChange: { lift.pull($0, fromMini: true) },
            onEnd: { lift.release($0, fromMini: true, router: router, reduced: reduced) }
        ))
    }

    private func subtitle(_ track: Track) -> String {
        if track.id == audio.currentTrack?.id, case .failed(let reason) = audio.state { return localization[reason.messageKey] }
        return localization.artist(of: track)
    }

    private func label<Art: View>(_ title: String, _ detail: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 8) {
            art().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Color.white.opacity(0.78))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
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
        Button(action: action) {
            Image(systemName: saved ? "checkmark.circle.fill" : "plus.circle")
                .font(.system(size: large ? 28 : 21, weight: .medium))
                .foregroundStyle(saved ? Studio.green : Color.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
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
        .buttonStyle(PressableButtonStyle(scale: 0.96, spring: .easeOut(duration: 0.11)))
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

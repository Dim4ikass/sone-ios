import SwiftUI

/// Another device was the last one to play something. One tap goes on with it here, nothing starts by itself.
struct ResumeOffer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    @State private var track: Track?

    init() {}

    var body: some View {
        Group {
            if let resume = sync.resume, let title = title(of: resume) {
                card(resume, title: title).transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: sync.resume?.updatedAt)
        .animation(Motion.smooth, value: track?.id)
        .task(id: sync.resume?.trackID) {
            guard let id = sync.resume?.trackID else { return track = nil }
            track = try? await LibraryDatabase.shared.tracks([id]).first
        }
    }

    private func title(of resume: SyncResume) -> String? {
        if let station = resume.station { return station.name }
        guard let track, track.id == resume.trackID else { return nil }
        return localization.title(of: track)
    }

    private func card(_ resume: SyncResume, title: String) -> some View {
        HStack(spacing: Metrics.gap) {
            Button(action: sync.takeResume) {
                HStack(spacing: Metrics.gap) {
                    Group {
                        if let station = resume.station {
                            StationLogo(station: station, size: .row)
                        } else {
                            CoverView(track: track, size: .row)
                        }
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(localization[.resumeOffer]).font(.footnote).foregroundStyle(.secondary)
                        Text(verbatim: title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.tint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            Button(action: sync.dismissResume) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(localization[.resumeHide])
        }
        .sectionCard()
    }
}

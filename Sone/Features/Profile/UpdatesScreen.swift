import SwiftUI

extension AppEvent.Kind {
    var symbolName: String {
        switch self {
        case .playlistImported: return "music.note.list"
        case .filesImported: return "square.and.arrow.down"
        case .backupImported: return "externaldrive"
        case .updateReady: return "sparkles"
        }
    }
}

extension LocalizationManager {
    func title(of event: AppEvent.Kind) -> String {
        switch event {
        case .playlistImported(let title, let added): return String(format: self[.eventPlaylist], title, added)
        case .filesImported(let count): return String(format: self[.eventFiles], count)
        case .backupImported(let playlists, let favorites):
            return String(format: self[.eventBackup], playlists, favorites)
        case .updateReady(let version): return String(format: self[.eventVersion], version)
        }
    }
}

/// New releases of followed artists and what has happened in the app.
struct UpdatesScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var updates: UpdatesService

    private static let releaseLimit = 20

    var body: some View {
        ScreenScaffold(title: localization[.updates]) {
            WhatsNewButton()
            if updates.releases.isEmpty, updates.events.isEmpty {
                EmptyStateView(symbolName: "bell", title: localization[.updatesEmpty], text: localization[.newReleasesHint])
            }
            if updates.unreadCount > 0 {
                Button {
                    Task { await updates.markAllRead() }
                } label: {
                    Label(localization[.updatesMarkRead], systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable(haptic: true))
                .glassSurface(in: ControlShape(), interactive: true)
                .transition(.opacity)
            }
            if !updates.events.isEmpty { events }
            if !updates.releases.isEmpty { releases }
        }
        .animation(Motion.smooth, value: updates.unreadCount)
        .animation(Motion.smooth, value: updates.events)
    }

    private var events: some View {
        SectionView(localization[.updatesEvents]) {
            Button { updates.clearEvents() } label: {
                Image(systemName: "trash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(localization[.updatesClear])
        } content: {
            VStack(spacing: 0) {
                ForEach(updates.events) { event in
                    Button { updates.markRead(event) } label: { row(event) }
                        .buttonStyle(.pressable)
                    if event.id != updates.events.last?.id { Divider().padding(.leading, 56) }
                }
            }
            .glassPanel()
        }
    }

    private func row(_ event: AppEvent) -> some View {
        HStack(spacing: Metrics.gap) {
            Image(systemName: event.kind.symbolName)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(localization.title(of: event.kind))
                    .font(.subheadline.weight(event.isRead ? .regular : .semibold))
                    .multilineTextAlignment(.leading)
                Text(event.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: localization.locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !event.isRead { Circle().fill(.tint).frame(width: 8, height: 8) }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var releases: some View {
        SectionView(localization[.newReleases]) {
            SectionLink(title: localization[.showAll], route: .releases)
        } content: {
            LazyVStack(spacing: 0) {
                ForEach(updates.releases.prefix(Self.releaseLimit)) { item in FollowedReleaseRow(item: item) }
            }
        }
    }
}

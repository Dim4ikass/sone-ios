import SwiftUI

extension Studio {
    static let panel = RGB(0x1D1D1D).color
}

struct StudioProfileDestination: View {
    let route: AppRoute

    var body: some View {
        Group {
            switch route {
            case .settings(let page): SettingsScreen(page: page)
            case .stats: StudioStats()
            case .updates: StudioUpdates()
            case .recents: StudioRecent()
            default: EmptyView()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Leave the back button and page actions available while the title recedes.
struct StudioProfilePage<Actions: View, Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    let title: L10nKey
    var settingsSymbol: String? = nil
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let content: () -> Content

    var body: some View {
        StudioScroll(placement: .navigation) {
            HStack(spacing: 8) {
                StudioButton(symbol: "chevron.left", title: .back) { dismiss() }
                    .background(Studio.surface, in: Circle())
                HStack(spacing: 8) {
                    if let settingsSymbol {
                        Image(systemName: settingsSymbol).font(.body.weight(.medium))
                            .foregroundStyle(Studio.green).accessibilityHidden(true)
                    }
                    Text(localization[title])
                        .font(settingsSymbol == nil ? .subheadline.weight(.bold) : .title2.weight(.bold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
                .scrollingTitle()
                ZStack { actions() }
                    .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 16)
        } content: {
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 16).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background {
            if settingsSymbol != nil { StudioBackdrop() }
            else { Studio.background.ignoresSafeArea() }
        }
    }
}

private struct StudioRecent: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var service: ListeningStatsService
    @Environment(\.engine) private var engine
    @State private var loaded = false

    var body: some View {
        StudioProfilePage(title: .recents) { EmptyView() } content: {
            if service.recent.isEmpty {
                Text(localization[loaded ? .recentsEmpty : .loading])
                    .font(.subheadline).foregroundStyle(Studio.secondary).padding(16)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(service.recent) { track in
                        HStack(spacing: 8) {
                            Button { engine?.play(track, in: service.recent) } label: {
                                HStack(spacing: 12) {
                                    StudioCover(track: track).frame(width: 48, height: 48)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(localization.title(of: track)).font(.subheadline.weight(.medium))
                                        Text(localization.artist(of: track)).font(.caption).foregroundStyle(Studio.secondary)
                                    }
                                    .multilineTextAlignment(.leading).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .frame(minHeight: 64).contentShape(Rectangle())
                            }
                            .buttonStyle(.pressable).studioHold(track: track)
                            StudioTrackMenuButton(track: track)
                        }
                    }
                }
                .padding(.leading, 16).padding(.trailing, 6)
            }
        }
        .historyTask(id: 0) {
            await service.loadRecent()
            if !Task.isCancelled { loaded = true }
        }
    }
}

private struct StudioUpdates: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var updates: UpdatesService
    @State private var clear = false

    var body: some View {
        StudioProfilePage(title: .updates) {
            if updates.unreadCount > 0 {
                StudioButton(symbol: "checkmark", title: .updatesMarkRead) {
                    Task { await updates.markAllRead() }
                }
                .background(Studio.surface, in: Circle())
            }
        } content: {
            StudioActionRow(symbol: "sparkles", title: .whatsNew) { updates.isWhatsNewPresented = true }
            if updates.events.isEmpty && updates.releases.isEmpty {
                Text(localization[.updatesEmpty]).font(.headline).padding(.horizontal, 16)
                Text(localization[.newReleasesHint]).font(.subheadline).foregroundStyle(Studio.secondary).padding(16)
            }
            LazyVStack(alignment: .leading, spacing: 8) {
                if !updates.events.isEmpty {
                    HStack {
                        Text(localization[.updatesEvents]).font(.headline).accessibilityAddTraits(.isHeader)
                        Spacer()
                        StudioButton(symbol: "trash", title: .updatesClear) { clear = true }
                    }
                    ForEach(updates.events) { event in
                        Button { updates.markRead(event) } label: {
                            HStack(spacing: 12) {
                                StudioIcon(symbol: event.kind.symbolName)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(localization.title(of: event.kind))
                                        .font(.subheadline.weight(event.isRead ? .regular : .semibold))
                                    Text(event.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: localization.locale)))
                                        .font(.caption).foregroundStyle(Studio.secondary)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if !event.isRead { Circle().fill(Studio.green).frame(width: 8, height: 8) }
                            }
                            .padding(12)
                            .background(Studio.panel, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.pressable)
                    }
                }
                if !updates.releases.isEmpty {
                    Text(localization[.newReleases]).font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 12)
                    ForEach(updates.releases) { item in FollowedReleaseRow(item: item) }
                }
            }
            .padding(.horizontal, 16)
        }
        .alert(localization[.updatesClear], isPresented: $clear) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.delete], role: .destructive) { updates.clearEvents() }
        }
    }
}

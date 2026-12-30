import Foundation
#if canImport(ActivityKit)
import ActivityKit
import UserNotifications
#endif

/// Shared with the widget extension. Never send titles, track lists or links to the Lock Screen.
struct ImportActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let status: String
        let processed: String
        let percent: Int
        let stale: String
    }
}

#if !SONE_CONTROLS_EXTENSION
import UIKit

/// iOS 26 renders its own Live Activity for a continued task. Use ours only without that grant.
@MainActor
final class ImportDisplay {
    private let strings: LocalizationManager
    private var activity: Activity<ImportActivity>?
    private var requested = false
    private var update: Task<Void, Never>?

    init(strings: LocalizationManager) {
        self.strings = strings
        // A killed process cannot call end. Remove its stale counts on the next launch.
        for old in Activity<ImportActivity>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func show(_ progress: ImportProgress, foreground: Bool) {
        let state = ImportActivity.ContentState(
            title: strings[.importMusic], status: strings[progress.phase.importLabel],
            processed: strings.text(of: progress), percent: Int(progress.share * 100), stale: strings[.importStale]
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))
        if let activity {
            update?.cancel()
            update = Task { if !Task.isCancelled { await activity.update(content) } }
        } else if foreground, !requested, ActivityAuthorizationInfo().areActivitiesEnabled {
            requested = true
            activity = try? Activity.request(attributes: ImportActivity(), content: content, pushType: nil)
        }
    }

    func finish(completed: ImportProgress?) -> Task<Void, Never> {
        let old = activity
        activity = nil
        requested = false
        update?.cancel()
        update = nil
        return Task { [strings] in
            if let old { await old.end(nil, dismissalPolicy: .immediate) }
            guard let completed else { return }
            await Self.notify(title: strings[.importCompleted], body: strings.text(of: completed))
        }
    }

    static func notify(title: String, body: String) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let message = UNMutableNotificationContent()
        message.title = title
        message.body = body
        let request = UNNotificationRequest(identifier: "sone.import.finished", content: message, trigger: nil)
        try? await center.add(request)
    }
}

/// Document-provider URLs belong to this picker session. Give the existing sandbox copy
/// a short grace period, without storing those URLs or launching a second copy after expiry.
@MainActor
final class AudioFileImport {
    private var token = UIBackgroundTaskIdentifier.invalid

    func copy(_ urls: [URL], into library: LibraryStore, strings: LocalizationManager) async -> [Track] {
        guard !urls.isEmpty, !library.isBusy, !library.isImporting else { return [] }
        token = UIApplication.shared.beginBackgroundTask(withName: "Import audio files") { [weak self] in self?.end() }
        defer { end() }
        let added = await library.importFiles(urls)
        if !added.isEmpty {
            let count = String(format: strings[.eventFiles], added.count)
            await ImportDisplay.notify(title: strings[.importCompleted], body: count)
        }
        return added
    }

    private func end() {
        guard token != .invalid else { return }
        UIApplication.shared.endBackgroundTask(token)
        token = .invalid
    }
}
#endif

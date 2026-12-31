import SwiftUI

/// What was searched for, newest first. Kept on this device only, not in the backup.
struct SearchHistory: Equatable {
    static let limit = 20
    /// Whoever pastes a whole text does not want to find it here again.
    private static let longest = 200
    private static let prefix = "searchHistory.profile.1."

    /// Old unscoped history has no reliable owner. Do not copy it to a
    /// newly connected profile, or silently delete it on a profile switch.
    static func scope(_ account: SyncAccount?) -> String {
        guard let account else { return prefix + "local" }
        let server = account.url
        let parts = [server.scheme ?? "", server.host ?? "", String(server.port ?? -1), server.path, account.profileID]
        return prefix + Data(parts.map { "\($0.utf8.count):\($0)" }.joined().utf8).base64EncodedString()
    }

    static func retainedTracks(in defaults: UserDefaults) -> [String] {
        let entries = defaults.dictionaryRepresentation()
        return entries.compactMap { key, value -> [String]? in
            guard key.hasPrefix(prefix), key.hasSuffix(".art") else { return nil }
            return (value as? [String: String]).map { Array($0.values.prefix(limit)) }
        }.flatMap { $0 }
    }

    static func reset(in defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) ||
            key == "searchHistory" || key == "searchHistory.art" {
            defaults.removeObject(forKey: key)
        }
    }

    private(set) var queries: [String] = []
    private(set) var art: [String: String] = [:]

    /// - Parameter queries: Newest first.
    init(_ queries: [String] = []) {
        for query in queries.reversed() { add(query) }
    }

    init(from defaults: UserDefaults, scope: String = "searchHistory") {
        self.init(defaults.stringArray(forKey: scope) ?? [])
        if let values = defaults.dictionary(forKey: scope + ".art") as? [String: String] {
            art = values.filter { queries.contains($0.key) }
        }
    }

    func save(in defaults: UserDefaults, scope: String = "searchHistory") {
        defaults.set(queries, forKey: scope)
        defaults.set(art, forKey: scope + ".art")
    }

    /// A query that is there already moves to the top and takes over the new spelling.
    mutating func add(_ query: String, track: String? = nil) {
        let query = query.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !query.isEmpty, query.count <= Self.longest else { return }
        let previous = queries.first { SongText.fold($0) == SongText.fold(query) }.flatMap { art[$0] }
        remove(query)
        queries.insert(query, at: 0)
        art[query] = track ?? previous
        queries = Array(queries.prefix(Self.limit))
        art = art.filter { queries.contains($0.key) }
    }

    /// In any case and with any accents.
    mutating func remove(_ query: String) {
        let key = SongText.fold(query)
        queries.removeAll { SongText.fold($0) == key }
        art = art.filter { queries.contains($0.key) }
    }

    mutating func clear() { queries = []; art = [:] }
}

struct RecentQuery: View {
    @EnvironmentObject private var search: SearchStore
    let query: String

    var body: some View {
        HStack(spacing: Metrics.gap) {
            if let id = search.history.art[query], let track = search.historyArt[id] {
                CoverView(track: track, cornerRadius: 6, size: .row)
                    .frame(width: 36, height: 36).accessibilityHidden(true)
            } else {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary)
                    .frame(width: 36).accessibilityHidden(true)
            }
            Text(query).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// The last queries below the empty search field. A tap searches again.
struct SearchHistoryList: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    @State private var isExpanded = false

    /// More of them would push everything else on the page out of sight.
    private static let preview = 5

    var body: some View {
        let queries = search.history.queries
        if !queries.isEmpty {
            SectionView(localization[.searchHistory]) {
                Button { withAnimation(Motion.smooth) { search.clearHistory() } } label: {
                    Text(localization[.clear])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable(haptic: true))
            } content: {
                VStack(spacing: 0) {
                    ForEach(isExpanded ? queries : Array(queries.prefix(Self.preview)), id: \.self) { query in
                        row(query).transition(.opacity)
                    }
                }
                if !isExpanded, queries.count > Self.preview {
                    Button(localization[.showAll]) { withAnimation(Motion.smooth) { isExpanded = true } }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Metrics.touchTarget)
                }
            }
            .task(id: search.history) { await search.loadHistoryArt() }
        }
    }

    private func row(_ query: String) -> some View {
        HStack(spacing: 0) {
            Button { search.repeatQuery(query) } label: {
                RecentQuery(query: query)
            }
            .buttonStyle(.pressable)
            Button { withAnimation(Motion.smooth) { search.forget(query) } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("\(localization[.delete]): \(query)")
        }
    }
}

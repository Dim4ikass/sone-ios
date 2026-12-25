import SwiftUI

/// What was searched for, newest first. Kept on this device only, not in the backup.
struct SearchHistory: Equatable {
    static let limit = 20
    /// Whoever pastes a whole text does not want to find it here again.
    private static let longest = 200
    private static let storageKey = "searchHistory"

    private(set) var queries: [String] = []

    /// - Parameter queries: Newest first.
    init(_ queries: [String] = []) {
        for query in queries.reversed() { add(query) }
    }

    init(from defaults: UserDefaults) { self.init(defaults.stringArray(forKey: Self.storageKey) ?? []) }

    func save(in defaults: UserDefaults) { defaults.set(queries, forKey: Self.storageKey) }

    /// A query that is there already moves to the top and takes over the new spelling.
    mutating func add(_ query: String) {
        let query = query.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !query.isEmpty, query.count <= Self.longest else { return }
        remove(query)
        queries.insert(query, at: 0)
        queries = Array(queries.prefix(Self.limit))
    }

    /// In any case and with any accents.
    mutating func remove(_ query: String) {
        let key = SongText.fold(query)
        queries.removeAll { SongText.fold($0) == key }
    }

    mutating func clear() { queries = [] }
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
        }
    }

    private func row(_ query: String) -> some View {
        HStack(spacing: 0) {
            Button { search.repeatQuery(query) } label: {
                HStack(spacing: Metrics.gap) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(query).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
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

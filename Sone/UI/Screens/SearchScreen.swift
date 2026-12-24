import SwiftUI

/// Searches the imported tracks. Online sources will add their results here later.
struct SearchScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var query = ""

    var body: some View {
        let results = library.tracks(matching: query)

        ScreenScaffold(title: localization[.search]) {
            SearchField(text: $query)

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                EmptyStateView(
                    symbolName: "magnifyingglass",
                    title: localization[.searchIdleTitle],
                    text: localization[.searchIdleText]
                )
            } else if results.isEmpty {
                EmptyStateView(
                    symbolName: "questionmark.circle",
                    title: localization[.searchEmptyTitle],
                    text: localization[.searchEmptyText]
                )
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(results) { track in
                        TrackRow(track: track, queue: results)
                    }
                }
            }
        }
    }
}

/// Own field instead of `.searchable`: the system cancel button would ignore the in-app language.
private struct SearchField: View {
    @EnvironmentObject private var localization: LocalizationManager
    @FocusState private var isFocused: Bool

    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(localization[.searchPrompt], text: $text)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(localization[.clearSearch])
            }
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, text.isEmpty ? Metrics.margin : 0)
        .frame(minHeight: 48)
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
        .glassSurface(in: Capsule())
    }
}

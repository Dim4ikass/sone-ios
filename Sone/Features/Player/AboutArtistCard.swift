import SwiftUI

/// Who plays: photo and fans from Deezer, the beginning of the article in Wikipedia, and the button to follow. A tap on
/// the card unfolds the text, photo and name lead to the page of the artist.
struct AboutArtistCard: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let name: String

    @State private var portrait: (name: String, artist: DeezerArtist)?
    @State private var article: (request: Request, text: ArtistProfiles.Text)?
    @State private var isExpanded = false
    @State private var userToggles = 0
    /// How much room the text needs folded and as a whole.
    @State private var foldedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private struct Request: Equatable {
        let name: String
        let language: AppLanguage
    }

    private static let photoSize: CGFloat = 92

    private var request: Request { Request(name: name, language: localization.language) }
    private var artist: DeezerArtist? { portrait?.name == name ? portrait?.artist : nil }
    private var answer: ArtistProfiles.Text? { article?.request == request ? article?.text : nil }
    private var title: String { artist?.name ?? name }
    private var saved: Subscription? {
        let key = Credits.key(name)
        return recommendations.subscriptions.first { $0.key == key }
    }

    /// Short texts fit into the card anyway.
    private var isFoldable: Bool {
        if case .biography? = answer { return fullHeight > foldedHeight + 1 }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HStack {
                Text(localization[.aboutArtist])
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if isFoldable {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
            }
            header
            text
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Metrics.margin)
        .glassPanel()
        .contentShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
        // The buttons in the card come first.
        .onTapGesture(perform: toggleText)
        .sensoryFeedback(.selection, trigger: userToggles)
        .task(id: name) {
            guard portrait?.name != name else { return }
            await audio?.waitForSkips()
            guard !Task.isCancelled else { return }
            let found = try? await ArtistProfiles.shared.artist(named: name, id: saved?.deezerID)
            if !Task.isCancelled, let found { portrait = (name, found) }
        }
        .task(id: request) {
            let key = request
            guard article?.request != key || article?.text == .failed else { return }
            isExpanded = false
            foldedHeight = 0
            fullHeight = 0
            await audio?.waitForSkips()
            guard !Task.isCancelled else { return }
            let result = await ArtistProfiles.shared.biography(of: key.name, language: key.language.rawValue)
            if !Task.isCancelled { article = (key, result) }
        }
    }

    // MARK: - Parts

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.margin) {
                photo
                VStack(alignment: .leading, spacing: 8) {
                    artistButton
                    followButton.fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                photo
                artistButton
                followButton
            }
        }
    }

    private var photo: some View {
        Button(action: openArtist) {
            Group {
                if let image = artist?.cover ?? saved?.portraitURL {
                    CoverView(track: .picture(image, seed: name), cornerRadius: Self.photoSize / 2, size: .card,
                              portraitName: name)
                } else {
                    ArtistMonogram(name: name)
                }
            }
            .frame(width: Self.photoSize, height: Self.photoSize)
        }
        .buttonStyle(.pressable)
        .accessibilityHidden(true)
    }

    private var artistButton: some View {
        Button(action: openArtist) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).accessibilityHidden(true)
                }
                if let fans = artist?.fans, fans > 0 {
                    Text(String(format: localization[.artistFans], localization.compact(fans)))
                        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityHint(localization[.goToArtist])
    }

    private var followButton: some View {
        let id = artist?.id ?? saved?.deezerID
        let isFollowed = recommendations.isFollowed(title, id: id)
        return AccentButton(
            title: localization[isFollowed ? .following : .follow],
            symbolName: isFollowed ? "checkmark" : "plus"
        ) {
            Task { await recommendations.toggleSubscription(title, id: id, cover: artist?.cover ?? saved?.portraitURL) }
        }
        .accessibilityHint(localization[isFollowed ? .unfollowHint : .followHint])
    }

    @ViewBuilder
    private var text: some View {
        switch answer {
        case nil:
            ArtistBioPlaceholder()
        case .biography(let biography)?:
            self.biography(biography)
        case .missing?:
            note(.bioMissing)
        case .failed?:
            note(.bioFailed)
        }
    }

    private func biography(_ biography: Biography) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FoldingText(
                text: biography.text, isExpanded: isExpanded, foldedHeight: $foldedHeight, fullHeight: $fullHeight
            )
            ArtistBioActions(source: biography.page, expanded: isExpanded, showsToggle: isFoldable, toggle: toggleText)
        }
    }

    private func note(_ key: L10nKey) -> some View {
        Text(localization[key])
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func toggleText() {
        guard isFoldable else { return }
        userToggles += 1
        withAnimation(reduceMotion ? nil : Motion.smooth) { isExpanded.toggle() }
    }

    private func openArtist() {
        router.open(.artist(ArtistLink(name: title, deezerID: artist?.id ?? saved?.deezerID)))
    }
}

/// Unfolds like a curtain: the lines stay where they are, only the edge below them moves. A change of `lineLimit`
/// would replace the whole text at once.
private struct FoldingText: View {
    let text: String
    let isExpanded: Bool
    @Binding var foldedHeight: CGFloat
    @Binding var fullHeight: CGFloat

    private static let foldedLines = 4
    /// Until the text has been measured, so that the page does not jump.
    @ScaledMetric(relativeTo: .body) private var expectedHeight: CGFloat = 84

    init(text: String, isExpanded: Bool, foldedHeight: Binding<CGFloat>, fullHeight: Binding<CGFloat>) {
        self.text = text
        self.isExpanded = isExpanded
        self._foldedHeight = foldedHeight
        self._fullHeight = fullHeight
    }

    var body: some View {
        let isFolded = !isExpanded && fullHeight > foldedHeight + 1
        words(lines: nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
            .frame(height: isExpanded ? fullHeight : (foldedHeight > 0 ? foldedHeight : expectedHeight), alignment: .top)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, .black.opacity(isFolded ? 0.15 : 1)], startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: 22)
                }
            }
            .background(alignment: .top) {
                words(lines: Self.foldedLines)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foldedHeight = $0 }
                    .opacity(0)
                    .accessibilityHidden(true)
            }
    }

    private func words(lines: Int?) -> some View {
        Text(text)
            .font(.subheadline)
            .lineSpacing(3)
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension LocalizationManager {
    /// "1.2M" / "1,2 млн".
    func compact(_ number: Int64) -> String {
        number.formatted(.number.notation(.compactName).locale(locale))
    }
}

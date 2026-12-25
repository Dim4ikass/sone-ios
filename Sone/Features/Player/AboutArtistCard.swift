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

    /// Nil while it is on its way.
    @State private var profile: ArtistProfile?
    @State private var isExpanded = false
    /// How much room the text needs folded and as a whole.
    @State private var foldedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private struct Request: Equatable {
        let name: String
        let language: AppLanguage
    }

    private static let photoSize: CGFloat = 92

    private var title: String { profile?.artist?.name ?? name }

    /// Short texts fit into the card anyway.
    private var isFoldable: Bool {
        if case .biography? = profile?.text { return fullHeight > foldedHeight + 1 }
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
        .animation(Motion.smooth, value: profile)
        .sensoryFeedback(.selection, trigger: isExpanded)
        .task(id: Request(name: name, language: localization.language)) {
            profile = nil
            isExpanded = false
            await audio?.waitForSkips()
            guard !Task.isCancelled else { return }
            let found = await ArtistProfiles.shared.profile(of: name, language: localization.language.rawValue)
            if !Task.isCancelled { profile = found }
        }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: Metrics.margin) {
            Button(action: openArtist) {
                CoverView(track: .picture(profile?.artist?.photo, seed: name), cornerRadius: Self.photoSize / 2, size: .covering(Self.photoSize))
                    .frame(width: Self.photoSize, height: Self.photoSize)
            }
            .buttonStyle(.pressable)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                Button(action: openArtist) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.title3.weight(.bold)).lineLimit(2)
                        if let fans = profile?.artist?.fans, fans > 0 {
                            Text(String(format: localization[.artistFans], localization.compact(fans)))
                                .font(.footnote)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
                followButton
            }
            Spacer(minLength: 0)
        }
    }

    private var followButton: some View {
        let id = profile?.artist?.id
        let isFollowed = recommendations.isFollowed(title, id: id)
        return AccentButton(
            title: localization[isFollowed ? .following : .follow],
            symbolName: isFollowed ? "checkmark" : "plus"
        ) {
            Task { await recommendations.toggleSubscription(title, id: id, cover: profile?.artist?.cover) }
        }
        .accessibilityHint(localization[isFollowed ? .unfollowHint : .followHint])
    }

    @ViewBuilder
    private var text: some View {
        switch profile?.text {
        case nil:
            // As tall as a folded text, so that the page does not jump.
            VStack(alignment: .leading, spacing: 9) {
                ForEach(0..<4, id: \.self) { line in
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                        .frame(maxWidth: line == 3 ? 160 : .infinity)
                        .frame(height: 10)
                }
            }
            .padding(.vertical, 4)
            .accessibilityHidden(true)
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
            HStack(spacing: Metrics.gap) {
                if isFoldable {
                    Button(action: toggleText) {
                        Text(localization[isExpanded ? .showLess : .showMore])
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.tint)
                            .frame(minHeight: Metrics.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                }
                Spacer(minLength: 0)
                if let page = biography.page {
                    Link(destination: page) {
                        Text(verbatim: "Wikipedia · CC BY-SA")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(minHeight: Metrics.touchTarget)
                    }
                }
            }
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
        withAnimation(reduceMotion ? nil : Motion.smooth) { isExpanded.toggle() }
    }

    private func openArtist() {
        router.open(.artist(ArtistLink(name: title, deezerID: profile?.artist?.id)))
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
    private static let expectedHeight: CGFloat = 84

    var body: some View {
        let isFolded = !isExpanded && fullHeight > foldedHeight + 1
        words(lines: nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
            .frame(height: isExpanded ? fullHeight : (foldedHeight > 0 ? foldedHeight : Self.expectedHeight), alignment: .top)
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

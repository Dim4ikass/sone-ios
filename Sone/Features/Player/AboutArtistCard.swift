import SwiftUI

/// Who plays: photo and fans from Deezer, the beginning of the article in Wikipedia, and the button to follow.
struct AboutArtistCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter

    let name: String

    /// Nil while it is on its way.
    @State private var profile: ArtistProfile?
    @State private var isExpanded = false

    private struct Request: Equatable {
        let name: String
        let language: AppLanguage
    }

    /// Shorter texts fit into the card anyway.
    private static let shortText = 180
    private static let photoSize: CGFloat = 92

    private var title: String { profile?.artist?.name ?? name }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            Text(localization[.aboutArtist])
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            header
            text
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Metrics.margin)
        .glassPanel()
        .animation(Motion.smooth, value: profile)
        .animation(Motion.smooth, value: isExpanded)
        .task(id: Request(name: name, language: localization.language)) {
            profile = nil
            isExpanded = false
            let found = await ArtistProfiles.shared.profile(of: name, language: localization.language.rawValue)
            if !Task.isCancelled { profile = found }
        }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: Metrics.margin) {
            Button(action: openArtist) {
                CoverView(track: .picture(profile?.artist?.photo, seed: name), cornerRadius: Self.photoSize / 2)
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
            Text(biography.text)
                .font(.subheadline)
                .lineSpacing(3)
                .lineLimit(isExpanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Metrics.gap) {
                if biography.text.count > Self.shortText {
                    Button { isExpanded.toggle() } label: {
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

    private func openArtist() {
        router.open(.artist(ArtistLink(name: title, deezerID: profile?.artist?.id)))
    }
}

private extension LocalizationManager {
    /// "1.2M" / "1,2 млн".
    func compact(_ number: Int64) -> String {
        number.formatted(.number.notation(.compactName).locale(locale))
    }
}

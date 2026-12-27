import SwiftUI

/// Keep the track cover visible until both the catalog lookup and image decode succeed.
struct MixPortrait: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    let track: Track
    @State private var portrait: Track?
    @State private var loadedFor: String?

    var body: some View {
        let name = track.artist.flatMap(Credits.primary) ?? ""
        let key = Credits.key(name)
        let known = recommendations.subscriptions.first { $0.key == key }?.cover
        let identity = [key, known ?? "", track.site?.rawValue ?? ""].joined(separator: "\n")
        CoverView(track: loadedFor == identity ? portrait ?? track : track, cornerRadius: 0, size: .card)
            .task(id: identity) {
                guard !key.isEmpty else { return }
                let address: String?
                if let known {
                    address = known
                } else {
                    // Never submit local file tags to a catalog search.
                    guard track.site == .deezer else { return }
                    try? await Task.sleep(for: .milliseconds(200))
                    guard !Task.isCancelled else { return }
                    address = await MixPortraitLookup.shared.photo(name, key: key)
                }
                guard let address, !Task.isCancelled else { return }
                let image = Track.picture(address, seed: key)
                guard await image.loadArtwork(.card) != nil, !Task.isCancelled else { return }
                portrait = image
                loadedFor = identity
            }
    }
}

private actor MixPortraitLookup {
    static let shared = MixPortraitLookup()
    private var photos: [String: String] = [:]
    private var pending: [String: Task<String?, Never>] = [:]
    private var missed: [String: Date] = [:]

    func photo(_ name: String, key: String) async -> String? {
        if let photo = photos[key] { return photo }
        if let date = missed[key], Date().timeIntervalSince(date) < 300 { return nil }
        if let task = pending[key] { return await task.value }
        let task = Task<String?, Never> {
            try? await Deezer.artist(name, id: nil)?.cover
        }
        pending[key] = task
        let result = await task.value
        pending[key] = nil
        if photos.count + missed.count >= 128 { photos.removeAll(); missed.removeAll() }
        photos[key] = result
        missed[key] = result == nil ? Date() : nil
        return result
    }
}

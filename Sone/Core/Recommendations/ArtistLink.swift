/// Leads to the page of an artist. The number is known when the link comes from Deezer.
struct ArtistLink: Hashable {
    let name: String
    var deezerID: Int64? = nil
}

import Foundation

/// Knows the file that holds the liked songs of a Spotify account. Exportify calls it like Spotify does, in the language
/// of the account, and writes "_" for every space.
enum LikedSongs {
    private static let names: Set<String> = [
        "liked songs", "saved tracks", "favorites", "my music",
        "lieblingssongs", "favoriten",
        "любимые треки", "любимые"
    ]

    /// - Parameter path: Name of a file, with or without its folders and the extension.
    static func isName(_ path: String) -> Bool {
        var name = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        // macOS takes letters such as "й" and "ü" apart.
        name = name.precomposedStringWithCanonicalMapping.lowercased()
        if name.hasSuffix(".csv") { name.removeLast(4) }
        // A browser adds "(1)" to the second download.
        name = name.replacingOccurrences(of: "\\s*\\([0-9]+\\)\\s*$", with: "", options: .regularExpression)
        let words = name.split { $0 == "_" || $0 == "-" || $0.isWhitespace }
        return names.contains(words.joined(separator: " "))
    }
}

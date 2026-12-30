import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// SAX reader for Apple Music and iTunes exports. An item can precede its track in the file.
/// Do not dereference the embedded locations, download a DTD or retain artwork/data blocks.
final class AppleMusicXML: NSObject, XMLParserDelegate {
    private enum Area {
        case plist, library, tracks, track, playlists, playlist, items, item, key, field, skip
    }

    private static let fields: Set<String> = [
        "Track ID", "Name", "Artist", "Total Time", "Podcast", "Has Video", "Loved", "Favorite",
        "Playlist Persistent ID", "Master", "Folder", "Distinguished Kind"
    ]

    private var stack: [Area] = []
    private var key = ""
    private var text = ""
    private var collection = AppleCollection()
    private var fields: [String: Any] = [:]
    private var ids: [Int] = []
    private var hasItems = false
    private var hasTracks = false
    private var records = 0
    private var invalid = false

    func read(_ stream: InputStream) throws -> MusicTransfer {
        let parser = XMLParser(stream: stream)
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        let parsed = parser.parse()
        try Task.checkCancellation()
        guard parsed, parser.parserError == nil, !invalid, hasTracks, stack.isEmpty else { throw PlaylistImportFailure.file }
        return try collection.transfer()
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
    ) {
        guard stack.count < 24, !Task.isCancelled else { return reject(parser) }
        let area: Area
        switch (stack.last, elementName) {
        case (nil, "plist"): area = .plist
        case (.plist?, "dict"): area = .library
        case (.library?, "dict") where key == "Tracks":
            hasTracks = true
            area = .tracks
        case (.library?, "array") where key == "Playlists": area = .playlists
        case (.tracks?, "dict"):
            fields.removeAll(keepingCapacity: true)
            area = .track
        case (.playlists?, "dict"):
            fields.removeAll(keepingCapacity: true)
            hasItems = false
            ids = []
            area = .playlist
        case (.playlist?, "array") where key == "Playlist Items":
            hasItems = true
            area = .items
        case (.items?, "dict"): area = .item
        case (.library?, "key"), (.playlist?, "key"), (.track?, "key"), (.item?, "key"):
            area = .key
        case (.track?, _), (.playlist?, _), (.item?, _):
            area = Self.fields.contains(key) ? .field : .skip
        default: area = .skip
        }
        if area == .track || area == .item || area == .playlist {
            records += 1
            guard records <= 750_000 else { return reject(parser) }
        }
        if area != .field { key = "" }
        text = ""
        stack.append(area)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard stack.last == .key || stack.last == .field else { return }
        guard text.utf8.count + string.utf8.count <= 16_384 else { return reject(parser) }
        text.append(string)
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard stack.last == .field || stack.last == .key else { return }
        guard CDATABlock.count <= 16_384, let value = String(data: CDATABlock, encoding: .utf8) else {
            return reject(parser)
        }
        self.parser(parser, foundCharacters: value)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard let area = stack.popLast() else { return reject(parser) }
        switch area {
        case .key: key = text
        case .field:
            if stack.last == .item {
                if key == "Track ID", let id = Int(text) { ids.append(id) }
            } else {
                switch elementName {
                case "string": fields[key] = text
                case "integer": fields[key] = Int(text)
                case "true", "false": fields[key] = elementName == "true"
                default: break
                }
            }
            key = ""
        case .track: collection.addTrack(fields)
        case .playlist:
            if hasItems { collection.addList(fields, ids: ids) }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        reject(parser)
    }

    func parser(
        _ parser: XMLParser, foundExternalEntityDeclarationWithName name: String, publicID: String?, systemID: String?
    ) {
        reject(parser)
    }

    private func reject(_ parser: XMLParser) {
        invalid = true
        parser.abortParsing()
    }
}

import Compression
import Foundation

/// Reads the ZIP that "Export All" of Exportify makes: one CSV for every playlist of a Spotify account and one for the
/// liked songs. Only what such an archive needs: files that are stored or packed with Deflate, no ZIP64, no passwords.
enum ExportifyZipReader {
    struct List: Equatable {
        /// Name of the file without its extension. The playlist keeps it as its key.
        let name: String
        let csv: Data

        /// "Liked Songs.csv" and "liked_songs.csv" belong to the favorites.
        var isLiked: Bool { title.lowercased() == "liked songs" }

        /// Exportify writes "_" for every space.
        var title: String {
            let words = name.split { $0 == "_" || $0.isWhitespace }
            return words.isEmpty ? name : words.joined(separator: " ")
        }
    }

    enum Failure: Error {
        case tooLarge, damaged, unsupported
    }

    static let sizeLimit = 64 * 1024 * 1024
    /// A small archive can unpack to any size.
    private static let unpackedLimit = 256 * 1024 * 1024

    /// The CSV files of the archive in its own order.
    static func lists(_ archive: Data) throws -> [List] {
        guard archive.count <= sizeLimit else { throw Failure.tooLarge }
        let bytes = Bytes([UInt8](archive))
        var unpacked = 0
        return try entries(bytes).compactMap { entry in
            guard let name = listName(entry.path) else { return nil }
            unpacked += entry.size
            guard entry.size <= ExportifyCSV.sizeLimit, unpacked <= unpackedLimit else { throw Failure.tooLarge }
            return List(name: name, csv: try content(of: entry, in: bytes))
        }
    }

    /// Nil for folders, hidden files, other types, and what macOS adds to an archive.
    private static func listName(_ path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard let file = parts.last, file.lowercased().hasSuffix(".csv"), file.count > 4,
              !parts.contains("__MACOSX"), !parts.contains(where: { $0.hasPrefix(".") }) else { return nil }
        return String(file.dropLast(4)).precomposedStringWithCanonicalMapping
    }

    // MARK: - Format

    /// Numbers are little-endian. A read behind the end throws instead of crashing.
    private struct Bytes {
        let all: [UInt8]

        init(_ all: [UInt8]) { self.all = all }

        func slice(_ start: Int, _ count: Int) throws -> ArraySlice<UInt8> {
            guard start >= 0, count >= 0, start <= all.count, count <= all.count - start else { throw Failure.damaged }
            return all[start..<start + count]
        }

        func short(_ start: Int) throws -> Int {
            try slice(start, 2).reversed().reduce(0) { $0 << 8 | Int($1) }
        }

        func long(_ start: Int) throws -> Int {
            try slice(start, 4).reversed().reduce(0) { $0 << 8 | Int($1) }
        }
    }

    private struct Entry {
        let path: String
        let flags: Int
        let method: Int
        let checksum: Int
        let packedSize: Int
        let size: Int
        /// Place of the local header.
        let offset: Int
    }

    /// The table of contents. The sizes in front of the files may be missing, those in the table never are.
    private static func entries(_ bytes: Bytes) throws -> [Entry] {
        let end = try endRecord(bytes)
        let count = try bytes.short(end + 10)
        let size = try bytes.long(end + 12)
        let start = try bytes.long(end + 16)
        guard count != 0xFFFF, size != 0xFFFF_FFFF, start != 0xFFFF_FFFF else { throw Failure.unsupported }
        // Something may have been put in front of the archive, then all places are moved by the same distance.
        let shift = end - size - start
        guard shift >= 0 else { throw Failure.damaged }

        var place = start + shift
        return try (0..<count).map { _ in
            guard try bytes.long(place) == 0x0201_4B50 else { throw Failure.damaged }
            let nameLength = try bytes.short(place + 28)
            let name = try bytes.slice(place + 46, nameLength)
            let entry = Entry(
                path: String(bytes: name, encoding: .utf8) ?? String(decoding: name, as: UTF8.self),
                flags: try bytes.short(place + 8),
                method: try bytes.short(place + 10),
                checksum: try bytes.long(place + 16),
                packedSize: try bytes.long(place + 20),
                size: try bytes.long(place + 24),
                offset: try bytes.long(place + 42) + shift
            )
            place += 46 + nameLength + (try bytes.short(place + 30)) + (try bytes.short(place + 32))
            return entry
        }
    }

    /// The end record is the last thing in the file, only a comment of up to 65535 bytes may follow.
    private static func endRecord(_ bytes: Bytes) throws -> Int {
        let last = bytes.all.count - 22
        guard last >= 0 else { throw Failure.damaged }
        for place in stride(from: last, through: max(0, last - 0xFFFF), by: -1)
        where bytes.all[place] == 0x50 {
            if try bytes.long(place) == 0x0605_4B50, try bytes.short(place + 20) <= last - place { return place }
        }
        throw Failure.damaged
    }

    private static func content(of entry: Entry, in bytes: Bytes) throws -> Data {
        guard entry.flags & 1 == 0 else { throw Failure.unsupported }
        guard try bytes.long(entry.offset) == 0x0403_4B50 else { throw Failure.damaged }
        // The extra field here often has another length than the one in the table.
        let start = entry.offset + 30 + (try bytes.short(entry.offset + 26)) + (try bytes.short(entry.offset + 28))
        let packed = try bytes.slice(start, entry.packedSize)

        let content: Data
        switch entry.method {
        case 0: content = Data(packed)
        case 8: content = try inflate(packed, size: entry.size)
        default: throw Failure.unsupported
        }
        guard content.count == entry.size, checksum(content) == entry.checksum else { throw Failure.damaged }
        return content
    }

    /// `COMPRESSION_ZLIB` stands for Deflate without the header of zlib, exactly what a ZIP contains.
    private static func inflate(_ packed: ArraySlice<UInt8>, size: Int) throws -> Data {
        guard size > 0 else { return Data() }
        let content = [UInt8](unsafeUninitializedCapacity: size) { target, count in
            count = packed.withUnsafeBufferPointer { source in
                guard let input = source.baseAddress, let output = target.baseAddress else { return 0 }
                return compression_decode_buffer(output, size, input, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        return Data(content)
    }

    /// CRC-32 as ZIP uses it.
    private static func checksum(_ data: Data) -> Int {
        Int(~data.reduce(~UInt32(0)) { crc, byte in crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) })
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    }
}

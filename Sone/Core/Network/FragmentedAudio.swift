import Foundation

/// Turns fragmented MP4 into ordinary M4A.
///
/// YouTube and SoundCloud send audio as fragmented MP4: every ten seconds have a table of their own
/// (`moof`), and the file does not tell its length at the start. Core Audio wants one table for the
/// whole track. This builds such a table and puts it in front. The audio itself stays as it is, all
/// loaded bytes simply become the content of one `mdat` box.
struct FragmentedAudio {
    struct Fragment {
        /// Position of the samples in the loaded bytes.
        var offset: Int64
        var sizes: [UInt32]
        var durations: [UInt32]
    }

    /// Bytes at the start of a fragment that are enough for its table in nearly every case.
    static let headLength: Int64 = 4096

    let header: Data
    let duration: TimeInterval

    /// - Parameters:
    ///   - initialization: Starts with `ftyp` and contains the whole `moov`.
    ///   - mediaSize: Number of bytes that follow the header.
    init(initialization: Data, fragments: [Fragment], mediaSize: Int64) throws {
        let source = [UInt8](initialization)
        guard
            let moov = Box.find("moov", in: source), let mvhd = moov.child("mvhd"),
            let trak = moov.child("trak"), let tkhd = trak.child("tkhd"), let mdia = trak.child("mdia"),
            let mdhd = mdia.child("mdhd"), let hdlr = mdia.child("hdlr"), let minf = mdia.child("minf"),
            let smhd = minf.child("smhd"), let dinf = minf.child("dinf"), let stbl = minf.child("stbl"),
            let stsd = stbl.child("stsd"),
            // Protected audio has "enca" here.
            stsd.payload.count > 16, stsd.payload[12..<16].elementsEqual("mp4a".utf8),
            let movieScale = Self.timescale(mvhd), let mediaScale = Self.timescale(mdhd),
            !fragments.isEmpty, mediaSize < RemoteAudio.sizeLimit
        else { throw OnlineFailure.unexpected }

        let length = fragments.reduce(UInt64(0)) { $0 + $1.durations.reduce(UInt64(0)) { $0 + UInt64($1) } }
        // The encoder starts with silence. Without skipping it there is a gap between two tracks.
        let skipped = trak.child("edts")?.child("elst").flatMap(Self.skippedStart) ?? 0
        guard length > UInt64(skipped) else { throw OnlineFailure.unexpected }
        duration = Double(length - UInt64(skipped)) / Double(mediaScale)
        let movieLength = UInt64(duration * Double(movieScale))

        func header(base: Int64) -> [UInt8] {
            var track = Box.make("tkhd", Self.setDuration(movieLength, in: Self.enabled(tkhd.payload), at: (20, 28)))
            if skipped > 0 {
                let entry = [0, 1, UInt32(clamping: movieLength), skipped, 0x10000].flatMap(Self.bytes)
                track += Box.make("edts", Box.make("elst", entry))
            }
            let table = stsd.whole + Self.table(fragments, base: base)
            let info = smhd.whole + dinf.whole + Box.make("stbl", table)
            let media = Box.make("mdhd", Self.setDuration(length, in: mdhd.payload, at: (16, 24))) + hdlr.whole
                + Box.make("minf", info)
            track += Box.make("mdia", media)
            let movie = Box.make("mvhd", Self.setDuration(movieLength, in: mvhd.payload, at: (16, 24)))
                + Box.make("trak", track)
            let type = Box.make("ftyp", Array("M4A ".utf8) + Self.bytes(0) + Array("M4A mp42isom".utf8))
            return type + Box.make("moov", movie) + Self.bytes(UInt32(mediaSize + 8)) + Array("mdat".utf8)
        }
        // The size of the header does not depend on the positions in it.
        self.header = Data(header(base: Int64(header(base: 0).count)))
    }

    // MARK: - Reading

    /// Default duration, size of a sample.
    static func defaults(_ initialization: Data) -> (duration: UInt32, size: UInt32) {
        let trex = Box.find("moov", in: [UInt8](initialization))?.child("mvex")?.child("trex")
        return (trex.flatMap { read($0.payload, 12) } ?? 0, trex.flatMap { read($0.payload, 16) } ?? 0)
    }

    /// Reads the table of one fragment.
    /// - Parameters:
    ///   - head: Bytes from the start of the fragment, or of the boxes in front of it.
    ///   - start: Position of `head` in the loaded bytes.
    ///   - needed: Set when `head` is too short, to the length that is enough.
    static func fragment(
        _ head: Data,
        at start: Int64,
        defaults: (duration: UInt32, size: UInt32),
        needed: inout Int64?
    ) throws -> Fragment? {
        let source = [UInt8](head)
        var position = 0
        while let size = read(source, position).map(Int.init), size >= 8, position + 8 <= source.count {
            guard source[position + 4..<position + 8].elementsEqual("moof".utf8) else {
                position += size
                if position + 8 > source.count { needed = Int64(position) + headLength }
                continue
            }
            guard position + size <= source.count else {
                needed = Int64(position + size)
                return nil
            }
            let moof = Box(type: "moof", whole: Array(source[position..<position + size]))
            guard let traf = moof.child("traf") else { throw OnlineFailure.unexpected }
            return try samples(traf, moof: start + Int64(position), defaults: defaults)
        }
        if needed == nil { throw OnlineFailure.unexpected }
        return nil
    }

    private static func samples(
        _ traf: Box,
        moof: Int64,
        defaults: (duration: UInt32, size: UInt32)
    ) throws -> Fragment {
        guard let tfhd = traf.child("tfhd")?.payload, let flags = read(tfhd, 0) else { throw OnlineFailure.unexpected }
        var reader = Reader(bytes: tfhd, position: 8)
        var base = moof
        if flags & 0x1 != 0 { base = Int64(try reader.next()) << 32 | Int64(try reader.next()) }
        if flags & 0x2 != 0 { _ = try reader.next() }
        let duration = flags & 0x8 != 0 ? try reader.next() : defaults.duration
        let size = flags & 0x10 != 0 ? try reader.next() : defaults.size

        // One run is the rule. Several are fine as long as they follow each other.
        var result = Fragment(offset: 0, sizes: [], durations: [])
        for run in traf.children where run.type == "trun" {
            var reader = Reader(bytes: run.payload, position: 0)
            let flags = try reader.next()
            let count = try reader.next()
            guard flags & 0x1 != 0 || !result.sizes.isEmpty, count <= 100_000 else { throw OnlineFailure.unexpected }
            if flags & 0x1 != 0 {
                let offset = base + Int64(Int32(bitPattern: try reader.next()))
                let expected = result.offset + result.sizes.reduce(Int64(0)) { $0 + Int64($1) }
                guard result.sizes.isEmpty || offset == expected else { throw OnlineFailure.unexpected }
                if result.sizes.isEmpty { result.offset = offset }
            }
            if flags & 0x4 != 0 { _ = try reader.next() }
            for _ in 0..<count {
                result.durations.append(flags & 0x100 != 0 ? try reader.next() : duration)
                result.sizes.append(flags & 0x200 != 0 ? try reader.next() : size)
                if flags & 0x400 != 0 { _ = try reader.next() }
                if flags & 0x800 != 0 { _ = try reader.next() }
            }
        }
        guard !result.sizes.isEmpty else { throw OnlineFailure.unexpected }
        return result
    }

    /// Positions of the fragments from a `sidx` box that ends at `end`.
    static func index(_ sidx: Data, end: Int64) throws -> [Range<Int64>] {
        let source = [UInt8](sidx)
        guard let box = Box.find("sidx", in: source), let version = box.payload.first else {
            throw OnlineFailure.unexpected
        }
        var reader = Reader(bytes: box.payload, position: 12)
        if version == 0 {
            _ = try reader.next()
            var start = end + Int64(try reader.next())
            return try ranges(&reader, from: &start)
        }
        _ = try reader.next(); _ = try reader.next()
        var start = end + (Int64(try reader.next()) << 32 | Int64(try reader.next()))
        return try ranges(&reader, from: &start)
    }

    private static func ranges(_ reader: inout Reader, from start: inout Int64) throws -> [Range<Int64>] {
        let count = try reader.next() & 0xFFFF
        var result: [Range<Int64>] = []
        for _ in 0..<count {
            let size = try reader.next()
            _ = try reader.next(); _ = try reader.next()
            // The highest bit marks an index of indexes, which these sites do not use.
            guard size & 0x8000_0000 == 0, size > 8 else { throw OnlineFailure.unexpected }
            result.append(start..<start + Int64(size))
            start += Int64(size)
        }
        return result
    }

    // MARK: - Writing

    private static func table(_ fragments: [Fragment], base: Int64) -> [UInt8] {
        var times: [(count: UInt32, value: UInt32)] = []
        var chunks: [(first: UInt32, samples: UInt32)] = []
        var sizes: [UInt8] = []
        var offsets: [UInt8] = []
        var total: UInt32 = 0
        for (index, fragment) in fragments.enumerated() {
            for value in fragment.durations {
                if times.last?.value == value { times[times.count - 1].count += 1 } else { times.append((1, value)) }
            }
            let count = UInt32(fragment.sizes.count)
            if chunks.last?.samples != count { chunks.append((UInt32(index + 1), count)) }
            total += count
            sizes += fragment.sizes.flatMap(bytes)
            offsets += bytes(UInt32(clamping: fragment.offset + base))
        }
        let stts = bytes(0) + bytes(UInt32(times.count)) + times.flatMap { bytes($0.count) + bytes($0.value) }
        let stsc = bytes(0) + bytes(UInt32(chunks.count)) + chunks.flatMap { bytes($0.first) + bytes($0.samples) + bytes(1) }
        return Box.make("stts", stts) + Box.make("stsc", stsc)
            + Box.make("stsz", bytes(0) + bytes(0) + bytes(total) + sizes)
            + Box.make("stco", bytes(0) + bytes(UInt32(fragments.count)) + offsets)
    }

    /// `mvhd` and `mdhd` begin alike. Version 1 has 64-bit dates.
    private static func timescale(_ box: Box) -> UInt32? {
        read(box.payload, box.payload.first == 1 ? 20 : 12).flatMap { $0 > 0 ? $0 : nil }
    }

    private static func setDuration(_ value: UInt64, in payload: [UInt8], at place: (Int, Int)) -> [UInt8] {
        var payload = payload
        let isLong = payload.first == 1
        let start = isLong ? place.1 : place.0
        let field = isLong ? bytes(UInt32(value >> 32)) + bytes(UInt32(truncatingIfNeeded: value)) : bytes(UInt32(clamping: value))
        guard payload.count >= start + field.count else { return payload }
        payload.replaceSubrange(start..<start + field.count, with: field)
        return payload
    }

    /// Enabled, in the movie and in its preview.
    private static func enabled(_ payload: [UInt8]) -> [UInt8] {
        var payload = payload
        if payload.count > 3 { payload[3] |= 7 }
        return payload
    }

    private static func skippedStart(_ elst: Box) -> UInt32? {
        let isLong = elst.payload.first == 1
        guard read(elst.payload, 4) == 1 else { return nil }
        let start = isLong ? read(elst.payload, 20) : read(elst.payload, 12)
        // Longer than any encoder needs, or negative: no such mark.
        return start.flatMap { $0 < 10_000 ? $0 : nil }
    }

    fileprivate static func bytes(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }

    fileprivate static func read(_ bytes: [UInt8], _ position: Int) -> UInt32? {
        guard position >= 0, position + 4 <= bytes.count else { return nil }
        return bytes[position..<position + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }

    private struct Reader {
        let bytes: [UInt8]
        var position: Int

        mutating func next() throws -> UInt32 {
            guard let value = FragmentedAudio.read(bytes, position) else { throw OnlineFailure.unexpected }
            position += 4
            return value
        }
    }
}

/// One box of an MP4 file: size, type, content.
private struct Box {
    let type: String
    let whole: [UInt8]

    var payload: [UInt8] { Array(whole.dropFirst(8)) }
    var children: [Box] { Box.list(payload) }

    func child(_ type: String) -> Box? { children.first { $0.type == type } }

    static func find(_ type: String, in bytes: [UInt8]) -> Box? { list(bytes).first { $0.type == type } }

    static func make(_ type: String, _ payload: [UInt8]) -> [UInt8] {
        FragmentedAudio.bytes(UInt32(payload.count + 8)) + Array(type.utf8) + payload
    }

    /// Stops at the first box that is not complete.
    private static func list(_ bytes: [UInt8]) -> [Box] {
        var result: [Box] = []
        var position = 0
        while let size = FragmentedAudio.read(bytes, position).map(Int.init), size >= 8, position + size <= bytes.count {
            let type = String(decoding: bytes[position + 4..<position + 8], as: UTF8.self)
            result.append(Box(type: type, whole: Array(bytes[position..<position + size])))
            position += size
        }
        return result
    }
}

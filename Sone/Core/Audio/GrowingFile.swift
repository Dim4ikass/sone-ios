import Foundation

/// A file on disk that arrives in pieces. Readers wait until their bytes are there.
///
/// `@unchecked Sendable`: `condition` guards all mutable state.
final class GrowingFile: @unchecked Sendable {
    /// The first sound waits for one whole piece, so it is small: sixteen seconds of music.
    static let pieceSize: Int64 = 256 * 1024

    let url: URL
    let size: Int64

    private let descriptor: Int32
    private let condition = NSCondition()
    private var isPresent: [Bool]
    /// The piece that a reader is waiting for.
    private var wanted: Int?
    private var problem: Error?

    init(url: URL, size: Int64) throws {
        descriptor = open(url.path, O_RDWR | O_CREAT | O_TRUNC, 0o600)
        self.url = url
        self.size = size
        isPresent = Array(repeating: false, count: Int((size + Self.pieceSize - 1) / Self.pieceSize))
        guard descriptor >= 0, size > 0, ftruncate(descriptor, size) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    deinit {
        if descriptor >= 0 { close(descriptor) }
    }

    /// Why the missing pieces will not come.
    var failure: Error? { condition.withLock { problem } }

    func range(of piece: Int) -> Range<Int64> {
        let start = Int64(piece) * Self.pieceSize
        return start..<min(start + Self.pieceSize, size)
    }

    // MARK: - Reading

    /// Returns the number of bytes, 0 at the end of the file, or nil when the download has failed.
    /// Blocks the calling thread, so never call it on the main one.
    func read(at offset: Int64, count: Int, into target: UnsafeMutableRawPointer) -> Int? {
        let end = min(offset + Int64(count), size)
        guard offset >= 0, offset < end else { return 0 }
        guard waitForPieces(Int(offset / Self.pieceSize)...Int((end - 1) / Self.pieceSize)) else { return nil }

        let total = Int(end - offset)
        var done = 0
        while done < total {
            let bytes = pread(descriptor, target + done, total - done, offset + Int64(done))
            guard bytes > 0 else { return nil }
            done += bytes
        }
        return total
    }

    private func waitForPieces(_ pieces: ClosedRange<Int>) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        for piece in pieces {
            while !isPresent[piece] {
                guard problem == nil else { return false }
                wanted = piece
                condition.wait()
            }
        }
        return true
    }

    // MARK: - Writing

    /// The piece to load next: the one a reader needs and what follows it, then the gaps before it.
    /// Nil when the file is complete.
    func missingPiece() -> Int? {
        condition.lock()
        defer { condition.unlock() }
        let start = wanted ?? 0
        return isPresent.indices.first { $0 >= start && !isPresent[$0] } ?? isPresent.firstIndex(of: false)
    }

    func write(_ data: Data, piece: Int) throws {
        let place = range(of: piece)
        guard data.count == Int(place.upperBound - place.lowerBound) else { throw URLError(.cannotParseResponse) }
        try data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            var done = 0
            while done < bytes.count {
                let count = pwrite(descriptor, base + done, bytes.count - done, place.lowerBound + Int64(done))
                guard count > 0 else { throw CocoaError(.fileWriteUnknown) }
                done += count
            }
        }
        condition.lock()
        isPresent[piece] = true
        condition.broadcast()
        condition.unlock()
    }

    /// Wakes the readers, the missing pieces will not come.
    func fail(_ error: Error) {
        condition.lock()
        problem = error
        condition.broadcast()
        condition.unlock()
    }
}

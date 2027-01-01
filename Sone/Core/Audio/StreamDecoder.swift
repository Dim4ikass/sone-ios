import AudioToolbox
import AVFoundation

/// Decodes a file that is still loading and feeds a player node with it. Keep four seconds
/// of decoded sound in flight so 2x playback still has two seconds of scheduling headroom.
///
/// `@unchecked Sendable`: the Core Audio objects belong to `queue`, `lock` guards the rest.
final class StreamDecoder: @unchecked Sendable {
    struct Progress {
        /// Track position up to which the audio is decoded.
        var end: TimeInterval = 0
        /// Nothing follows after `end`.
        var isLast = false
        var hasFailed = false
    }

    private static let bufferLength: TimeInterval = 0.5
    private static let bufferCount = 8
    // Start with two buffers, then fill the remaining slots on the decoder queue.
    // Keep seek and recovery latency unchanged. Extra buffers never gate startup.
    static func initialBufferCount(at time: TimeInterval) -> Int { time == 0 ? 2 : 4 }

    let format: AVAudioFormat

    private let file: GrowingFile
    private let audioFile: AudioFileID
    private let reader: ExtAudioFileRef
    /// Reading blocks until the bytes have arrived, so it gets a thread of its own.
    private let queue = DispatchQueue(label: "sone.stream-decoder", qos: .userInitiated)
    private var primed: [AVAudioPCMBuffer] = []

    private let lock = NSLock()
    private var state = Progress()
    /// Work of an older run must not reach the node any more.
    private var run = 0

    var progress: Progress { lock.withLock { state } }

    /// Why the rest of the file will not come. Nil when the file is the problem.
    var failure: Error? { file.failure }

    /// Waits for the header of the file. Throws if Core Audio cannot read this kind of file piece by piece.
    static func open(_ file: GrowingFile) async throws -> StreamDecoder {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try StreamDecoder(file) })
            }
        }
    }

    private init(_ file: GrowingFile) throws {
        var openedFile: AudioFileID?
        let client = Unmanaged.passUnretained(file).toOpaque()
        guard AudioFileOpenWithCallbacks(client, readGrowingFile, nil, sizeOfGrowingFile, nil, 0, &openedFile) == noErr,
              let audioFile = openedFile
        else { throw PlaybackError.unreadableSource }

        var openedReader: ExtAudioFileRef?
        guard ExtAudioFileWrapAudioFileID(audioFile, false, &openedReader) == noErr, let reader = openedReader else {
            AudioFileClose(audioFile)
            throw PlaybackError.unreadableSource
        }

        var source = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard
            ExtAudioFileGetProperty(reader, kExtAudioFileProperty_FileDataFormat, &size, &source) == noErr,
            let format = AVAudioFormat(
                standardFormatWithSampleRate: source.mSampleRate,
                channels: source.mChannelsPerFrame
            ),
            ExtAudioFileSetProperty(
                reader,
                kExtAudioFileProperty_ClientDataFormat,
                size,
                format.streamDescription
            ) == noErr
        else {
            ExtAudioFileDispose(reader)
            AudioFileClose(audioFile)
            throw PlaybackError.unreadableSource
        }

        self.file = file
        self.audioFile = audioFile
        self.reader = reader
        self.format = format
    }

    deinit {
        ExtAudioFileDispose(reader)
        AudioFileClose(audioFile)
    }

    // MARK: - Control

    /// Decodes the first buffers from `time` on.
    @MainActor
    func prime(at time: TimeInterval) async throws {
        // Claim the run in transport order. A cancelled seek must never
        // supersede a later one while hopping to the decoder queue.
        try Task.checkCancellation()
        let run = beginRun()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                continuation.resume(with: Result { try self.fill(from: time, run: run) })
            }
        }
    }

    /// Hands over the primed buffers and keeps the node supplied. Call `prime` first.
    func start(on node: AVAudioPlayerNode) {
        let run = lock.withLock { self.run }
        // Does not wait: `prime` was the last work on the queue.
        queue.sync {
            for buffer in primed { schedule(buffer, on: node, run: run) }
            let reserve = Self.bufferCount - primed.count
            primed = []
            if reserve > 0 {
                queue.async { [weak self] in
                    for _ in 0..<reserve { self?.refill(node, run: run) }
                }
            }
        }
    }

    /// Call before the node stops.
    func halt() {
        _ = beginRun()
    }

    private func beginRun() -> Int {
        lock.withLock {
            run += 1
            return run
        }
    }

    // MARK: - Decoding, on `queue`

    private func fill(from time: TimeInterval, run: Int) throws {
        guard lock.withLock({ self.run == run }) else { throw CancellationError() }
        primed = []
        guard ExtAudioFileSeek(reader, Int64(time * format.sampleRate)) == noErr else {
            throw PlaybackError.unreadableSource
        }
        lock.withLock { state = Progress(end: time) }
        let target = Self.initialBufferCount(at: time)
        while primed.count < target, let buffer = try decode() {
            guard lock.withLock({ self.run == run }) else { throw CancellationError() }
            primed.append(buffer)
            append(buffer)
        }
        if primed.count < target { lock.withLock { state.isLast = true } }
    }

    private func refill(_ node: AVAudioPlayerNode, run: Int) {
        guard lock.withLock({ self.run == run && !state.isLast && !state.hasFailed }) else { return }
        let result = Result { try decode() }
        guard lock.withLock({ self.run == run }) else { return }
        switch result {
        case .success(.some(let buffer)):
            append(buffer)
            schedule(buffer, on: node, run: run)
        case .success(.none):
            lock.withLock { state.isLast = true }
        case .failure:
            lock.withLock { state.hasFailed = true }
        }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { state.end += Double(buffer.frameLength) / format.sampleRate }
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, on node: AVAudioPlayerNode, run: Int) {
        // Under the lock, so that nothing is added to a node that `halt` has already released.
        lock.withLock {
            guard self.run == run else { return }
            node.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataConsumed) { [weak self] _ in
                self?.queue.async { [weak self] in self?.refill(node, run: run) }
            }
        }
    }

    /// Nil at the end of the file.
    private func decode() throws -> AVAudioPCMBuffer? {
        var frames = AVAudioFrameCount(format.sampleRate * Self.bufferLength)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw PlaybackError.unreadableSource
        }
        // Tells the reader how much room there is.
        buffer.frameLength = frames
        guard ExtAudioFileRead(reader, &frames, buffer.mutableAudioBufferList) == noErr else {
            throw PlaybackError.unreadableSource
        }
        buffer.frameLength = frames
        return frames > 0 ? buffer : nil
    }
}

private func readGrowingFile(
    _ client: UnsafeMutableRawPointer,
    _ position: Int64,
    _ count: UInt32,
    _ target: UnsafeMutableRawPointer,
    _ actualCount: UnsafeMutablePointer<UInt32>
) -> OSStatus {
    let file = Unmanaged<GrowingFile>.fromOpaque(client).takeUnretainedValue()
    let bytes = file.read(at: position, count: Int(count), into: target)
    actualCount.pointee = UInt32(bytes ?? 0)
    switch bytes {
    case nil: return kAudioFileUnspecifiedError
    case 0?: return kAudioFileEndOfFileError
    default: return noErr
    }
}

private func sizeOfGrowingFile(_ client: UnsafeMutableRawPointer) -> Int64 {
    Unmanaged<GrowingFile>.fromOpaque(client).takeUnretainedValue().size
}

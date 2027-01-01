import XCTest
@testable import Sone

/// Exercise the actual main-actor transport before any file task can run.
/// The Windows session and media-controller stubs cannot construct an audio engine.
@MainActor
final class AudioSwitchTests: XCTestCase {
    private let tracks = (1...2).map { id in
        Track(id: "qa-\(id)", source: .file(URL(fileURLWithPath: "/qa-\(id).wav")),
              title: "Test \(id)", artist: nil, duration: Double(40 * id), coverName: nil)
    }

    private func restoredPlayer() -> AudioEngineManager {
        let engine = AudioEngineManager()
        var queue = PlaybackQueue()
        queue.start(tracks, at: 0)
        engine.restore(queue, at: 31)
        return engine
    }

    func testSkipContinuesAtFirstUncachedByte() {
        let chunk: Int64 = 256 * 1024
        let prefix = 2 * chunk
        for size in [prefix + 1, prefix + chunk, prefix + chunk + 1] {
            let layout = GrowingFile.Layout(size: size, cachedBytes: Int(prefix))
            XCTAssertEqual(layout.range(of: 0), 0..<prefix)
            XCTAssertEqual(layout.piece(at: prefix - 1), 0)
            XCTAssertEqual(layout.piece(at: prefix), 1)
            XCTAssertEqual(layout.range(of: 1).lowerBound, prefix)
            XCTAssertEqual(layout.range(of: layout.count - 1).upperBound, size)
        }
    }

    func testImmediateReversalDuringPrefetchAndPauseWhileSeeking() throws {
        let engine = restoredPlayer()
        defer {
            engine.loadTask?.cancel()
            engine.skipTask?.cancel()
        }
        engine.next = .loading
        engine.skipForward()
        let forward = try XCTUnwrap(engine.loadTask)
        XCTAssertEqual(engine.currentTrack, tracks[1])
        XCTAssertEqual(engine.currentTime, 0)
        XCTAssertEqual(engine.duration, 80)
        engine.skipToPrevious()
        XCTAssertTrue(forward.isCancelled)
        XCTAssertFalse(try XCTUnwrap(engine.loadTask).isCancelled)
        XCTAssertNotNil(engine.skipTask)
        XCTAssertEqual(engine.currentTrack, tracks[0])
        XCTAssertEqual(engine.duration, 40)
        XCTAssertEqual(engine.currentTime, 0)
        engine.pause()
        engine.seek(to: 19)
        XCTAssertEqual(engine.currentTime, 19)
        XCTAssertFalse(engine.isActive)
    }

    func testInterruptedSkipResumesAtTheLatestSeek() {
        let engine = restoredPlayer()
        defer { engine.loadTask?.cancel() }
        engine.skipForward()
        engine.handle(.interruptionBegan)
        engine.seek(to: 12)
        XCTAssertFalse(engine.isActive)
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertTrue(engine.isActive)
        XCTAssertEqual(engine.currentTrack, tracks[1])
        XCTAssertEqual(engine.currentTime, 12)
    }

    func testInterruptionCanOutlastPreparation() {
        let engine = restoredPlayer()
        defer { engine.loadTask?.cancel() }
        engine.resume()
        engine.handle(.interruptionBegan)
        // Simulate a reconnect that reached its pause point before the call ended.
        engine.loadTask?.cancel()
        engine.state = .paused
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertTrue(engine.isActive)
        XCTAssertEqual(engine.currentTime, 31)
    }

    func testPauseOrLostOutputOverridesInterruptedPreparation() {
        let engine = restoredPlayer()
        defer { engine.loadTask?.cancel() }
        engine.skipForward()
        engine.pause()
        engine.handle(.interruptionBegan)
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertFalse(engine.isActive)

        engine.resume()
        engine.handle(.interruptionBegan)
        engine.pause()
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertFalse(engine.isActive)

        engine.resume()
        engine.handle(.interruptionBegan)
        engine.handle(.outputLost)
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertFalse(engine.isActive)

        engine.resume()
        engine.handle(.interruptionBegan)
        engine.handle(.interruptionEnded(shouldResume: false))
        XCTAssertFalse(engine.isActive)
    }

    func testInterruptionCannotChangeAReplacementTrackOrRestartAStoppedQueue() {
        let engine = restoredPlayer()
        defer { engine.loadTask?.cancel() }
        engine.resume()
        engine.handle(.interruptionBegan)
        engine.skipForward()
        engine.handle(.interruptionEnded(shouldResume: false))
        XCTAssertTrue(engine.isActive)
        XCTAssertEqual(engine.currentTrack, tracks[1])

        engine.handle(.interruptionBegan)
        engine.stop(keepingQueue: true)
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertEqual(engine.state, .paused)
        XCTAssertFalse(engine.isActive)
    }

    private func waitingPlayer() -> AudioEngineManager {
        let engine = AudioEngineManager()
        var queue = PlaybackQueue()
        queue.start([tracks[0]], at: 0)
        engine.restore(queue, at: tracks[0].duration)
        engine.findSimilar = { _, _ in [] }
        engine.setAutoplay(true)
        engine.state = .playing
        engine.playFollowing()
        return engine
    }

    func testManualQueueChoiceEndsAutoplayWaitAndPreservesPause() throws {
        for paused in [false, true] {
            let engine = waitingPlayer()
            let pending = try XCTUnwrap(engine.autoplayTask)
            defer {
                pending.cancel()
                engine.loadTask?.cancel()
            }
            if paused {
                engine.pause()
                engine.enqueue(tracks[1])
            } else {
                engine.playNext(tracks[1])
            }
            XCTAssertTrue(pending.isCancelled)
            XCTAssertFalse(engine.waitsForSimilar)
            engine.setAutoplay(false)
            XCTAssertEqual(engine.currentTrack, tracks[1])
            XCTAssertEqual(engine.queue.index, 1)
            XCTAssertNotNil(engine.loadTask)
            XCTAssertEqual(engine.isActive, !paused)
        }
    }

    func testRepeatDuringAutoplayWaitRespectsInterruption() throws {
        let engine = waitingPlayer()
        let pending = try XCTUnwrap(engine.autoplayTask)
        defer {
            pending.cancel()
            engine.loadTask?.cancel()
        }
        engine.handle(.interruptionBegan)
        engine.setRepeat(.one)
        XCTAssertTrue(pending.isCancelled)
        XCTAssertNotNil(engine.loadTask)
        XCTAssertEqual(engine.currentTrack, tracks[0])
        XCTAssertFalse(engine.isActive)
        engine.handle(.interruptionEnded(shouldResume: true))
        XCTAssertTrue(engine.isActive)
    }

    func testHidingLastRadioSongCancelsItsLoadWithoutOverridingPause() throws {
        let engine = AudioEngineManager()
        engine.findRadioMore = { _, _, _ in [] }
        engine.playRadio([tracks[0]], source: .artist(name: "Test", deezerID: nil))
        let opening = try XCTUnwrap(engine.loadTask)
        defer {
            opening.cancel()
            engine.autoplayTask?.cancel()
        }
        engine.pause()
        XCTAssertTrue(engine.waitForSimilar())
        XCTAssertTrue(opening.isCancelled)
        XCTAssertFalse(engine.isActive)
    }

    func testSleepTimerWinsBeforeAndDuringAutoplayWait() throws {
        for alreadyWaiting in [false, true] {
            let engine = AudioEngineManager()
            let suggestion = tracks[1]
            var queue = PlaybackQueue()
            queue.start([tracks[0]], at: 0)
            engine.restore(queue, at: 31)
            engine.findSimilar = { _, _ in [suggestion] }
            engine.setAutoplay(true)
            engine.requestSimilar()
            let pending = try XCTUnwrap(engine.autoplayTask)
            defer { pending.cancel() }
            var stops = 0
            engine.onStopAfterTrack = { [weak engine] in
                stops += 1
                engine?.stopsAfterTrack = false
            }
            if alreadyWaiting {
                engine.playFollowing()
                XCTAssertTrue(engine.waitsForSimilar)
            }
            engine.stopsAfterTrack = true
            if !alreadyWaiting { engine.playFollowing() }
            XCTAssertTrue(pending.isCancelled)
            XCTAssertNil(engine.autoplayTask)
            XCTAssertFalse(engine.waitsForSimilar)
            XCTAssertEqual(engine.state, .paused)
            XCTAssertEqual(engine.currentTrack, tracks[0])
            XCTAssertEqual(engine.currentTime, 0)
            XCTAssertEqual(stops, 1)
        }
    }
}

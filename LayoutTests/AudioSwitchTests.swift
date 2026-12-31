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

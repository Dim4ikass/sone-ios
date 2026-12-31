import XCTest
@testable import Sone

/// Exercise the actual main-actor transport before any file task can run.
/// The Windows session and media-controller stubs cannot construct an audio engine.
@MainActor
final class AudioSwitchTests: XCTestCase {
    func testImmediateReversalDuringPrefetchAndPauseWhileSeeking() throws {
        let engine = AudioEngineManager()
        defer {
            engine.loadTask?.cancel()
            engine.skipTask?.cancel()
        }
        let tracks = (1...2).map { id in
            Track(id: "qa-\(id)", source: .file(URL(fileURLWithPath: "/qa-\(id).wav")),
                  title: "Test \(id)", artist: nil, duration: Double(40 * id), coverName: nil)
        }
        var queue = PlaybackQueue()
        queue.start(tracks, at: 0)
        engine.restore(queue, at: 31)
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
}

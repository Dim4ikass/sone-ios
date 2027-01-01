import AVFoundation

/// RMS of both channels in successive slices. Never retain samples or wait on the render thread.
final class SignalEnvelope: @unchecked Sendable {
    typealias Levels = SIMD32<Float>
    private let lock = NSLock()
    private var observing = false

    func setObserving(_ enabled: Bool) {
        lock.lock()
        observing = enabled
        lock.unlock()
    }

    private func shouldMeasure() -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        return observing
    }

    private var latest = Levels.zero
    private var previous = Levels.zero
    private var updated = 0.0

    static func measure(_ left: UnsafePointer<Float>, _ right: UnsafePointer<Float>, frames: Int, stride: Int) -> Levels {
        var result = Levels.zero
        guard frames > 0, stride > 0 else { return result }
        for i in 0..<Levels.scalarCount {
            let start = i * frames / Levels.scalarCount
            let end = max(start + 1, (i + 1) * frames / Levels.scalarCount)
            var energy: Float = 0
            for frame in start..<end {
                let l = left[frame * stride], r = right[frame * stride]
                energy += l * l + r * r
            }
            if energy.isFinite {
                let rms = (energy / Float(2 * (end - start))).squareRoot()
                result[i] = min(1, (rms * 1.8).squareRoot())
            }
        }
        return result
    }

    func attach(to node: AVAudioNode) {
        node.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self, self.shouldMeasure(), let channels = buffer.floatChannelData, buffer.format.channelCount > 0 else { return }
            let levels = Self.measure(channels[0], channels[buffer.format.channelCount > 1 ? 1 : 0],
                                      frames: Int(buffer.frameLength), stride: buffer.stride)
            self.publish(levels, at: ProcessInfo.processInfo.systemUptime)
        }
    }

    func publish(_ levels: Levels, at time: Double) {
        guard lock.try() else { return }
        previous = interpolated(at: time)
        latest = levels
        updated = time
        lock.unlock()
    }

    func read(at time: Double) -> Levels {
        lock.lock()
        defer { lock.unlock() }
        return interpolated(at: time)
    }

    private func interpolated(at time: Double) -> Levels {
        let age = Float(max(0, time - updated))
        let rise = min(1, age / 0.055)
        let decay = max(0, min(1, (0.36 - age) / 0.18))
        return (previous + (latest - previous) * rise) * decay
    }
}

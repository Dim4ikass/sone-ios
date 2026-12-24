import Foundation
import Network

/// Tells Wi-Fi from the mobile network, and with it which quality a stream may have now.
///
/// `@unchecked Sendable`: `lock` guards everything that changes. Loading asks from any thread.
final class NetworkStatus: @unchecked Sendable {
    static let shared = NetworkStatus()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var isMobile = false
    private var qualities: (wifi: StreamQuality, cellular: StreamQuality) = (.max, .standard)
    private var observer: (@MainActor () -> Void)?

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.update(isMobile: path.status == .satisfied && path.usesInterfaceType(.cellular))
        }
        monitor.start(queue: DispatchQueue(label: "sone.network-status", qos: .utility))
    }

    /// The internet comes over the mobile network. False while there is none.
    var isCellular: Bool { lock.withLock { isMobile } }

    /// For everything that is streamed. Downloads always take the best.
    var streamQuality: StreamQuality { lock.withLock { isMobile ? qualities.cellular : qualities.wifi } }

    func setQualities(wifi: StreamQuality, cellular: StreamQuality) {
        lock.withLock { qualities = (wifi, cellular) }
    }

    /// - Parameter action: Runs after every change between Wi-Fi and the mobile network.
    func onChange(_ action: @escaping @MainActor () -> Void) {
        lock.withLock { observer = action }
    }

    private func update(isMobile: Bool) {
        let observer = lock.withLock {
            let hasChanged = self.isMobile != isMobile
            self.isMobile = isMobile
            return hasChanged ? self.observer : nil
        }
        if let observer { Task { @MainActor in observer() } }
    }
}

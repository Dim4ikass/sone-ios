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
    private var allowsMobile = false
    private var isFree = false
    private var isUp = false
    private var qualities: (wifi: StreamQuality, cellular: StreamQuality) = (.max, .standard)
    private var observers: [@MainActor () -> Void] = []

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let isUp = path.status == .satisfied
            self?.update(
                isMobile: isUp && path.usesInterfaceType(.cellular),
                allowsMobile: !path.isConstrained,
                isFree: isUp && path.usesInterfaceType(.wifi) && !path.isExpensive && !path.isConstrained,
                isUp: isUp
            )
        }
        monitor.start(queue: DispatchQueue(label: "sone.network-status", qos: .utility))
    }

    /// The internet comes over the mobile network. False while there is none.
    var isCellular: Bool { lock.withLock { isMobile } }
    var canWarmCellular: Bool {
        lock.withLock { isMobile && allowsMobile } && PlaybackPreferences.allowsCellularPrefetch
    }
    var isOnline: Bool { lock.withLock { isUp } }

    /// Wi-Fi that costs nothing: no hotspot of a phone, and no Low Data Mode.
    var isUnmeteredWiFi: Bool { lock.withLock { isFree } }

    /// For everything that is streamed. Downloads always take the best.
    var streamQuality: StreamQuality { lock.withLock { isMobile ? qualities.cellular : qualities.wifi } }

    func setQualities(wifi: StreamQuality, cellular: StreamQuality) {
        lock.withLock { qualities = (wifi, cellular) }
    }

    /// - Parameter action: Runs whenever `isCellular` or `isUnmeteredWiFi` has changed, or the internet comes and goes.
    func onChange(_ action: @escaping @MainActor () -> Void) {
        lock.withLock { observers.append(action) }
    }

    private func update(isMobile: Bool, allowsMobile: Bool, isFree: Bool, isUp: Bool) {
        let observers = lock.withLock {
            let hasChanged = self.isMobile != isMobile || self.isFree != isFree || self.isUp != isUp
            (self.isMobile, self.isFree, self.isUp) = (isMobile, isFree, isUp)
            self.allowsMobile = allowsMobile
            return hasChanged ? self.observers : []
        }
        for observer in observers { Task { @MainActor in observer() } }
    }
}

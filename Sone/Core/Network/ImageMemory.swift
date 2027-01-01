import UIKit

/// Decoded pictures of all covers. A row of 150 pixels and a player of 1200 are kept apart: scrolling through a long list
/// does not push the large pictures out, and the other way around.
enum ImageMemory {
    typealias Size = CoverImageCache.Size

    /// In bytes. About 170 rows, and 20 large covers.
    static let smallLimit = 24 * 1024 * 1024
    static let largeLimit = 52 * 1024 * 1024

    private static let small = ByteCache<UIImage>(limit: smallLimit)
    private static let large = ByteCache<UIImage>(limit: largeLimit)

    /// Four bytes for every pixel, however small the file was.
    static func cost(width: Int, height: Int) -> Int { max(0, width) * max(0, height) * 4 }

    /// Asks no disk, so a view may call it in every pass.
    static func image(_ name: String, _ size: Size) -> UIImage? { cache(size).value(key(name, size)) }

    static func keep(_ image: UIImage, _ name: String, _ size: Size) {
        let width = Int(image.size.width * image.scale), height = Int(image.size.height * image.scale)
        cache(size).keep(image, key(name, size), cost: cost(width: width, height: height))
    }

    static func remove(_ name: String) {
        for size in Size.allCases { cache(size).remove(key(name, size)) }
    }

    /// For a memory warning too: what is on the screen is held by its view, the rest is read again when it is needed.
    static func clear() {
        small.clear()
        large.clear()
    }

    private static func cache(_ size: Size) -> ByteCache<UIImage> { size == .row ? small : large }

    private static func key(_ name: String, _ size: Size) -> String { "\(size.rawValue) \(name)" }
}

/// `NSCache` with a limit in bytes. It locks itself, so any thread may use it.
final class ByteCache<Value: AnyObject>: @unchecked Sendable {
    private let values = NSCache<NSString, Value>()

    init(limit: Int) { values.totalCostLimit = limit }

    func value(_ key: String) -> Value? { values.object(forKey: key as NSString) }

    func keep(_ value: Value, _ key: String, cost: Int) { values.setObject(value, forKey: key as NSString, cost: cost) }

    func remove(_ key: String) { values.removeObject(forKey: key as NSString) }

    func clear() { values.removeAllObjects() }
}

/// Holds the picture that a view shows, because `ImageMemory` may drop it at any time. The view lets go of it when it leaves the
/// screen: a long list would otherwise keep every cover that was scrolled past.
@MainActor
final class HeldImage {
    private var held: (key: String, image: UIImage)?

    init() {}

    func image(for key: String?) -> UIImage? { held.flatMap { $0.key == key ? $0.image : nil } }

    func hold(_ image: UIImage, for key: String) { held = (key, image) }

    /// A late thumbnail should never replace a sharper cover already on the lock screen.
    @discardableResult
    func upgrade(_ candidate: UIImage, for key: String) -> Bool {
        if let current = image(for: key),
           current === candidate || current.size.width * current.scale >= candidate.size.width * candidate.scale {
            return false
        }
        hold(candidate, for: key)
        return true
    }

    func release() { held = nil }
}

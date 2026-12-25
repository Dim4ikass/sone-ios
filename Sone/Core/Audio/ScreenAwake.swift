import UIKit

/// Keeps the display on for as long as anybody needs it. The only place that changes `isIdleTimerDisabled`: the driving
/// mode and an import may overlap, and the end of one must not switch the display off for the other.
@MainActor
final class ScreenAwake {
    static let shared = ScreenAwake { isAwake in
        if UIApplication.shared.isIdleTimerDisabled != isAwake { UIApplication.shared.isIdleTimerDisabled = isAwake }
    }

    private var owners: Set<String> = []
    private let apply: @MainActor (Bool) -> Void

    init(apply: @escaping @MainActor (Bool) -> Void) {
        self.apply = apply
    }

    func set(_ isNeeded: Bool, for owner: String) {
        if isNeeded { owners.insert(owner) } else { owners.remove(owner) }
        apply(!owners.isEmpty)
    }
}

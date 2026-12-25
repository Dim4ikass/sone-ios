import Foundation

/// Keeps the last result of a calculation that is too expensive for every pass of `body`, such as a sorted list. Lies in a
/// `@State` and does not tell anybody about its changes: the result only depends on the key.
@MainActor
final class Memo<Key: Equatable, Value> {
    private var last: (key: Key, value: Value)?

    init() {}

    func callAsFunction(_ key: Key, _ make: () -> Value) -> Value {
        if let last, last.key == key { return last.value }
        let value = make()
        last = (key, value)
        return value
    }
}

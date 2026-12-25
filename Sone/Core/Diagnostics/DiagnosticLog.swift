import Foundation

/// What went wrong lately, for a report by the user. It stays on this device until the user copies or shares it.
///
/// Never hand over names of songs, files or accounts. `clean` takes out addresses, paths and keys, but it cannot know a
/// title.
///
/// `@unchecked Sendable`: `lock` guards the buffer, `queue` the file. Entries come from any thread.
final class DiagnosticLog: @unchecked Sendable {
    static let shared = DiagnosticLog(
        file: URL.applicationSupportDirectory.appendingPathComponent("Diagnostics", isDirectory: true).appendingPathComponent("log.json")
    )

    private static let maxLength = 300
    /// Failures often come in groups, one write is enough for all of them.
    private static let delay = 2.0

    private let file: URL
    private let lock = NSLock()
    private var buffer: LogBuffer
    private var isWaiting = false
    private let queue = DispatchQueue(label: "sone.diagnostic-log", qos: .utility)

    init(file: URL) {
        self.file = file
        buffer = (try? JSONDecoder().decode(LogBuffer.self, from: Data(contentsOf: file))) ?? LogBuffer()
    }

    var count: Int { lock.withLock { buffer.entries.count } }

    func add(_ level: LogEntry.Level, _ module: LogEntry.Module, _ message: String) {
        let entry = LogEntry(date: Date(), level: level, module: module, message: Self.clean(message))
        let isFirst = lock.withLock {
            buffer.append(entry)
            defer { isWaiting = true }
            return !isWaiting
        }
        if isFirst { queue.asyncAfter(deadline: .now() + Self.delay) { [weak self] in self?.save() } }
    }

    /// Call when the app goes to the background, where it may end without a word.
    func flush() { queue.sync { save() } }

    func clear() {
        lock.withLock { buffer = LogBuffer() }
        flush()
        try? FileManager.default.removeItem(at: Self.exported)
    }

    private func save() {
        let buffer = lock.withLock {
            isWaiting = false
            return self.buffer
        }
        guard let data = try? JSONEncoder().encode(buffer) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    // MARK: - Texts

    private static let exported = FileManager.default.temporaryDirectory.appendingPathComponent("Sone-log.txt")

    /// `text` with the versions of the app and of iOS above it.
    func report() -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Sone \(version) (\(build)), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n\n\(text())\n"
    }

    /// The report as a file for the share sheet. Nil when there is nothing to tell.
    func export() -> URL? {
        guard count > 0, (try? Data(report().utf8).write(to: Self.exported, options: .atomic)) != nil else { return nil }
        return Self.exported
    }

    /// One line per entry, the oldest first: "2026-12-25T10:00:00Z ERROR player unreadableSource (×3)".
    func text() -> String {
        lock.withLock { buffer }.entries.map { entry in
            let times = entry.times > 1 ? " (×\(entry.times))" : ""
            return "\(entry.date.ISO8601Format()) \(entry.level.rawValue.uppercased()) \(entry.module.rawValue) \(entry.message)\(times)"
        }.joined(separator: "\n")
    }

    /// The kind of an error. Its own description can hold an address or the name of a file.
    static func describe(_ error: Error) -> String {
        switch error {
        case is OnlineFailure, is PlaybackError, is LibraryFailure, is PlaylistImportFailure, is SyncFailure: return "\(error)"
        case let error as URLError: return "URLError \(error.code.rawValue)"
        default:
            let error = error as NSError
            return "\(error.domain) \(error.code)"
        }
    }

    static func clean(_ message: String) -> String {
        let secrets = [
            // A path goes on to the end of the line, its folders may have spaces.
            (#"file://[^\n]*"#, "<path>"),
            (#"(?:/(?:private|var|Users|home|tmp)/|\b[A-Za-z]:\\)[^\n]*"#, "<path>"),
            // Of an address only the server stays.
            (#"([a-z][a-z0-9+.-]*://[^/\s?#]*)[^\s]*"#, "$1"),
            (#"(?i)\b(token|key|secret|password|signature|sig|client_id|visitor\w*)=\S+"#, "$1=<hidden>"),
            (#"\S+@\S+\.\S+"#, "<mail>"),
            (#"[A-Za-z0-9_-]{24,}"#, "<hidden>")
        ]
        let cleaned = secrets.reduce(message) { text, secret in
            text.replacingOccurrences(of: secret.0, with: secret.1, options: .regularExpression)
        }
        return String(cleaned.prefix(maxLength))
    }
}

import Foundation

enum OnlineFailure: Error, Equatable {
    /// HTTP status. 403, 404 and 410 also mean that a link to audio has expired.
    case refused(Int)
    case rateLimited
    /// The source has the song, but not in a form that can be played: private, paid or protected.
    case unavailable
    case noMatch
    /// The answer looks different from what this version of the app knows.
    case unexpected

    var isExpiredLink: Bool {
        if case .refused(let status) = self { return [401, 403, 404, 410].contains(status) }
        return false
    }
}

enum HTTP {
    static let browser = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) "
        + "Version/18.4 Safari/605.1.15"

    private static let attempts = 3
    /// Nothing is stored: no cookies, no cache, no history of what was searched for.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 15
        configuration.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: configuration)
    }()

    /// YouTube, Deezer and SoundCloud are asked in turn, see `RequestLimiter`.
    /// - Parameter check: Throws when the answer itself is a refusal.
    static func data(
        _ request: URLRequest, check: @escaping @Sendable (Data) throws -> Void = { _ in }
    ) async throws -> Data {
        guard let provider = RequestLimiter.Provider(request.url) else { return try await load(request, check) }
        return try await RequestLimiter.shared.run(provider) { try await load(request, check) }
    }

    private static func load(_ request: URLRequest, _ check: @Sendable (Data) throws -> Void) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OnlineFailure.unexpected }
        let status = http.statusCode
        if status == 429 || status == 503, let provider = RequestLimiter.Provider(request.url),
           let wait = RequestLimiter.retryAfter(http.value(forHTTPHeaderField: "Retry-After")) {
            await RequestLimiter.shared.deferRequests(to: provider, for: wait)
        }
        guard status != 429 else { throw OnlineFailure.rateLimited }
        guard (200..<300).contains(status) else { throw OnlineFailure.refused(status) }
        try check(data)
        return data
    }

    /// The answer with its status, whatever it is.
    static func exchange(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw OnlineFailure.unexpected }
        return (data, status)
    }

    /// Where a short link ends.
    static func destination(of request: URLRequest) async throws -> URL? {
        guard let provider = RequestLimiter.Provider(request.url) else { return try await session.data(for: request).1.url }
        return try await RequestLimiter.shared.run(provider) { try await session.data(for: request).1.url }
    }

    static func json(_ url: URL) async throws -> JSON {
        try JSON(await data(URLRequest(url: url)))
    }

    /// Two adjacent ranges can have the same length. Check their offsets before joining them.
    static func contentSize(_ field: String, for range: Range<Int64>, count: Int) -> Int64? {
        let fields = field.split(whereSeparator: { $0.isWhitespace })
        guard fields.count == 2, fields[0].lowercased() == "bytes" else { return nil }
        let values = fields[1].split(separator: "/", omittingEmptySubsequences: false)
        guard values.count == 2, let total = Int64(values[1]), total > range.lowerBound else { return nil }
        let bounds = values[0].split(separator: "-", omittingEmptySubsequences: false)
        let end = min(range.upperBound, total)
        guard !range.isEmpty, range.lowerBound >= 0, bounds.count == 2,
              Int64(bounds[0]) == range.lowerBound, Int64(bounds[1]) == end - 1,
              Int64(count) == end - range.lowerBound else { return nil }
        return total
    }

    /// Some bytes of a file and the size of the whole file.
    static func bytes(_ range: Range<Int64>, of url: URL, headers: [String: String]) async throws -> (Data, total: Int64) {
        var request = URLRequest(url: url)
        for (field, value) in headers { request.setValue(value, forHTTPHeaderField: field) }
        request.setValue("bytes=\(range.lowerBound)-\(range.upperBound - 1)", forHTTPHeaderField: "Range")

        var attempt = 1
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                guard let response = response as? HTTPURLResponse else { throw OnlineFailure.unexpected }
                guard response.statusCode == 206 else { throw OnlineFailure.refused(response.statusCode) }
                // From "bytes 0-524287/8123456".
                guard let field = response.value(forHTTPHeaderField: "Content-Range"),
                      let total = contentSize(field, for: range, count: data.count)
                else { throw OnlineFailure.unexpected }
                return (data, total)
            } catch {
                // An expired link does not come back. The caller asks for a new one.
                if (error as? OnlineFailure)?.isExpiredLink == true { throw error }
                guard attempt < attempts, !Task.isCancelled else { throw error }
                try await Task.sleep(for: .seconds(attempt))
                attempt += 1
            }
        }
    }

    static func url(_ address: String, _ query: [(String, String)]) throws -> URL {
        // URLComponents leaves "+" as it is, but servers read it as a space.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let text = query.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
        guard let url = URL(string: text.isEmpty ? address : "\(address)?\(text)") else { throw OnlineFailure.unexpected }
        return url
    }
}

/// Any JSON. A missing field reads as nil, so that a changed answer cannot crash the app.
struct JSON {
    private let value: Any?

    init(_ data: Data) throws {
        value = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
    }

    private init(value: Any?) {
        self.value = value
    }

    subscript(_ key: String) -> JSON { JSON(value: (value as? [String: Any])?[key]) }

    var list: [JSON] { (value as? [Any])?.map { JSON(value: $0) } ?? [] }
    var int: Int64? { (value as? NSNumber)?.int64Value }
    var double: Double? { (value as? NSNumber)?.doubleValue }
    var isTrue: Bool { (value as? NSNumber)?.boolValue ?? false }

    /// Without spaces around it. Nil when it is empty.
    var string: String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        return text
    }
}

extension Sequence where Element: Sendable {
    /// Runs `transform` for all elements, at most `limit` at a time, and keeps the order.
    func concurrentMap<T: Sendable>(limit: Int = 8, _ transform: @escaping @Sendable (Element) async throws -> T) async throws -> [T] {
        try await withThrowingTaskGroup(of: (Int, T).self) { group in
            var results: [Int: T] = [:]
            for (index, element) in enumerated() {
                if index >= limit, let (done, value) = try await group.next() { results[done] = value }
                group.addTask { (index, try await transform(element)) }
            }
            for try await (done, value) in group { results[done] = value }
            return results.sorted { $0.key < $1.key }.map(\.value)
        }
    }
}

extension Result where Failure == Error {
    init(_ work: () async throws -> Success) async {
        do { self = .success(try await work()) } catch { self = .failure(error) }
    }
}

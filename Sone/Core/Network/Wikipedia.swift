import Foundation

/// The beginning of an article about a musician.
struct Biography: Equatable, Codable {
    let text: String
    /// The article itself. The license of the text asks for this link.
    let page: URL?
}

/// Looks up musicians in Wikipedia. Only their names are sent.
enum Wikipedia {
    /// Languages of the app. Whoever is unknown under this name in one of them may be known in another.
    private static let languages = ["en", "ru", "de"]

    /// Nil when there is no article in this language. A wrong person would be worse than none.
    static func biography(of name: String, language: String) async throws -> Biography? {
        // An exact title or redirect can supply the complete introduction in one round trip.
        // Ambiguous names still go through the musician-specific search below.
        do {
            if let direct = try await introduction(name, language: language, target: nil),
               !isWork(String(direct.biography.text.prefix(120))) {
                return direct.biography
            }
        } catch let error as OnlineFailure {
            guard error == .refused(404) || error == .refused(410) || error == .unexpected else { throw error }
        }
        try Task.checkCancellation()
        do {
            if let found = try await article(on: name, language: language) { return await whole(found, language: language) }
        } catch let error as OnlineFailure {
            // A missing REST route is not proof that the artist has no article.
            guard error == .refused(404) || error == .refused(410) || error == .unexpected else { throw error }
        }
        // "Rihanna" is "Рианна" in Russian. Another language leads there.
        let isCyrillic = name.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) }
        let preferred = isCyrillic ? "ru" : "en"
        let others = [preferred] + languages.filter { $0 != preferred && $0 != language }
        if preferred != language, let direct = try? await introduction(name, language: preferred, target: language) {
            if let title = direct.link,
               let local = try? await introduction(title, language: language, target: nil) {
                return local.biography
            }
        }
        for other in others where other != language {
            try Task.checkCancellation()
            guard let found = try await article(on: name, language: other) else { continue }
            let links = try await get("\(other).wikipedia.org/w/rest.php/v1/page/\(path(found.key))/links/language")
            guard let key = links.list.first(where: { $0["code"].string == language })?["key"].string else { return nil }
            guard let article = try await summary(key, language: language) else { return nil }
            return await whole(article, language: language)
        }
        return nil
    }

    /// Ask for the exact title and its language link in one request. A Russian title may
    /// use a different alphabet and put the family name before the given name.
    private static func introduction(_ title: String, language: String, target: String?) async throws
        -> (biography: Biography, link: String?)? {
        var query = [
            ("action", "query"), ("prop", "extracts|langlinks"), ("exintro", "1"), ("explaintext", "1"),
            ("redirects", "1"), ("format", "json"), ("formatversion", "2"), ("titles", title)
        ]
        if let target { query.append(("lllang", target)) }
        let result = try await get("\(language).wikipedia.org/w/api.php", query)
        return parseIntroduction(result, language: language, target: target)
    }

    static func parseIntroduction(_ result: JSON, language: String, target: String?)
        -> (biography: Biography, link: String?)? {
        guard languages.contains(language), let page = result["query"]["pages"].list.first,
              let title = page["title"].string, let text = page["extract"].string,
              isMusical(String(text.prefix(400))),
              let url = URL(string: "https://\(language).wikipedia.org/wiki/\(path(title))") else { return nil }
        let link = page["langlinks"].list.first { $0["lang"].string == target }?["title"].string
        return (Biography(text: text, page: url), link)
    }

    /// The summary is only the first paragraph. This is everything above the first headline.
    private static func whole(_ article: Article, language: String) async -> Biography {
        let query = [
            ("action", "query"), ("prop", "extracts"), ("exintro", "1"), ("explaintext", "1"), ("redirects", "1"),
            ("format", "json"), ("formatversion", "2"), ("titles", article.key)
        ]
        let answer = try? await get("\(language).wikipedia.org/w/api.php", query)
        let short = article.biography
        guard let text = answer?["query"]["pages"].list.first?["extract"].string, text.count > short.text.count else {
            return short
        }
        let paragraphs = text.split(whereSeparator: \.isNewline).joined(separator: "\n\n")
        return Biography(text: paragraphs, page: short.page)
    }

    // MARK: - Articles

    private struct Article {
        let key: String
        let description: String
        let biography: Biography
    }

    /// The article whose title, or a redirect to it, is exactly this name and that tells about music.
    private static func article(on name: String, language: String) async throws -> Article? {
        // "P!nk" and "Ke$ha" are written with letters there.
        let plain = name.replacingOccurrences(of: "!", with: "i").replacingOccurrences(of: "$", with: "s")
        let wanted = [name, plain].map(SongText.words).filter { !$0.isEmpty }
        let search = "\(language).wikipedia.org/w/rest.php/v1/search/page"
        let pages = try await get(search, [("q", name), ("limit", "10")])["pages"].list
        let candidates = pages.filter { page in
            let titles = [page["title"].string, page["matched_title"].string].compactMap { $0 }
            return titles.contains { wanted.contains(SongText.words(withoutNote($0))) }
                && !isWork(page["description"].string ?? "")
        }
        // Those that are described as musicians first. The others keep their order.
        let sorted = candidates.filter { isMusical($0["description"].string ?? "") }
            + candidates.filter { !isMusical($0["description"].string ?? "") }
        for key in sorted.compactMap({ $0["key"].string }).prefix(3) {
            try Task.checkCancellation()
            guard let article = try await summary(key, language: language),
                  isMusical(article.description + " " + article.biography.text.prefix(400)) else { continue }
            return article
        }
        return nil
    }

    private static func summary(_ key: String, language: String) async throws -> Article? {
        let answer = try await get("\(language).wikipedia.org/api/rest_v1/page/summary/\(path(key))")
        // Lists of people with the same name have a type of their own.
        guard answer["type"].string == "standard", let text = answer["extract"].string else { return nil }
        let page = (answer["content_urls"]["mobile"]["page"].string
                    ?? answer["content_urls"]["desktop"]["page"].string).flatMap(URL.init(string:))
                    ?? URL(string: "https://\(language).wikipedia.org/wiki/\(path(key))")
        return Article(
            key: key, description: answer["description"].string ?? "", biography: Biography(text: text, page: page)
        )
    }

    private static func path(_ key: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
    }

    private static func get(_ address: String, _ query: [(String, String)] = []) async throws -> JSON {
        try Task.checkCancellation()
        var request = URLRequest(url: try HTTP.url("https://" + address, query))
        // Programs without a name are turned away after a few requests.
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            return try JSON(await HTTP.data(request))
        } catch let error as OnlineFailure where error == .rateLimited || error == .refused(500) {
            try await Task.sleep(for: .seconds(2))
            return try JSON(await HTTP.data(request))
        }
    }

    private static let userAgent = "Sone (music player for iOS)"

    // MARK: - Words

    /// "Queen" from "Queen (band)".
    private static func withoutNote(_ title: String) -> String {
        title.range(of: " (").map { String(title[..<$0.lowerBound]) } ?? title
    }

    private static let music = [
        "певец", "певица", "музык", "рэп", "групп", "исполнител", "диджеи", "композитор", "вокал", "хип-хоп", "дуэт",
        "автор песен", "продюсер",
        "sanger", "musik", "band", "komponist", "produzent", "liedermacher",
        "singer", "music", "group", "rapper", "songwriter", "composer", "producer", "vocalist", "hip hop", "hip-hop", "duo"
    ]
    private static let works: Set<String> = [
        "альбом", "песня", "сингл", "дискография", "album", "studioalbum", "lied", "single", "diskografie", "song",
        "discography"
    ]

    private static func isMusical(_ text: String) -> Bool {
        let text = SongText.fold(text)
        return music.contains(where: text.contains) || SongText.split(text).contains("dj")
    }

    private static func isWork(_ description: String) -> Bool {
        SongText.words(description).contains(where: works.contains)
    }
}

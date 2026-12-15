import Foundation
import OSLog

// MARK: - RestaurantWikipediaService

/// Reads a notable restaurant's Wikipedia article: its opening paragraph,
/// which says objectively what sets the restaurant apart, and any sentences
/// that single out a dish, which are often deep in the article, such as The
/// French Laundry's "Oysters and Pearls". An article in another language,
/// such as most of Tokyo's, has its opening translated into English.
enum RestaurantWikipediaService {
    struct Article: Sendable, Equatable {
        let lead: String
        /// Whether the article says the restaurant has closed.
        let isClosed: Bool
        /// Sentences anywhere in the article that single out a dish.
        let dishSentences: String?
        let url: URL?
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "RestaurantWikipedia"
    )

    /// Turns text in the given language into English, or gives nil.
    typealias Translate = @Sendable (_ text: String, _ language: String) async -> String?

    /// Fills in the articles of the first `limit` candidates that have one,
    /// in the order given, and leaves the rest as they are.
    static func enrich(
        _ candidates: [CityRestaurantCandidate],
        session: URLSession,
        limit: Int = 18,
        translate: @escaping Translate = OnDeviceTranslator.english
    ) async -> [CityRestaurantCandidate] {
        var seen = Set<WikipediaPage>()
        let pages = candidates.compactMap(\.wikipediaPage).filter { seen.insert($0).inserted }.prefix(limit)
        guard !pages.isEmpty else { return candidates }

        let articles = await withTaskGroup(of: (WikipediaPage, Article?).self) { group in
            for page in pages {
                group.addTask { await (page, self.article(for: page, session: session, translate: translate)) }
            }
            var found: [WikipediaPage: Article] = [:]
            for await (page, article) in group {
                if let article { found[page] = article }
            }
            return found
        }

        return candidates.map { candidate in
            guard let page = candidate.wikipediaPage, let article = articles[page] else { return candidate }
            var enriched = candidate
            enriched.wikipediaLead = article.lead
            enriched.wikipediaDishSentences = article.dishSentences
            enriched.wikipediaURL = article.url
            enriched.isClosed = article.isClosed
            return enriched
        }
    }

    static func article(
        for page: WikipediaPage,
        session: URLSession,
        translate: Translate
    ) async -> Article? {
        guard let text = await self.text(of: page, session: session) else { return nil }
        guard !page.isEnglish else { return self.article(from: text.extract, url: text.url) }

        let opening = Self.opening(of: text.extract)
        guard !opening.isEmpty, let english = await translate(opening, page.language) else { return nil }
        return self.article(from: english, url: text.url)
    }

    /// The first three sentences of an article's opening paragraph, which is
    /// as much as a recommendation can quote and keeps translation quick.
    static func opening(of text: String) -> String {
        let lead = Self.withoutGlosses(text.components(separatedBy: "\n==").first ?? "")
        var sentences: [String] = []
        lead.enumerateSubstrings(in: lead.startIndex..., options: [.bySentences, .localized]) { sentence, _, _, stop in
            if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty {
                sentences.append(sentence)
            }
            if sentences.count == 3 { stop = true }
        }
        return sentences.joined(separator: " ")
    }

    private static func text(of page: WikipediaPage, session: URLSession) async -> (extract: String, url: URL?)? {
        let title = page.title
        var components = URLComponents(string: "https://\(page.language).wikipedia.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "prop", value: "extracts|info"),
            URLQueryItem(name: "inprop", value: "url"),
            URLQueryItem(name: "explaintext", value: "1"),
            URLQueryItem(name: "exsectionformat", value: "wiki"),
            URLQueryItem(name: "redirects", value: "1"),
            URLQueryItem(name: "titles", value: title),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue(
            "TourismBeats/1.0 (\(Bundle.main.bundleIdentifier ?? "restaurants"))",
            forHTTPHeaderField: "User-Agent"
        )

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, 200 ..< 300 ~= http.statusCode else { return nil }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            guard let found = decoded.query?.pages.first, let text = found.extract, !text.isEmpty else { return nil }
            return (text, found.fullurl.flatMap(URL.init(string:)))
        } catch {
            self.logger
                .info(
                    "Wikipedia article unavailable for \(title, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            return nil
        }
    }

    /// Splits an article's plain text into its opening paragraph and the
    /// sentences anywhere in it that single out a dish.
    static func article(from text: String, url: URL?) -> Article? {
        let lead = Self.withoutGlosses(text.components(separatedBy: "\n==").first ?? "")
        guard !lead.isEmpty else { return nil }

        var dishSentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .localized]) { sentence, _, _, stop in
            guard let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !sentence.hasPrefix("="), SignatureDishFinder.singlesOutADish(sentence)
            else { return }
            dishSentences.append(sentence)
            if dishSentences.count == 4 { stop = true }
        }
        return Article(
            lead: lead,
            isClosed: lead.range(of: Self.closed, options: [.regularExpression, .caseInsensitive]) != nil,
            dishSentences: dishSentences.isEmpty ? nil : dishSentences.joined(separator: " "),
            url: url
        )
    }

    /// "Grace was a restaurant", "closed in 2024", "permanently closed".
    private static let closed =
        #"\b(?:was|had been) an? [^.]{0,60}\brestaurant\b|\b(?:closed|shut down|shut its doors)(?: permanently)? (?:in|on) \w+|\bpermanently closed\b"#

    /// Pronunciation guides, translations and references, such as
    /// "(French pronunciation: [la tuʁ daʁʒɑ̃], lit. 'The Silver Tower')",
    /// which interrupt the sentence a reader came for.
    static func withoutGlosses(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"\s*[(（][^()（）]*[)）]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\[[^\]]*\]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]+([,.;])"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct Response: Decodable {
        struct Query: Decodable {
            let pages: [Page]
        }

        struct Page: Decodable {
            let extract: String?
            let fullurl: String?
        }

        let query: Query?
    }
}

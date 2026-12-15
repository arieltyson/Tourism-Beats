import Foundation

/// A Wikipedia article in one language, such as "Sushi Saito" on Japanese
/// Wikipedia, named by the address Wikidata gives for it.
struct WikipediaPage: Sendable, Hashable, Codable {
    let title: String
    /// The wiki's language code, such as "en" or "ja".
    let language: String

    var isEnglish: Bool { self.language == "en" }

    /// Reads "https://ja.wikipedia.org/wiki/すきやばし次郎".
    init?(url: String) {
        guard let url = URL(string: url), let host = url.host(),
              host.hasSuffix(".wikipedia.org"),
              let language = host.split(separator: ".").first,
              let title = url.lastPathComponent.replacingOccurrences(of: "_", with: " ").removingPercentEncoding,
              !title.isEmpty, title != "/"
        else { return nil }
        self.title = title
        self.language = String(language)
    }

    init(title: String, language: String = "en") {
        self.title = title
        self.language = language
    }
}

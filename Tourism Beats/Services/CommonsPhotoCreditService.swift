import Foundation
import OSLog

// MARK: - PhotoCredit

/// Who took a Commons photo and under which licence, as its Creative Commons
/// licence asks reusers to say, with the file's page for everything else.
struct PhotoCredit: Equatable, Sendable {
    /// The photographer as Commons names them, or nil when the file names no one.
    let author: String?
    /// The licence's short name, such as "CC BY-SA 4.0", or nil when unknown.
    let licence: String?
    let filePage: URL

    var text: String {
        switch (self.author, self.licence) {
        case let (author?, licence?): "Photo: \(author), \(licence)"
        case let (author?, nil): "Photo: \(author)"
        case let (nil, licence?): "Photo: \(licence)"
        case (nil, nil): "Photo from Wikimedia Commons"
        }
    }
}

protocol PhotoCreditProviding: Sendable {
    func credit(for imageURL: URL) async -> PhotoCredit?
}

// MARK: - CommonsPhotoCreditService

/// Reads a Commons photo's author and licence from the file's own record.
/// A photo that isn't on Commons, or whose record can't be read, has no
/// credit, and the screen shows none rather than a guess.
actor CommonsPhotoCreditService: PhotoCreditProviding {
    static let shared = CommonsPhotoCreditService()
    /// Long enough to keep the credit from running onto a third line.
    private static let maximumAuthorLength = 60

    private let session: URLSession
    private var cache: [String: PhotoCredit] = [:]
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats", category: "PhotoCredit")

    init(session: URLSession = .shared) {
        self.session = session
    }

    func credit(for imageURL: URL) async -> PhotoCredit? {
        guard let name = WikimediaImageURL.commonsFileName(fromDisplayURL: imageURL) else { return nil }
        if let cached = self.cache[name] { return cached }

        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "titles", value: "File:\(name)"),
            URLQueryItem(name: "prop", value: "imageinfo"),
            URLQueryItem(name: "iiprop", value: "extmetadata"),
            URLQueryItem(name: "iiextmetadatafilter", value: "Artist|LicenseShortName"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]
        guard let url = components?.url,
              let filePage = URL(string: "https://commons.wikimedia.org/wiki/File:\(name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name)")
        else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(AppUserAgent.value, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await self.session.data(for: request)
            guard (response as? HTTPURLResponse).map({ 200 ..< 300 ~= $0.statusCode }) == true else { return nil }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            guard let metadata = decoded.query?.pages.first?.imageinfo?.first?.extmetadata else { return nil }
            let credit = PhotoCredit(
                author: metadata.artist.flatMap { Self.plainText($0.value) },
                licence: metadata.licenseShortName.flatMap { Self.plainText($0.value) },
                filePage: filePage
            )
            self.cache[name] = credit
            return credit
        } catch {
            self.logger.debug("Photo credit unavailable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Commons writes the author as HTML, often a link to their user page.
    static func plainText(_ html: String) -> String? {
        var text = html.replacing(/<[^>]*>/, with: "")
        for (entity, character) in ["&amp;": "&", "&quot;": "\"", "&#039;": "'", "&#39;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " "] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        return text.count > self.maximumAuthorLength
            ? String(text.prefix(self.maximumAuthorLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
            : text
    }

    private struct Response: Decodable {
        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable { let imageinfo: [ImageInfo]? }
        struct ImageInfo: Decodable { let extmetadata: Metadata? }
        struct Metadata: Decodable {
            let artist: Field?
            let licenseShortName: Field?

            private enum CodingKeys: String, CodingKey {
                case artist = "Artist"
                case licenseShortName = "LicenseShortName"
            }
        }

        struct Field: Decodable { let value: String }
        let query: Query?
    }
}

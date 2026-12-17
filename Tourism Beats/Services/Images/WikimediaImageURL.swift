import Foundation

/// Picks the Wikimedia image to download for display.
///
/// Wikipedia offers each article image as the original upload, often many
/// megabytes and sometimes an SVG that can't be drawn as a photo, and as
/// thumbnails rendered at any width. A thumbnail at a standard width is a
/// fraction of the size and already cached at Wikimedia's edge.
enum WikimediaImageURL {
    static func preferred(
        thumbnail: URL?,
        original: URL?,
        originalWidth: Int?,
        width: Int = ImageLoadingTokens.wikimediaDisplayWidth
    ) -> URL? {
        // An original no wider than needed is already the right size.
        if let original, let originalWidth, originalWidth <= width, isRaster(original) {
            return original
        }
        // Thumbnails can only be rendered narrower than the original.
        if let thumbnail, let originalWidth, originalWidth > width,
           let resized = resized(thumbnail, to: width) {
            return resized
        }
        if let original, isRaster(original), originalWidth == nil {
            return original
        }
        return thumbnail ?? original
    }

    /// The same thumbnail at another width: `…/thumb/a/ab/Name.jpg/320px-Name.jpg`
    /// becomes `…/1280px-Name.jpg`. Nil for anything that isn't a thumbnail.
    static func resized(_ thumbnail: URL, to width: Int) -> URL? {
        guard thumbnail.path().contains("/thumb/") else { return nil }
        let name = thumbnail.lastPathComponent
        guard let match = name.prefixMatch(of: /\d+px-/) else { return nil }
        let resizedName = "\(width)px-" + name[match.range.upperBound...]
        return thumbnail.deletingLastPathComponent().appending(path: resizedName)
    }

    /// Whether the file is a photo format, rather than a drawing such as SVG.
    static func isRaster(_ url: URL) -> Bool {
        ["jpg", "jpeg", "png", "gif", "webp", "heic"].contains(url.pathExtension.lowercased())
    }
}

// MARK: - Commons Files

extension WikimediaImageURL {
    /// The display-width image for a Wikimedia Commons file named by a source,
    /// such as a Wikivoyage listing's `image` field, an OpenStreetMap
    /// `wikimedia_commons` or `image` tag, or a Wikidata `P18` claim.
    ///
    /// Sources write the file as `File:Name.jpg`, as a bare `Name.jpg`, or as a
    /// link to its Commons page or upload. Anything else is refused: a
    /// `Category:` holds many photos rather than this place's own, a list of
    /// several files names no single photo, a drawing such as an SVG map isn't
    /// a photo of the place, and a link to another host may track the person
    /// and carries no licence the app can credit.
    ///
    /// `Special:FilePath` with a width redirects to a thumbnail that Wikimedia
    /// renders once and caches at its edge, where the original upload can be
    /// tens of megabytes.
    static func commonsFile(
        _ value: String?,
        width: Int = ImageLoadingTokens.wikimediaDisplayWidth
    ) -> URL? {
        guard let name = self.commonsFileName(value) else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "commons.wikimedia.org"
        components.path = "/wiki/Special:FilePath/\(name)"
        components.queryItems = [URLQueryItem(name: "width", value: String(width))]
        return components.url
    }

    /// The file's name with spaces as underscores, or nil when the value
    /// doesn't name exactly one Commons photo.
    static func commonsFileName(_ value: String?) -> String? {
        guard var text = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.contains(";"), !text.contains("|")
        else { return nil }

        if let url = URL(string: text), let host = url.host()?.lowercased() {
            switch host {
            case "commons.wikimedia.org", "commons.m.wikimedia.org":
                // https://commons.wikimedia.org/wiki/File:Name.jpg
                guard url.pathComponents.count == 3, url.pathComponents[1] == "wiki" else { return nil }
                text = url.pathComponents[2]
            case "upload.wikimedia.org":
                // https://upload.wikimedia.org/wikipedia/commons/a/ab/Name.jpg
                guard url.path().hasPrefix("/wikipedia/commons/"), !url.path().contains("/thumb/") else { return nil }
                text = url.lastPathComponent
            default:
                return nil
            }
        }

        text = text.removingPercentEncoding ?? text
        for prefix in ["File:", "Image:"] where text.lowercased().hasPrefix(prefix.lowercased()) {
            text = String(text.dropFirst(prefix.count))
        }
        let name = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_")
        guard !name.isEmpty, !name.contains("/"), !name.lowercased().hasPrefix("category:"),
              let fileURL = URL(string: "https://commons.wikimedia.org/\(name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")"),
              self.isRaster(fileURL)
        else { return nil }
        return name
    }
}

extension WikimediaImageURL {
    /// The Commons file an image URL the app displays was made from, for its
    /// credit, or nil for an image that isn't on Commons, such as one stored
    /// on a single Wikipedia.
    static func commonsFileName(fromDisplayURL url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }
        let parts = url.pathComponents
        switch host {
        case "commons.wikimedia.org":
            // /wiki/Special:FilePath/Name.jpg
            guard parts.count == 4, parts[1] == "wiki", parts[2] == "Special:FilePath" else { return nil }
            return self.commonsFileName(parts[3])
        case "upload.wikimedia.org":
            // /wikipedia/commons/a/ab/Name.jpg or /wikipedia/commons/thumb/a/ab/Name.jpg/1280px-Name.jpg
            guard parts.count >= 6, parts[1] == "wikipedia", parts[2] == "commons" else { return nil }
            if parts[3] == "thumb" {
                return parts.count >= 7 ? self.commonsFileName(parts[6]) : nil
            }
            return self.commonsFileName(parts[5])
        default:
            return nil
        }
    }
}

import CoreGraphics
import CryptoKit
import Foundation
import Synchronization

/// The tiny city photos bundled with the app, drawn on the first frame while
/// the full photo loads.
///
/// `Scripts/generate_city_thumbnails.py` names each file after the SHA-256 of
/// its photo's URL, so any view showing a city photo finds its thumbnail
/// from the URL alone.
final class CityThumbnailStore: Sendable {
    static let shared = CityThumbnailStore()

    private static let prefix = "city-thumbnail-"
    private static let hashLength = 16

    private let bundle: Bundle
    /// Decoded thumbnails, and `nil` for URLs with none, so each file is read once.
    private let decoded = Mutex<[URL: CGImage?]>([:])

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    /// The bundled thumbnail for the photo at `url`, if the app ships one.
    func thumbnail(for url: URL) -> CGImage? {
        if let known = decoded.withLock({ $0[url] }) { return known }
        let image = load(url)
        decoded.withLock { $0[url] = image }
        return image
    }

    /// The bundle file name for the photo at `url`.
    static func resourceName(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let hex = digest.map { byte in
            let digits = String(byte, radix: 16)
            return byte < 0x10 ? "0\(digits)" : digits
        }.joined()
        return prefix + hex.prefix(hashLength)
    }

    private func load(_ url: URL) -> CGImage? {
        guard let file = bundle.url(forResource: Self.resourceName(for: url), withExtension: "jpg"),
              let data = try? Data(contentsOf: file)
        else { return nil }
        return try? ImageDecoder.decode(data, maxPixelSize: ImageLoadingTokens.thumbnailPixelSize)
    }
}

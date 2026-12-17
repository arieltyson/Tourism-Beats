import Foundation

/// The User-Agent every request to Wikimedia, Wikidata and OpenStreetMap sends.
///
/// Wikimedia asks clients for "an informative User-Agent string with contact
/// information" and may block those without one, and OpenStreetMap's Overpass
/// servers ask the same. The contact is the app's public repository, where its
/// issues are tracked, so no one's personal details leave the device.
enum AppUserAgent {
    static let value: String = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        return "TourismBeats/\(version) (https://github.com/arieltyson/Tourism-Beats)"
    }()
}

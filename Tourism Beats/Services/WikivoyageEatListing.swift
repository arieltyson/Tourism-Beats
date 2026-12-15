import Foundation

// MARK: - WikivoyageEatListing

/// A restaurant recommended in a city's Wikivoyage guide. Travel guide
/// editors curate these, which makes them free, independent evidence of a
/// good place to eat.
struct WikivoyageEatListing: Sendable, Equatable {
    let name: String
    let alternateName: String?
    let latitude: Double?
    let longitude: Double?
    /// The editors' description of the restaurant, as plain text.
    var description: String?
    /// The guide page the listing is on.
    var guideURL: URL?
}

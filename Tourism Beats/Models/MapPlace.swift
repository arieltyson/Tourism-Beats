import Foundation

/// Where a place is, for Apple's Look Around and satellite views of it.
struct MapPlace: Equatable, Hashable, Sendable {
    let id: String
    let latitude: Double
    let longitude: Double
    /// Apple Maps' own identifier, which aims Look Around at the place's
    /// frontage rather than at the nearest imagery to its coordinate.
    var mapItemIdentifier: String?
}

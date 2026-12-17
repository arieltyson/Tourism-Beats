import Foundation

// MARK: - ActivityArtwork

/// What an activity's card and detail screen show, best first.
///
/// People look at images that tell them something and skip decoration (see
/// `docs/engineering/activity-artwork-research.md`), so every choice is true
/// to the place: a photo of it, then Apple's view of where it stands, and
/// only for a place with no location an illustration of what kind of place it
/// is.
enum ActivityArtwork: Equatable {
    /// A photo of the place from one of the guide's sources.
    case photo(URL, place: MapPlace?)
    /// Apple's street-level Look Around view of the spot, or a satellite view
    /// of it where Apple has no street-level imagery.
    case place(MapPlace)
    /// A symbol for the kind of place, for an activity with no location.
    case illustration(systemImage: String)

    init(activity: CityActivity) {
        let place = activity.latitude.flatMap { latitude in
            activity.longitude.map { longitude in MapPlace(id: activity.id, latitude: latitude, longitude: longitude) }
        }
        if let imageURL = activity.imageURL {
            self = .photo(imageURL, place: place)
        } else if let place {
            self = .place(place)
        } else {
            self = .illustration(systemImage: Self.systemImage(category: activity.category, kind: activity.kind))
        }
    }

    /// What to show when the photo doesn't load, such as offline or after
    /// Commons removed the file: the place's view if it has a location.
    func withoutPhoto(category: String, kind: CityActivity.Kind) -> ActivityArtwork {
        switch self {
        case let .photo(_, place?):
            .place(place)
        case .photo(_, nil):
            .illustration(systemImage: Self.systemImage(category: category, kind: kind))
        case .place, .illustration:
            self
        }
    }

    /// A symbol for the kind of place a category names, found by the words
    /// the guide's sources use, and otherwise one for sights or experiences.
    static func systemImage(category: String, kind: CityActivity.Kind) -> String {
        let words = category.lowercased()
        for (keywords, symbol) in self.symbolsByKeyword where keywords.contains(where: words.contains) {
            return symbol
        }
        return kind.systemImage
    }

    /// Checked in order, so a specific word such as "aquarium" wins over a
    /// general one such as "family".
    static let symbolsByKeyword: [(keywords: [String], symbol: String)] = [
        (["aquarium"], "fish.fill"),
        (["zoo", "wildlife"], "pawprint.fill"),
        (["gallery", "art"], "paintpalette.fill"),
        (["museum", "heritage", "history", "culture", "education"], "building.columns.fill"),
        (["viewpoint", "nature", "outdoors", "mountain", "hiking"], "mountain.2.fill"),
        (["park", "garden"], "leaf.fill"),
        (["beach", "water", "lake"], "water.waves"),
        (["sport", "stadium"], "sportscourt.fill"),
        (["music", "festival", "concert"], "music.note"),
        (["entertainment", "theatre", "theater", "show"], "theatermasks.fill"),
        (["family", "kids"], "figure.2.and.child.holdinghands"),
        (["religious", "church", "chapel", "temple", "worship"], "building.fill"),
        (["architecture", "landmark", "attraction", "monument"], "building.2.fill")
    ]
}

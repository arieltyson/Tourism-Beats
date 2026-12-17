import Foundation
import OSLog

// MARK: - Wikimedia Commons Photos

/// Finds a photo on Wikimedia Commons for a place that no source sent one
/// for, such as a small chapel or a street, using the photos people have
/// geotagged where they took them.
///
/// A wrong photo is worse than none, because it shows the person somewhere
/// they won't find, so a photo counts only when it was taken close to the
/// place and its file name contains every distinctive word of the place's
/// name. Maps, plans, logos and signs are left out, because they aren't a
/// picture of the place.
extension CityActivityService {
    /// Close enough that a geotagged photo is of the place, or taken from it.
    static let commonsSearchRadius = 150
    /// How long the photos may take, which runs alongside the Wikipedia
    /// lookups, so a first visit to a city waits no longer for its guide.
    static let commonsPhotoWait: Duration = .seconds(4)
    private static let commonsCandidateLimit = 30

    /// The activities with a Commons photo for each place that has a location
    /// and no photo yet. A place whose search fails or runs out of time keeps
    /// no photo, and the card shows the place's artwork instead.
    func resolveCommonsPhotos(for activities: [CityActivity]) async -> [CityActivity] {
        let wanted = activities.filter { $0.imageURL == nil && $0.latitude != nil && $0.longitude != nil }
        guard !wanted.isEmpty else { return activities }

        let search = Task { [wanted] in
            await withTaskGroup(of: (String, URL?).self) { group in
                for activity in wanted {
                    group.addTask { (activity.id, await self.commonsPhoto(for: activity)) }
                }
                var photos: [String: URL] = [:]
                for await (identifier, photo) in group {
                    photos[identifier] = photo
                }
                return photos
            }
        }
        // Photos found before the time limit are kept, so one slow search
        // doesn't cost the others theirs.
        let found = await search.value(within: Self.commonsPhotoWait) ?? [:]
        guard !found.isEmpty else { return activities }

        return activities.map { activity in
            guard activity.imageURL == nil, let photo = found[activity.id] else { return activity }
            return activity.with(imageURL: photo)
        }
    }

    private func commonsPhoto(for activity: CityActivity) async -> URL? {
        guard let latitude = activity.latitude, let longitude = activity.longitude else { return nil }

        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "list", value: "geosearch"),
            URLQueryItem(name: "gscoord", value: "\(latitude)|\(longitude)"),
            URLQueryItem(name: "gsradius", value: String(Self.commonsSearchRadius)),
            URLQueryItem(name: "gsnamespace", value: "6"),
            URLQueryItem(name: "gslimit", value: String(Self.commonsCandidateLimit)),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]
        guard let url = components?.url else { return nil }

        do {
            let data = try await self.fetchData(from: url, timeout: 4)
            let response = try self.decoder.decode(Models.GeoSearchResponse.self, from: data)
            let nearby = (response.query?.geosearch ?? []).sorted { $0.dist < $1.dist }
            let match = nearby.first { Self.commonsFile($0.title, shows: activity.name) }
            return match.flatMap { WikimediaImageURL.commonsFile($0.title) }
        } catch {
            if !(error is CancellationError) {
                self.logger.debug(
                    "Commons photo search failed for an activity: \(error.localizedDescription, privacy: .public)"
                )
            }
            return nil
        }
    }

    /// Whether a Commons file's title names the place: every distinctive word
    /// of the place's name appears in it, and nothing marks it as a map, plan,
    /// logo or sign. A name made only of joining words matches nothing.
    static func commonsFile(_ title: String, shows placeName: String) -> Bool {
        let placeWords = self.distinctiveWords(in: placeName)
        guard !placeWords.isEmpty else { return false }

        let fileName = self.folded(
            title.replacing(/^(?i)file:/, with: "").replacing(/\.[A-Za-z0-9]+$/, with: "")
        )
        let fileWords = Set(self.words(in: fileName))
        guard fileWords.isDisjoint(with: self.notAPhotoOfThePlace) else { return false }

        // Containment rather than whole words, so "Riffelberg" matches a file
        // called "Riffelbergkapelle", as German and Dutch compounds are written.
        return placeWords.allSatisfy { fileName.contains($0) }
    }

    private static func distinctiveWords(in name: String) -> [String] {
        self.words(in: self.folded(name)).filter { $0.count >= 3 && !self.commonWords.contains($0) }
    }

    private static func words(in text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
    }

    /// Words that only join a name together. Words for the kind of place,
    /// such as "Museum", stay required, because without them "Matterhorn
    /// Museum" would match any photo of the mountain taken nearby.
    private static let commonWords: Set<String> = [
        "the", "and", "des", "der", "die", "das", "dem", "den", "von", "zum", "zur",
        "del", "della", "delle", "dei", "los", "las", "les", "une", "with"
    ]

    /// Words in a file's name that mark it as something other than a photo
    /// of the place, in the languages Commons titles most often use.
    private static let notAPhotoOfThePlace: Set<String> = [
        "map", "maps", "karte", "carte", "mapa", "plan", "plans", "grundriss", "logo",
        "sign", "signs", "schild", "wappen", "coat", "arms", "diagram", "stamp", "ticket"
    ]
}

// MARK: - Changing One Field

extension CityActivity {
    /// The same activity with another photo.
    func with(imageURL: URL?) -> CityActivity {
        CityActivity(
            id: self.id,
            name: self.name,
            summary: self.summary,
            category: self.category,
            kind: self.kind,
            imageURL: imageURL,
            officialURL: self.officialURL,
            sourceURL: self.sourceURL,
            sourceName: self.sourceName,
            hours: self.hours,
            price: self.price,
            address: self.address,
            directions: self.directions,
            timingTip: self.timingTip,
            latitude: self.latitude,
            longitude: self.longitude,
            wikidataIdentifier: self.wikidataIdentifier,
            sourcePageTitle: self.sourcePageTitle,
            sourceAnchor: self.sourceAnchor
        )
    }
}

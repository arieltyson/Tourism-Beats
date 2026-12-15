import Foundation

// MARK: - WalkabilityError

enum WalkabilityError: Error {
    case fileNotFound
    case decodingError
    case cityNotFound
}

// MARK: - WalkabilityService

actor WalkabilityService: WalkabilityProtocol {
    /// Cache keyed by ``CityLookupKey``.
    private var cache: [String: WalkabilityModel]?

    func fetchWalkability(
        city: String,
        administrativeArea: String?,
        countryCode: String
    ) async throws -> WalkabilityModel {
        let map = try await self.loadIfNeeded()
        let keys = CityLookupKey.candidates(
            city: city,
            administrativeArea: administrativeArea,
            countryCode: countryCode
        )
        guard let entry = keys.lazy.compactMap({ map[$0] }).first else {
            throw WalkabilityError.cityNotFound
        }
        return entry
    }

    // MARK: - Loading

    private func loadIfNeeded() async throws -> [String: WalkabilityModel] {
        if let map = self.cache { return map }

        guard
            let url = Bundle.main.url(
                forResource: "walkability_data",
                withExtension: "json"
            )
        else { throw WalkabilityError.fileNotFound }

        do {
            let data = try Data(contentsOf: url)
            let list = try JSONDecoder().decode(
                [WalkabilityModel].self,
                from: data
            )
            // Keep the first row for a key rather than trap on a repeat.
            let map = list.reduce(into: [String: WalkabilityModel]()) { map, row in
                let key = CityLookupKey.make(
                    city: row.city,
                    administrativeArea: row.administrativeArea,
                    countryCode: row.countryCode
                )
                if map[key] == nil { map[key] = row }
            }
            self.cache = map
            return map
        } catch {
            throw WalkabilityError.decodingError
        }
    }
}

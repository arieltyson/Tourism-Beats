import Foundation

// MARK: - BucketListFormViewModel

/// What's being added to the bucket list, or what an item on it is being
/// changed to, and whether it's ready to save.
@MainActor
@Observable
final class BucketListFormViewModel {
    var kind: BucketListItemKind = .place
    var activity = ""
    private(set) var countryCode = ""
    /// The city, optional, always one in the chosen country.
    var city: CityModel?

    /// Whether this form has added its item, so a second tap adds nothing.
    private(set) var hasAdded = false

    /// The item being edited, or `nil` when adding a new one.
    @ObservationIgnored let editedItem: BucketListItem?

    @ObservationIgnored private let countries: [CountryModel]
    @ObservationIgnored private let cities: [CityModel]

    init(countries: [CountryModel], cities: [CityModel], editing item: BucketListItem? = nil) {
        self.countries = countries
        self.cities = cities
        self.editedItem = item
        guard let item else { return }
        self.kind = item.kind
        switch item.kind {
        case .activity:
            self.activity = item.title
        case .place:
            self.countryCode = item.countryCode
            self.city = item.cityID.flatMap { id in cities.first { $0.id == id } }
        }
    }

    /// A form drawing on the app's own countries and cities, for a new item
    /// or for changing `item`.
    convenience init(editing item: BucketListItem? = nil) {
        let dataService = DataService()
        self.init(
            countries: (try? dataService.loadCountries()) ?? [],
            cities: (try? dataService.loadCities()) ?? [],
            editing: item
        )
    }

    var isEditing: Bool {
        self.editedItem != nil
    }

    var country: CountryModel? {
        self.countries.first { $0.code == self.countryCode }
    }

    /// Chooses the country. A city chosen in another country is let go.
    func selectCountry(code: String) {
        self.countryCode = code
        if self.city?.country.code != code {
            self.city = nil
        }
    }

    /// Chooses a city, and with it the city's country, for someone who knows
    /// where they want to go but not which country it's in.
    func selectCity(_ city: CityModel) {
        self.countryCode = city.country.code
        self.city = city
    }

    /// The countries for a search: those whose names match, then the
    /// countries of matching cities, so searching "Barcelona" also offers
    /// Spain for someone who'd rather not name a city.
    func countries(matching query: String) -> [CountryModel] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let byName: (CountryModel, CountryModel) -> Bool = {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        guard !trimmed.isEmpty else { return self.countries.sorted(by: byName) }

        let named = self.countries.filter { $0.name.localizedStandardContains(trimmed) }.sorted(by: byName)
        let namedCodes = Set(named.map(\.code))
        let cityCodes = Set(self.anyCities(matching: trimmed).map(\.country.code))
        let ofCities = self.countries
            .filter { cityCodes.contains($0.code) && !namedCodes.contains($0.code) }
            .sorted(by: byName)
        return named + ofCities
    }

    /// The app's cities anywhere that match a search by name, region, or
    /// another name they go by; none until something's typed.
    func anyCities(matching query: String) -> [CityModel] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return self.cities
            .filter { city in
                city.name.localizedStandardContains(trimmed)
                    || city.alternateSearchNames.contains { $0.localizedStandardContains(trimmed) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Takes in an edit to the activity. An activity is one line, so Return
    /// ends editing rather than starting a new line; it's true when the edit
    /// was Return.
    func updateActivity(_ text: String) -> Bool {
        guard text.contains(where: \.isNewline) else {
            self.activity = text
            return false
        }
        self.activity = String(text.filter { !$0.isNewline })
        return true
    }

    /// The app's cities in the chosen country, by name, narrowed by a search.
    func cities(matching query: String) -> [CityModel] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return self.cities
            .filter { $0.country.code == self.countryCode }
            .filter { city in
                trimmed.isEmpty
                    || city.name.localizedStandardContains(trimmed)
                    || city.regionName.localizedStandardContains(trimmed)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var hasCities: Bool {
        self.cities.contains { $0.country.code == self.countryCode }
    }

    var canAdd: Bool {
        guard !self.hasAdded else { return false }
        return switch self.kind {
        case .place: self.country != nil
        case .activity: !self.activity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Adds what's been entered, or saves it over the item being edited, if
    /// it's ready.
    @discardableResult
    func add(to list: BucketListViewModel) -> Bool {
        guard self.canAdd else { return false }
        switch (self.kind, self.editedItem) {
        case let (.place, item?):
            guard let country else { return false }
            list.update(item, toCountry: country, city: self.city)
        case (.place, nil):
            guard let country else { return false }
            list.addPlace(country: country, city: self.city)
        case let (.activity, item?):
            guard list.update(item, toActivity: self.activity) else { return false }
        case (.activity, nil):
            guard list.addActivity(self.activity) != nil else { return false }
        }
        self.hasAdded = true
        return true
    }
}

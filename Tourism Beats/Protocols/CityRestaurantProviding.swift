import Foundation

// MARK: - CityRestaurantProviding

protocol CityRestaurantProviding: Sendable {
    /// The city's ranked restaurants as soon as they are ready, possibly
    /// before the on-device model has labelled every cuisine and dish.
    func restaurants(for city: CityModel) async -> [CityRestaurant]

    /// The same restaurants, in the same order, once their labels are in.
    func labelledRestaurants(for city: CityModel) async -> [CityRestaurant]
}

extension CityRestaurantProviding {
    func labelledRestaurants(for city: CityModel) async -> [CityRestaurant] {
        await self.restaurants(for: city)
    }
}

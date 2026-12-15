import Foundation

// MARK: - RestaurantDishLabeler

/// Gives each restaurant the dish its travel guide or Wikipedia article
/// singles out, where there is one.
enum RestaurantDishLabeler {
    /// The restaurants with best dishes filled in. One the guide doesn't
    /// single a dish out for is left without one.
    static func label(
        _ restaurants: [CityRestaurant],
        using suggester: any SignatureDishSuggesting
    ) async -> [CityRestaurant] {
        var labelled = restaurants
        for index in labelled.indices {
            guard labelled[index].bestDish == nil, let description = labelled[index].dishSourceText else { continue }
            labelled[index].bestDish = await SignatureDishFinder.dish(in: description, using: suggester)
        }
        return labelled
    }

    /// Whether any restaurant's guide singles out a dish not yet named.
    static func hasUnlabelled(_ restaurants: [CityRestaurant]) -> Bool {
        restaurants.contains { restaurant in
            restaurant.bestDish == nil
                && restaurant.dishSourceText.map(SignatureDishFinder.singlesOutADish) == true
        }
    }
}

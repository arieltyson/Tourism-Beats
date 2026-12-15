import Foundation
import Testing
@testable import Tourism_Beats

@MainActor
struct CityRestaurantsViewModelTests {
    /// Answers with the ranked list at once and the labelled one after.
    private actor StagedService: CityRestaurantProviding {
        let ranked: [CityRestaurant]
        let labelled: [CityRestaurant]

        init(ranked: [CityRestaurant], labelled: [CityRestaurant]) {
            self.ranked = ranked
            self.labelled = labelled
        }

        func restaurants(for _: CityModel) async -> [CityRestaurant] {
            self.ranked
        }

        func labelledRestaurants(for _: CityModel) async -> [CityRestaurant] {
            self.labelled
        }
    }

    @Test func labelsFillInOnceTheyAreReady() async {
        let ranked = [
            TripPlanningFixtures.restaurant("Roti Shop", cuisine: nil),
            TripPlanningFixtures.restaurant("Doubles")
        ]
        let labelled = [TripPlanningFixtures.restaurant("Roti Shop", cuisine: "Caribbean"), ranked[1]]
        let viewModel = CityRestaurantsViewModel(
            city: TripPlanningFixtures.portOfSpain,
            service: StagedService(ranked: ranked, labelled: labelled)
        )

        await viewModel.loadIfNeeded()

        #expect(viewModel.restaurants == labelled)
        #expect(!viewModel.isLoading)
    }

    @Test func aLabelledListInAnotherOrderIsNotSwappedIn() async {
        let ranked = [
            TripPlanningFixtures.restaurant("Roti Shop", cuisine: nil),
            TripPlanningFixtures.restaurant("Doubles")
        ]
        let viewModel = CityRestaurantsViewModel(
            city: TripPlanningFixtures.portOfSpain,
            service: StagedService(ranked: ranked, labelled: ranked.reversed())
        )

        await viewModel.loadIfNeeded()

        #expect(viewModel.restaurants == ranked)
    }
}

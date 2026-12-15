import Testing
@testable import Tourism_Beats

// MARK: - RestaurantCuisineSectionTests

struct RestaurantCuisineSectionTests {
    @Test func emptySearchListsEveryCuisineOnceWithDrinksFirst() {
        let sections = RestaurantCuisineSection.sections(matching: "")
        let listed = sections.flatMap(\.cuisines)

        #expect(sections.first?.category == .drinks)
        #expect(listed.count == RestaurantCuisine.allCases.count)
        #expect(Set(listed) == Set(RestaurantCuisine.allCases))
    }

    @Test func cuisinesAreAlphabeticalWithinASection() {
        for section in RestaurantCuisineSection.sections(matching: "") {
            let labels = section.cuisines.map(\.label)
            #expect(labels == labels.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        }
    }

    @Test(arguments: [
        ("matcha", RestaurantCuisine.tea),
        ("Boba", .bubbleTea),
        ("smoothie", .juice),
        ("latte", .coffee),
        ("ital", .italian),
        ("Jollof", .nigerian),
        ("soul", .soulFood),
        ("Poutine", .canadian),
        ("Argentinian", .southAmerican),
        ("sandwich", .deli),
        ("Panini", .deli),
    ])
    func searchFindsCuisinesByLabelOrKeyword(query: String, expected: RestaurantCuisine) {
        let results = RestaurantCuisineSection.sections(matching: query).flatMap(\.cuisines)

        #expect(results.contains(expected))
    }

    @Test func worldCuisinesIncludeTheRegionalAndContinentalCuisines() {
        let world = RestaurantCuisineSection.sections(matching: "")
            .first { $0.category == .world }?
            .cuisines
            .map(\.label) ?? []

        for label in [
            "Canadian", "African", "European", "Asian", "South American",
            "Southern & Soul Food", "Nigerian"
        ] {
            #expect(world.contains(label), "\(label) is missing from World Cuisines")
        }
    }

    @Test func searchingAGroupNameListsTheWholeGroup() {
        let sections = RestaurantCuisineSection.sections(matching: "drinks")

        #expect(sections.map(\.category) == [.drinks])
    }

    @Test func searchWithNoMatchesReturnsNoSections() {
        #expect(RestaurantCuisineSection.sections(matching: "zzzz").isEmpty)
    }
}

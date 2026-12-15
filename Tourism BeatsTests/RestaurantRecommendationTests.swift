import Foundation
import Testing
@testable import Tourism_Beats

// MARK: - SignatureDishFinderTests

/// Real sentences from Wikivoyage's restaurant listings, with a stand-in for
/// the on-device model that answers as a reader would.
struct SignatureDishFinderTests {
    private struct Suggester: SignatureDishSuggesting {
        let answer: String?
        func suggestDish(in _: String) async -> String? { self.answer }
    }

    @Test(arguments: [
        (
            "They are best known for their flaky custard egg tarts.",
            "flaky custard egg tarts",
            "Flaky custard egg tarts"
        ),
        (
            "A neighborhood tavern most well-known for its legendary roast beef sandwiches.",
            "legendary roast beef sandwiches",
            "Roast beef sandwiches"
        ),
        (
            "Try their fish soup and their house specialty, smuđ romanov, pike perch in cream.",
            "smuđ romanov",
            "Smuđ romanov"
        ),
        ("Seafood restaurant, specialising in fish and chips.", "fish and chips", "Fish and chips"),
        ("Famous for its matcha (green tea) parfait, it is popular with visitors.", "matcha parfait", "Matcha parfait"),
        ("Justly famous for its manduguk, a soup of gargantuan homemade dumplings.", "manduguk", "Manduguk"),
        ("Known for signature macaroons, delicious cakes, and chocolates.", "signature macaroons", "Macaroons")
    ])
    func namesTheDishEditorsSingleOut(description: String, answer: String, dish: String) async {
        #expect(await SignatureDishFinder.dish(in: description, using: Suggester(answer: answer)) == dish)
    }

    /// The model's answer must sit inside the phrase the editors used to
    /// single a dish out, so a dish merely listed is never named.
    @Test(arguments: [
        ("Thai restaurant. Menu: salad, soup, prawn, lobster, squid, crab.", "crab"),
        ("Tasty Malaysian dishes such as Roti Canai, Satay, Nasi Lemak, Laksa and Rendang.", "Rendang"),
        ("Known for its fast service. Their noodles are fine.", "noodles"),
        ("Famous for the fried empanadas.", "pizza"),
    ])
    func namesNothingTheEditorsDidNotSingleOut(description: String, answer: String) async {
        #expect(await SignatureDishFinder.dish(in: description, using: Suggester(answer: answer)) == nil)
    }

    /// Answers that once came out of a cue phrase and weren't dishes.
    @Test(arguments: [
        ("This joint is known for its soul food and live music.", "soul food"),
        ("Another outstanding restaurant, try the tasting menu.", "tasting menu"),
        ("Known for its vintage charm, cozy wooden interiors and retro music.", "vintage charm"),
        ("Famous for their hot sauce, a must try with a samosa.", "hot sauce"),
        ("Famous for its fast service and fried empanadas.", "fast service"),
        ("It is famous for its beef in 1964.", "beef in 1964"),
        ("Known for its Irani chai and Osmania biscuits.", "Irani chai"),
    ])
    func rejectsAnswersThatAreNotDishes(description: String, answer: String) async {
        #expect(await SignatureDishFinder.dish(in: description, using: Suggester(answer: answer)) == nil)
    }

    @Test func asksNothingWhenNoDishIsSingledOut() {
        #expect(!SignatureDishFinder
            .singlesOutADish("A small family-owned restaurant. Delicious food and friendly staff.")
        )
        #expect(!SignatureDishFinder
            .singlesOutADish("Virtually unchanged since 1956, and often voted the best diner in Halifax.")
        )
        #expect(SignatureDishFinder.singlesOutADish("Try the meat rolls, wrapped in mint leaves."))
    }

    /// Without the language model a guessed dish is too often wrong, so none
    /// is shown.
    @Test func namesNoDishWithoutTheModel() async {
        #expect(await SignatureDishFinder.dish(in: "Famous for its pork satay.", using: Suggester(answer: nil)) == nil)
        let noEmbedding = FoodWordCheck(embedding: nil)
        #expect(await SignatureDishFinder.dish(
            in: "Famous for its pork satay.",
            using: Suggester(answer: "pork satay"),
            foodCheck: noEmbedding
        ) == nil)
    }
}

// MARK: - FoodWordCheckTests

struct FoodWordCheckTests {
    @Test(arguments: ["pork satay", "tafelspitz", "dry-aged ribeye", "salmon carpaccio", "manduguk"])
    func recognisesDishes(phrase: String) {
        #expect(FoodWordCheck.shared.containsFood(phrase) == true)
    }

    @Test(arguments: ["vintage charm", "warm atmosphere", "friendly service", "quality establishment"])
    func recognisesWhatIsNotFood(phrase: String) {
        #expect(FoodWordCheck.shared.containsFood(phrase) == false)
    }
}

// MARK: - RestaurantRecommendationWriterTests

struct RestaurantRecommendationWriterTests {
    private static func write(
        name: String = "Nikala",
        city: String = "Sighnaghi",
        cuisine: String? = nil,
        wikipedia: String? = nil,
        guide: String? = nil,
        stars: Int? = nil,
        awards: [String] = []
    ) -> RestaurantRecommendation? {
        RestaurantRecommendationWriter.recommendation(for: .init(
            name: name, city: city, cuisine: cuisine, wikipediaLead: wikipedia,
            guideDescription: guide, michelinStars: stars, awards: awards
        ))
    }

    @Test func leadsWithWikipediaAndCreditsItsSources() throws {
        let recommendation = try #require(Self.write(
            name: "The French Laundry",
            city: "Napa",
            cuisine: "French",
            wikipedia: "The French Laundry is a three-Michelin star French and Californian cuisine restaurant located in Yountville, California, in Napa Valley. Since 1994, the chef and owner of The French Laundry is Thomas Keller.",
            guide: "Book months in advance for the tasting menu.",
            stars: 3
        ))

        #expect(recommendation.text
            .hasPrefix("The French Laundry is a three-Michelin star French and Californian cuisine restaurant")
        )
        #expect(recommendation.quotesWikipedia)
        #expect(!recommendation.text.contains("It holds three Michelin stars."))
    }

    /// The sentence that once recommended a restaurant for one waitress's shift.
    @Test func leavesOutStaffAndDaysThatGoStale() {
        let recommendation = Self.write(
            name: "The Plaza Bistro",
            city: "Sonoma",
            guide: "Casual Italian-Mediterranean dining with a nice wine list. Nothing too fancy, but, go on Tuesdays when Claudia is working and get great service."
        )

        #expect(recommendation?.text == "Casual Italian-Mediterranean dining with a nice wine list.")
    }

    @Test func keepsTheChefWhoseNameMatters() {
        #expect(!RestaurantRecommendationWriter.namesStaff("Since 1994, the chef and owner is Thomas Keller."))
        #expect(!RestaurantRecommendationWriter.namesStaff("When Thomas Keller took over as chef, he kept the name."))
        #expect(RestaurantRecommendationWriter.namesStaff("Ask for Claudia, who gives great service."))
    }

    @Test func choosesTheSentencesThatSayWhyOverTheAddress() throws {
        let recommendation = try #require(Self.write(
            name: "Eleven Madison Park",
            city: "New York",
            wikipedia: "Eleven Madison Park is a fine dining restaurant located inside the Metropolitan Life North Building at 11 Madison Avenue in the Flatiron District of Manhattan, New York City. Owned by Daniel Humm Hospitality, it has held 3 Michelin stars since 2012, and was ranked first among The World's 50 Best Restaurants in 2017."
        ))

        #expect(recommendation.text
            .hasPrefix("Owned by Daniel Humm Hospitality, it has held 3 Michelin stars since 2012")
        )
    }

    @Test func leavesOutSentencesThatOnlyRepeatTheHeader() {
        let facts = RestaurantRecommendationWriter.Facts(
            name: "Lasarte",
            city: "Barcelona",
            country: "Spain",
            cuisine: "Restaurant"
        )

        #expect(!RestaurantRecommendationWriter.saysMoreThanTheHeader(
            "Lasarte is a restaurant in Barcelona, Spain.",
            facts: facts
        ))
        #expect(!RestaurantRecommendationWriter.saysMoreThanTheHeader(
            "Restaurante Lasarte is a restaurant in Barcelona, Spain.",
            facts: facts
        ))
        #expect(RestaurantRecommendationWriter.saysMoreThanTheHeader(
            "Lasarte was the first restaurant in Barcelona to earn three Michelin stars.",
            facts: facts
        ))
    }

    @Test func leavesOutPricesAndDirections() {
        let recommendation = Self.write(
            guide: "Opened by an American, it serves authentic American pizzas. A 0.75 l bottle costs €2.50. Their wood-fired pizzas are crispy. Another location at 1924 De la Vina St."
        )

        #expect(recommendation?
            .text == "Opened by an American, it serves authentic American pizzas. Their wood-fired pizzas are crispy."
        )
    }

    @Test func anAwardTakesTheLastPlaceWithinThreeSentences() throws {
        let recommendation = try #require(Self.write(
            guide: "A grand old restaurant close to the station, worth a visit for its interior alone. Traditional French bistro cooking with a long wine list. The staff speak English and German.",
            stars: 2
        ))

        #expect(recommendation.text.hasSuffix("It holds two Michelin stars."))
        #expect(recommendation.text.count <= RestaurantRecommendationWriter.maximumCharacters + 1)
    }

    @Test(arguments: [
        (nil as Int?, ["Bib Gourmand"], "The Michelin Guide awards it a Bib Gourmand for good food at a fair price."),
        (1, [], "It holds one Michelin star."),
        (3, ["Michelin star"], "It holds three Michelin stars."),
        (nil, ["James Beard Foundation Award"], "It has received the James Beard Foundation Award.")
    ])
    func describesEachKindOfAward(stars: Int?, awards: [String], sentence: String) {
        #expect(Self.write(stars: stars, awards: awards)?.text == sentence)
    }

    @Test func saysNothingWhenNothingSetsTheRestaurantApart() {
        #expect(Self.write() == nil)
        #expect(Self.write(guide: "Cheap. Open daily.") == nil)
        #expect(Self.write(
            name: "Mumbai Darbar",
            city: "Sanaa",
            wikipedia: "Mumbai Darbar is an Indian restaurant in Sanaa."
        ) == nil)
    }
}

// MARK: - RestaurantWikipediaServiceTests

struct RestaurantWikipediaServiceTests {
    @Test func readsTheOpeningAndTheDishSingledOutDeepInTheArticle() throws {
        let text = """
        The French Laundry is a three-Michelin star restaurant in Yountville, California.

        == History ==
        Sally Schmitt opened the restaurant in 1978.

        == Menu ==
        The restaurant's signature dish is Oysters and Pearls, a sabayon of pearl tapioca with oysters and caviar.
        """
        let article = try #require(RestaurantWikipediaService.article(from: text, url: nil))

        #expect(article.lead == "The French Laundry is a three-Michelin star restaurant in Yountville, California.")
        #expect(article.dishSentences?.contains("Oysters and Pearls") == true)
    }
}

// MARK: - RestaurantDishLabelerTests

struct RestaurantDishLabelerTests {
    private actor CountingSuggester: SignatureDishSuggesting {
        private(set) var calls = 0
        func suggestDish(in _: String) async -> String? {
            self.calls += 1
            return "custard egg tarts"
        }
    }

    @Test func asksOnlyAboutRestaurantsWhoseGuideSinglesOutADish() async {
        var bakery = Self.restaurant("Choy Kee")
        bakery.dishSourceText = "Best known for their custard egg tarts."
        var cafe = Self.restaurant("Plain Cafe")
        cafe.dishSourceText = "A friendly cafe near the market."
        let grill = Self.restaurant("Generic Grill")
        let suggester = CountingSuggester()

        #expect(RestaurantDishLabeler.hasUnlabelled([bakery, cafe, grill]))
        let labelled = await RestaurantDishLabeler.label([bakery, cafe, grill], using: suggester)

        #expect(labelled.map(\.bestDish) == ["Custard egg tarts", nil, nil])
        #expect(await suggester.calls == 1)
        #expect(!RestaurantDishLabeler.hasUnlabelled(labelled))
    }

    private static func restaurant(_ name: String) -> CityRestaurant {
        CityRestaurant(
            id: name, name: name, cuisine: nil, summary: nil, address: nil, hours: nil, phoneNumber: nil,
            websiteURL: nil, sourceURL: nil, sourceName: "Apple Maps", latitude: nil, longitude: nil,
            wheelchairAccessibility: .unknown, offersVegetarianOptions: false, offersVeganOptions: false,
            hasOutdoorSeating: false, acceptsReservations: false, rankingScore: 1, rankingHighlights: []
        )
    }
}

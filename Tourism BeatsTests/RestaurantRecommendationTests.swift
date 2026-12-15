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
    @Test func usesTheGuidesOwnSentencesWithoutPricesOrDirections() throws {
        let text = try #require(RestaurantRecommendationWriter.recommendation(
            guideDescription: "Opened by an American, it serves authentic American pizzas. A 0.75 l bottle costs €2.50. Their wood-fired pizzas are crispy. Another location at 1924 De la Vina St.",
            michelinStars: nil,
            awards: []
        ))

        #expect(text ==
            "Opened by an American, it serves authentic American pizzas. Their wood-fired pizzas are crispy."
        )
    }

    @Test func keepsToAboutThreeLines() throws {
        let text = try #require(RestaurantRecommendationWriter.recommendation(
            guideDescription: "Nikala boasts excellent Kakhetian food and some of the best khinkali and mtsvade in town. Their menu includes several more rare Kakhetian delicacies than most restaurants in the area.",
            michelinStars: nil,
            awards: []
        ))

        #expect(text == "Nikala boasts excellent Kakhetian food and some of the best khinkali and mtsvade in town.")
    }

    @Test func skipsASentenceTooLongForThreeLines() {
        let text = RestaurantRecommendationWriter.recommendation(
            guideDescription: "If you feel like picnicking on some of the cold cuts, cheeses and other fresh foods on display in the delicatessens and market stalls off Piazza Maggiore, then Osteria del Sole at a tiny street could be a perfect venue. Bring your own food and order wine.",
            michelinStars: nil,
            awards: []
        )

        #expect(text == "Bring your own food and order wine.")
    }

    @Test func dropsFragmentsTooShortToBeSentences() {
        let text = RestaurantRecommendationWriter.recommendation(
            guideDescription: "Italian food. The veggie risotto is tasty and the staff are friendly.",
            michelinStars: nil,
            awards: []
        )

        #expect(text == "The veggie risotto is tasty and the staff are friendly.")
    }

    @Test func addsTheRestaurantsAwardsWithinThreeSentences() throws {
        let text = try #require(RestaurantRecommendationWriter.recommendation(
            guideDescription: "A grand old restaurant close to the station, worth a visit for its interior alone. Traditional French bistro cooking with a long wine list. The staff speak English and German.",
            michelinStars: 2,
            awards: ["Michelin Guide"]
        ))

        let sentences = text.split(separator: ".").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        #expect(sentences.count == 3)
        #expect(text.hasSuffix("It holds two Michelin stars."))
    }

    @Test(arguments: [
        (nil as Int?, ["Bib Gourmand"], "The Michelin Guide awards it a Bib Gourmand for good food at a fair price."),
        (1, [], "It holds one Michelin star."),
        (nil, ["James Beard Foundation Award"], "It has received the James Beard Foundation Award.")
    ])
    func describesEachKindOfAward(stars: Int?, awards: [String], sentence: String) {
        #expect(RestaurantRecommendationWriter.recommendation(
            guideDescription: nil,
            michelinStars: stars,
            awards: awards
        ) == sentence)
    }

    @Test func saysNothingWhenNothingSetsTheRestaurantApart() {
        #expect(RestaurantRecommendationWriter
            .recommendation(guideDescription: nil, michelinStars: nil, awards: []) == nil
        )
        #expect(RestaurantRecommendationWriter.recommendation(
            guideDescription: "Cheap. Open daily.",
            michelinStars: nil,
            awards: []
        ) == nil)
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
        bakery.guideDescription = "Best known for their custard egg tarts."
        var cafe = Self.restaurant("Plain Cafe")
        cafe.guideDescription = "A friendly cafe near the market."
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

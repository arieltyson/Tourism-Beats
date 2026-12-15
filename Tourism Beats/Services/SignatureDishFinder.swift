import Foundation

// MARK: - SignatureDishFinder

/// Finds the dish a travel guide's editors single out for a restaurant, such
/// as "Famous for its pork satay" or "Try the braised pork belly".
///
/// Each part does what it measured best at. Editors' cue phrases ("famous
/// for", "try the", "the house specialty is") decide whether a dish is
/// singled out at all. Apple's on-device language model picks out the dish's
/// exact name, which rules alone cut in the wrong place about a quarter of
/// the time. The model's answer counts only if it appears word for word
/// inside a cue's phrase, isn't the room, a drink or a cuisine, and is food
/// by meaning, so it can't invent a dish. With no cue, or without the model,
/// no dish is named rather than a guessed one.
/// `docs/engineering/restaurant-recommendations-2026-12.md` has the
/// measurements.
enum SignatureDishFinder {
    /// The dish the editors single out in `description`, or nil.
    static func dish(
        in description: String,
        using suggester: any SignatureDishSuggesting,
        foodCheck: FoodWordCheck = .shared
    ) async -> String? {
        let text = Self.withoutGlosses(description)
        let phrases = Self.cuePhrases(in: text)
        guard !phrases.isEmpty, let answer = await suggester.suggestDish(in: text) else { return nil }
        return Self.validated(answer, within: phrases, foodCheck: foodCheck)
    }

    /// Whether `description` singles out a dish at all, which decides whether
    /// the model is asked.
    static func singlesOutADish(_ description: String) -> Bool {
        !self.cuePhrases(in: self.withoutGlosses(description)).isEmpty
    }

    /// The model's answer, cleaned, if it falls inside one of the editors'
    /// cue phrases and passes every check.
    static func validated(_ answer: String, within phrases: [String], foodCheck: FoodWordCheck = .shared) -> String? {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              phrases.contains(where: { $0.localizedCaseInsensitiveContains(trimmed) }),
              let dish = Self.cleaned(trimmed),
              foodCheck.containsFood(dish) == true
        else { return nil }
        return dish
    }

    /// The text after each cue, up to the next punctuation.
    static func cuePhrases(in text: String) -> [String] {
        let range = NSRange(text.startIndex..., in: text)
        return Self.cues.flatMap { cue in
            cue.matches(in: text, range: range).compactMap { match in
                Range(match.range(withName: "dish"), in: text).map { String(text[$0]) }
            }
        }
    }

    /// Glosses such as "matcha (green tea) parfait" would split a name.
    private static func withoutGlosses(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
    }

    // MARK: - Cues

    /// The phrases editors use to single out a dish.
    ///
    /// "The best X in town" is left out on purpose: on guides the rules
    /// weren't tuned on, it named the kind of place ("the best diner") far
    /// more often than a dish.
    private static let cues: [NSRegularExpression] = [
        #"\b(?:best|well)[ -]known for (?:its|their|the) (?<dish>[^.,;:!?()]+)"#,
        #"\b(?:famous|renowned|known|noted|celebrated|popular|loved|praised) for (?:its |their |the )?(?<dish>[^.,;:!?()]+)"#,
        #"\b(?:house|their|its|the) special(?:i?ty|ities|ties),? (?:is |are )?(?:the )?(?<dish>[^.,;:!?()]+)"#,
        #"\bspeciali[sz](?:es|ing) in (?<dish>[^.,;:!?()]+)"#,
        #"\bsignature (?<dish>[^.,;:!?()]+)"#,
        #"\b(?:try|order|get|go with|go for) (?:the|their|its) (?<dish>[^.,;:!?()]+)"#,
        #"\bmust[ -]try (?:is |are )?(?:the )?(?<dish>[^.,;:!?()]+)"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    // MARK: - Cleaning

    private static func cleaned(_ raw: String) -> String? {
        var dish = raw.trimmingCharacters(in: .whitespaces)

        // "shrimp and avocado salad" is one dish, so a short "and" phrase
        // that ends in a dish's main word stays whole, while "pasta and
        // pizza" names two and keeps the first.
        if let whole = Self.compoundDish(in: dish) {
            dish = whole
        } else if let cut = dish.range(of: Self.phraseEnd, options: [.regularExpression, .caseInsensitive]) {
            dish = String(dish[..<cut.lowerBound])
        }

        for _ in 0 ..< 3 {
            dish = dish.replacingOccurrences(
                of: Self.leadingPraise,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        if let dash = dish.range(of: " - ") ?? dish.range(of: " – ") {
            dish = String(dish[..<dash.lowerBound])
        }
        dish = dish.filter { !"\"“”«»".contains($0) }.trimmingCharacters(in: CharacterSet(charactersIn: " '‘’"))

        let words = dish.split(separator: " ").map { $0.lowercased() }
        guard let first = words.first, let last = words.last,
              (1 ... 5).contains(words.count),
              first.first?.isLetter == true,
              !dish.contains(where: \.isNumber)
        else { return nil }
        if words.contains(where: Self.vagueWords.contains) || Self.praiseWords
            .contains(dish.lowercased()) { return nil }
        if Self.notADish.contains(dish.lowercased()) || Self.notADish.contains(last) { return nil }
        if Self.isDrink(words) { return nil }
        if Self.isCuisineName(dish) { return nil }

        return dish.prefix(1).uppercased() + dish.dropFirst()
    }

    /// A kind of cooking rather than a dish, such as "Indian" or "Pakistani",
    /// told from a dish such as "Kebab" by how nationality words end.
    private static func isCuisineName(_ dish: String) -> Bool {
        if RestaurantCuisine.allCases.contains(where: { $0.label.caseInsensitiveCompare(dish) == .orderedSame }) {
            return true
        }
        guard !dish.contains(" "), dish.first?.isUppercase == true,
              let label = RestaurantCuisineVocabulary.label(for: dish),
              label.caseInsensitiveCompare(dish) != .orderedSame,
              RestaurantCuisine.allCases.contains(where: { $0.category == .world && $0.label == label })
        else { return false }
        return dish.lowercased().range(of: #"(?:an|ese|ish|i)$"#, options: .regularExpression) != nil
    }

    private static func compoundDish(in phrase: String) -> String? {
        let parts = phrase.components(separatedBy: " and ")
        guard parts.count >= 2 else { return nil }
        let before = parts[0].split(separator: " ")
        let after = parts[1].split(separator: " ")
        guard (1 ... 2).contains(before.count), (1 ... 3).contains(after.count),
              let firstHead = before.last.map({ Self.singular(String($0)) }),
              let secondHead = after.last.map({ Self.singular(String($0)) }),
              Self.dishHeads.contains(secondHead), !Self.dishHeads.contains(firstHead)
        else { return nil }
        return "\(parts[0]) and \(parts[1].split(separator: " ").joined(separator: " "))"
    }

    private static func isDrink(_ words: [String]) -> Bool {
        let tail = words.suffix(2).map(Self.singular)
        if let last = tail.last, Self.drinkHeads.contains(last) { return true }
        return tail.count == 2 && Self.drinkHeads.contains(tail[0]) && !Self.dishHeads.contains(tail[1])
    }

    private static func singular(_ word: String) -> String {
        if word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        return word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word
    }

    /// Where the dish's name ends and the editor's sentence carries on.
    private static let phraseEnd =
        #"(?:^|\s+)\b(?:and|or|which|that|with|served|in town|in the city|for|at|if|while|but|as|is|are|was|were)\b"#

    /// Praise, size and course words editors put before a dish's name.
    private static let praiseWords: [String] = [
        "delicious", "excellent", "great", "tasty", "famous", "best", "fresh", "very", "really", "amazing",
        "wonderful", "superb", "incredible", "fantastic", "good", "lovely", "legendary", "renowned",
        "enormous", "huge", "big", "giant", "generous", "creative", "appetizer", "appetiser", "starter",
        "their", "its", "the", "a", "an", "traditional", "signature", "exquisite", "classic"
    ]
    private static let leadingPraise = "^(?:" + Self.praiseWords.joined(separator: "|") + #")\s+"#

    /// The last word of a dish's name, for telling one compound dish from two.
    private static let dishHeads: Set<String> = [
        "salad", "soup", "pie", "sandwich", "curry", "noodle", "rice", "cake", "roll", "tart", "stew",
        "burger", "pizza", "pasta", "dumpling", "bun", "taco", "wrap", "bowl", "platter", "chip", "cheese"
    ]

    private static let drinkHeads: Set<String> = [
        "tea", "chai", "shake", "milkshake", "lassi", "lemonade", "coffee", "juice", "smoothie", "beer",
        "wine", "cocktail", "sour", "latte", "chocolate", "espresso", "cappuccino", "soda", "margarita",
        "mojito", "sake"
    ]

    /// Words for a kind of food or a quantity rather than a dish.
    private static let vagueWords: Set<String> = [
        "such", "many", "several", "various", "other", "some", "variety", "selection", "range", "choice",
        "best", "of", "lots"
    ]

    /// What editors praise that isn't a dish: the room, the people, a meal
    /// time or a broad kind of food.
    private static let notADish: Set<String> = [
        "food", "foods", "service", "staff", "atmosphere", "ambience", "ambiance", "view", "views",
        "terrace", "location", "prices", "price", "value", "music", "decor", "place", "places",
        "places to eat", "restaurant", "restaurants", "cuisine", "menu", "menus", "menu of the day",
        "wine list", "experience", "spot", "bar", "café", "cafe", "options", "dishes", "dish", "meal",
        "meals", "quality", "portions", "interior", "garden", "setting", "specialities", "specialties",
        "gelateria", "gelaterie", "things", "stuff", "one", "ones", "drinks", "people", "locals",
        "crowd", "queue", "line", "breakfast", "breakfasts", "lunch", "lunches", "dinner", "dinners",
        "brunch", "snacks", "eats", "cheap eats", "meat", "seafood", "fare", "cooking", "produce",
        "specials", "delicacies", "gastronomy", "items", "sweets", "desserts", "pastries", "baked goods",
        "sauce", "sauces", "condiments", "ingredients", "soul food", "tasting menu"
    ]
}

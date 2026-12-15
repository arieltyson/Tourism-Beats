import NaturalLanguage
import Synchronization

// MARK: - FoodWordCheck

/// Tells a dish's name from other praise, such as "vintage charm", using the
/// meaning of its words in Apple's on-device English word embedding.
///
/// A word counts as food when it sits close to one of a few food words in
/// that embedding, such as "meat", "soup" or "pastry". A word the embedding
/// doesn't know at all, such as "tafelspitz" or "manduguk", is nearly always
/// a local dish's own name, so it counts too.
final class FoodWordCheck: Sendable {
    static let shared = FoodWordCheck()

    /// The embedding's cosine distance below which a word is close enough to
    /// food. Measured on guide text: food words such as "noodles" (0.52),
    /// "steak" (0.76) and "carpaccio" (0.87) fall under it, and words such
    /// as "charm" (1.02), "establishment" (1.15) and "service" (1.27) above.
    static let foodDistance = 1.0

    private static let anchors = [
        "food", "dish", "meat", "fish", "dessert", "soup", "bread", "vegetable", "fruit", "cheese",
        "noodle", "pastry", "seafood", "sandwich", "sweet"
    ]

    /// The embedding isn't safe to share across threads, so one caller uses
    /// it at a time.
    private let embedding: Mutex<NLEmbedding?>

    init(embedding: sending NLEmbedding? = NLEmbedding.wordEmbedding(for: .english)) {
        self.embedding = Mutex(embedding)
    }

    /// Whether the check can run; without the embedding no dish is named,
    /// because the rules alone are right too rarely to show.
    var isAvailable: Bool {
        self.embedding.withLock { $0 != nil }
    }

    /// Whether any word in `phrase` is food, or nil when the check can't run.
    func containsFood(_ phrase: String) -> Bool? {
        self.embedding.withLock { embedding in
            guard let embedding else { return nil }
            let words = phrase.lowercased()
                .split { !$0.isLetter }
                .map(String.init)
                .filter { $0.count > 2 }
            return words.contains { word in
                guard embedding.contains(word) else { return true }
                return Self.anchors.contains { anchor in
                    anchor != word && embedding.distance(between: word, and: anchor) < Self.foodDistance
                }
            }
        }
    }
}

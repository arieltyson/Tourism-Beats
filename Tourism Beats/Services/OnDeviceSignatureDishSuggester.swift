import Foundation
import FoundationModels
import OSLog

// MARK: - OnDeviceSignatureDishSuggester

/// Asks Apple's on-device language model which dish a guide's description
/// recommends. Nothing leaves the device, and without Apple Intelligence it
/// suggests nothing, so no dish is shown.
struct OnDeviceSignatureDishSuggester: SignatureDishSuggesting {
    private static let instructions = """
    You read one restaurant's description from a travel guide.
    Find the single dish or food the writer recommends most, or says the restaurant is famous or known for.
    Copy that dish's name exactly as it is written in the description, with no praise words and nothing else.
    A drink, a cuisine, a meal time, the service, the atmosphere or the restaurant itself is not a dish.
    If the description recommends no specific dish, answer with an empty string.
    """

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "SignatureDishSuggester"
    )

    func suggestDish(in description: String) async -> String? {
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        let session = LanguageModelSession(instructions: Self.instructions)
        do {
            let response = try await session.respond(
                to: "Description: \(description)",
                generating: GeneratedSignatureDish.self,
                options: GenerationOptions(samplingMode: .greedy)
            )
            let dish = response.content.dish.trimmingCharacters(in: .whitespacesAndNewlines)
            return dish.isEmpty ? nil : dish
        } catch {
            Self.logger.info("Dish suggestion skipped: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

// MARK: - GeneratedSignatureDish

/// The on-device model's answer.
@Generable
struct GeneratedSignatureDish {
    @Guide(
        description: "The recommended dish's name copied exactly from the description, or an empty string if it recommends no specific dish"
    )
    var dish: String
}

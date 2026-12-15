import Foundation

// MARK: - SignatureDishSuggesting

/// Reads a restaurant's description and names the dish it recommends, which
/// `SignatureDishFinder` then checks against the description.
protocol SignatureDishSuggesting: Sendable {
    func suggestDish(in description: String) async -> String?
}

import Foundation
import OSLog
import Translation

// MARK: - OnDeviceTranslator

/// Translates a few sentences into English on the device, with Apple's
/// Translation framework, so nothing is sent anywhere. It translates only
/// when the person already has the language installed, because installing
/// one needs their consent on screen.
enum OnDeviceTranslator {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "TourismBeats",
        category: "OnDeviceTranslator"
    )

    /// The texts in English, in the same order, or nil when the language
    /// isn't installed or translation fails.
    @Sendable
    static func english(_ texts: [String], from language: String) async -> [String]? {
        let source = Locale.Language(identifier: language)
        let english = Locale.Language(identifier: "en")
        guard await LanguageAvailability().status(from: source, to: english) == .installed else { return nil }

        let session = TranslationSession(installedSource: source, target: english)
        let requests = texts.enumerated().map { index, text in
            TranslationSession.Request(sourceText: text, clientIdentifier: String(index))
        }
        do {
            let responses = try await session.translations(from: requests)
            let byIndex = Dictionary(responses.compactMap { response in
                response.clientIdentifier.flatMap(Int.init).map { ($0, response.targetText) }
            }) { first, _ in first }
            let translated = texts.indices.compactMap { byIndex[$0] }
            return translated.count == texts.count ? translated : nil
        } catch {
            Self.logger
                .info(
                    "Translation from \(language, privacy: .public) failed: \(error.localizedDescription, privacy: .public)"
                )
            return nil
        }
    }
}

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

    @Sendable
    static func english(_ text: String, from language: String) async -> String? {
        let source = Locale.Language(identifier: language)
        let english = Locale.Language(identifier: "en")
        guard await LanguageAvailability().status(from: source, to: english) == .installed else { return nil }

        let session = TranslationSession(installedSource: source, target: english)
        do {
            return try await session.translate(text).targetText
        } catch {
            Self.logger
                .info(
                    "Translation from \(language, privacy: .public) failed: \(error.localizedDescription, privacy: .public)"
                )
            return nil
        }
    }
}

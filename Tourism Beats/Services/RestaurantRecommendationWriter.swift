import Foundation

// MARK: - RestaurantRecommendationWriter

/// Writes the "Why It's Recommended" text: at most three full sentences of
/// what sets a restaurant apart, from what a travel guide's editors wrote
/// about it and the awards it holds.
///
/// It never says a restaurant is popular, because every restaurant in the
/// list already is, and when there's nothing specific to say it says
/// nothing. Concise text was 58% more usable than a promotional version in
/// Morkes and Nielsen's 1997 study of how people read online.
enum RestaurantRecommendationWriter {
    static let maximumSentences = 3
    /// About three lines of body text on an iPhone, at roughly 42 characters
    /// a line. A second sentence is kept only if both fit, so the card stays
    /// at two or three lines.
    static let maximumGuideCharacters = 150

    /// The recommendation, or nil when nothing sets the restaurant apart.
    static func recommendation(guideDescription: String?, michelinStars: Int?, awards: [String]) -> String? {
        var sentences = Self.guideSentences(from: guideDescription)
        if let award = Self.awardSentence(michelinStars: michelinStars, awards: awards) {
            sentences = Array(sentences.prefix(Self.maximumSentences - 1)) + [award]
        }
        let chosen = sentences.prefix(Self.maximumSentences)
        return chosen.isEmpty ? nil : chosen.joined(separator: " ")
    }

    // MARK: - The guide

    /// The editors' own sentences, without prices, opening hours or
    /// directions, which the page's links already cover, and without
    /// fragments too short to be a sentence.
    static func guideSentences(from description: String?) -> [String] {
        guard let description, !description.isEmpty else { return [] }
        var kept: [String] = []
        var length = 0
        for sentence in Self.sentences(in: description) where Self.isWorthKeeping(sentence) {
            let capitalised = sentence.prefix(1).uppercased() + sentence.dropFirst()
            guard kept.isEmpty || length + capitalised.count <= Self.maximumGuideCharacters else { break }
            kept.append(capitalised)
            length += capitalised.count
            if kept.count == 2 || length >= Self.maximumGuideCharacters { break }
        }
        return kept
    }

    private static func sentences(in text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .localized]) { substring, _, _, _ in
            guard let sentence = substring?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !sentence.isEmpty else { return }
            result.append(sentence)
        }
        return result.map { sentence in
            // A guide sentence sometimes ends without a full stop.
            sentence.last.map { ".!?".contains($0) } == true ? sentence : sentence + "."
        }
    }

    /// A sentence longer than this runs past three lines on its own.
    static let longestSentence = 150

    private static func isWorthKeeping(_ sentence: String) -> Bool {
        let words = sentence.split(whereSeparator: \.isWhitespace)
        guard words.count >= 4, sentence.count <= Self.longestSentence else { return false }
        return sentence.range(of: Self.logistics, options: [.regularExpression, .caseInsensitive]) == nil
    }

    /// Prices, hours, directions and facilities, which say how to visit
    /// rather than why.
    private static let logistics = [
        #"[€$£¥₹₩₺]"#, #"\b\d+\s?(?:am|pm)\b"#, #"\b(?:costs?|priced?|prices)\b"#,
        #"\bwi-?fi\b"#, #"\b(?:open|opens|closed|closes) (?:on|from|until|daily|every)\b"#,
        #"\b(?:reservations?|book ahead|booking)\b"#, #"\b(?:another|second) (?:location|branch|outlet)\b"#,
        #"\b(?:floor|corner of|next to|opposite|around the corner)\b"#
    ].joined(separator: "|")

    // MARK: - Awards

    static func awardSentence(michelinStars: Int?, awards: [String]) -> String? {
        if let stars = michelinStars, (1 ... 3).contains(stars) {
            let count = ["one", "two", "three"][stars - 1]
            return "It holds \(count) Michelin \(stars == 1 ? "star" : "stars")."
        }
        if awards.contains(where: { $0.localizedCaseInsensitiveContains("Bib Gourmand") }) {
            return "The Michelin Guide awards it a Bib Gourmand for good food at a fair price."
        }
        if let award = awards.first(where: { !$0.localizedCaseInsensitiveContains("Michelin") }) {
            return "It has received the \(award)."
        }
        if awards.contains(where: { $0.localizedCaseInsensitiveContains("Michelin") }) {
            return "It is recognised in the Michelin Guide."
        }
        return nil
    }
}

import Foundation
import NaturalLanguage

// MARK: - RestaurantRecommendation

/// What the "Why It's Recommended" card says, and which sources it quotes,
/// so each can be credited.
struct RestaurantRecommendation: Sendable, Equatable {
    let text: String
    let quotesWikipedia: Bool
    let quotesGuide: Bool
}

// MARK: - RestaurantRecommendationWriter

/// Writes the "Why It's Recommended" text: at most three full sentences of
/// what sets a restaurant apart.
///
/// It draws, in order, on the opening of the restaurant's Wikipedia article,
/// which is written to be objective, on what the city's travel guide editors
/// wrote, and on the awards it holds. Objective text was 27% more usable and
/// concise text 58% more usable than promotional text in Morkes and
/// Nielsen's 1997 study of how people read online. It never says a
/// restaurant is popular, because every restaurant in the list is, and it
/// leaves out sentences that only repeat the name, cuisine and city, that
/// name a member of staff, or that depend on the day, which go stale.
enum RestaurantRecommendationWriter {
    static let maximumSentences = 3
    /// About four lines of body text on an iPhone, at roughly 42 characters
    /// a line, so the card stays short while a real fact fits.
    static let maximumCharacters = 200

    /// What the writer knows about one restaurant.
    struct Facts: Sendable {
        var name: String
        var city: String
        var country: String = ""
        var cuisine: String?
        var wikipediaLead: String?
        var guideDescription: String?
        var michelinStars: Int?
        var awards: [String] = []
    }

    private enum Source {
        case wikipedia, guide, award
    }

    /// The recommendation, or nil when nothing sets the restaurant apart.
    static func recommendation(for facts: Facts) -> RestaurantRecommendation? {
        var picked: [(sentence: String, source: Source)] =
            Self.mostTelling(Self.usefulSentences(in: facts.wikipediaLead, facts: facts)).map { ($0, .wikipedia) }
                + Self.mostTelling(Self.usefulSentences(in: facts.guideDescription, facts: facts)).map { ($0, .guide) }

        let mentionsAward = picked.contains { $0.sentence.range(
            of: #"\b(?:michelin|award)"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil }
        if !mentionsAward, let award = Self.awardSentence(michelinStars: facts.michelinStars, awards: facts.awards) {
            // An award is the strongest single fact, so it stays while other
            // sentences make room for it.
            picked.append((award, .award))
        }

        func length(_ list: [(sentence: String, source: Source)]) -> Int {
            list.reduce(0) { $0 + $1.sentence.count + 1 }
        }
        while picked.count > 1, picked.count > Self.maximumSentences || length(picked) > Self.maximumCharacters + 1,
              let last = picked.lastIndex(where: { $0.source != .award })
        {
            picked.remove(at: last)
        }

        guard !picked.isEmpty else { return nil }
        return RestaurantRecommendation(
            text: picked.map(\.sentence).joined(separator: " "),
            quotesWikipedia: picked.contains { $0.source == .wikipedia },
            quotesGuide: picked.contains { $0.source == .guide }
        )
    }

    // MARK: - Sentences

    /// The two sentences that say most about why the restaurant stands out,
    /// in their original order. One that names an award, a ranking, a chef or
    /// what it is known for is chosen over one that gives an address, and
    /// when only one fits, it is the one kept.
    static func mostTelling(_ sentences: [String]) -> [String] {
        let ranked = sentences.enumerated().sorted { lhs, rhs in
            let lhsTells = Self.tellsWhy(lhs.element), rhsTells = Self.tellsWhy(rhs.element)
            return lhsTells != rhsTells ? lhsTells : lhs.offset < rhs.offset
        }
        let chosen = Array(ranked.prefix(2))
        guard chosen.reduce(0, { $0 + $1.element.count + 1 }) <= Self.maximumCharacters + 1 else {
            return Array(chosen.prefix(1).map(\.element))
        }
        return chosen.sorted { $0.offset < $1.offset }.map(\.element)
    }

    private static func tellsWhy(_ sentence: String) -> Bool {
        sentence.range(of: self.distinction, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static let distinction =
        #"\b(?:michelin|award|ranked|best|chef|founded|known for|famous|signature|speciali[sz]|first|oldest|pioneer|invented|acclaimed)"#

    /// The sentences in `text` worth reading: full, specific and lasting.
    static func usefulSentences(in text: String?, facts: Facts) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        return Self.sentences(in: text)
            .filter { Self.isWorthKeeping($0, facts: facts) }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    private static func sentences(in text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .localized]) { substring, _, _, _ in
            guard let sentence = substring?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !sentence.isEmpty else { return }
            // A guide sentence sometimes ends without a full stop.
            result.append(sentence.last.map { ".!?".contains($0) } == true ? sentence : sentence + ".")
        }
        return result
    }

    static func isWorthKeeping(_ sentence: String, facts: Facts) -> Bool {
        let words = sentence.split(whereSeparator: \.isWhitespace)
        guard words.count >= 4, sentence.count <= Self.maximumCharacters else { return false }
        if sentence.range(of: Self.perishableOrPractical, options: [.regularExpression, .caseInsensitive]) != nil {
            return false
        }
        return Self.saysMoreThanTheHeader(sentence, facts: facts) && !Self.namesStaff(sentence)
    }

    /// Prices, hours, days, directions and facilities, which say how or when
    /// to visit rather than why, and which go stale.
    private static let perishableOrPractical = [
        #"[€$£¥₹₩₺]"#, #"\b\d+\s?(?:am|pm)\b"#, #"\b(?:costs?|priced?|prices)\b"#,
        #"\bwi-?fi\b"#, #"\b(?:open|opens|closed|closes) (?:on|from|until|daily|every)\b"#,
        #"\b(?:reservations?|book ahead|booking)\b"#, #"\b(?:another|second) (?:location|branch|outlet)\b"#,
        #"\b(?:floor|corner of|next to|opposite|around the corner)\b"#,
        #"\b(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s?\b"#,
        #"\b(?:weekends?|weekdays?|tonight|nowadays|currently|recently)\b"#
    ].joined(separator: "|")

    /// Whether the sentence says something the page's header doesn't
    /// already show: the name, the cuisine and the city.
    static func saysMoreThanTheHeader(_ sentence: String, facts: Facts) -> Bool {
        let known = Set(
            ([facts.name, facts.city, facts.country, facts.cuisine ?? ""] + Self.headerWords)
                .joined(separator: " ")
                .lowercased()
                .split { !$0.isLetter }
                .map(String.init)
        )
        let informative = sentence.lowercased()
            .split { !$0.isLetter }
            .map(String.init)
            .filter { $0.count > 2 && !known.contains($0) }
        return informative.count >= 3
    }

    private static let headerWords = [
        "the", "and", "restaurant", "restaurants", "restaurante", "ristorante", "located", "situated", "based",
        "cuisine",
        "serving",
        "serves", "food", "city", "town", "area", "district", "that", "this", "with", "its", "was", "has",
        "are", "for", "from", "which", "also", "state", "country", "neighborhood", "neighbourhood"
    ]

    /// Whether the sentence names a person other than a chef, owner or
    /// founder, such as a waiter to ask for, who may have moved on.
    static func namesStaff(_ sentence: String) -> Bool {
        if sentence.range(of: self.peopleWorthNaming, options: [.regularExpression, .caseInsensitive]) != nil {
            return false
        }
        // The tagger misses a lone first name in a short sentence, so the
        // ways a guide points at one person are checked as well.
        if sentence.range(of: self.pointsAtAPerson, options: .regularExpression) != nil {
            return true
        }
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = sentence
        var namesPerson = false
        tagger.enumerateTags(
            in: sentence.startIndex ..< sentence.endIndex,
            unit: .word,
            scheme: .nameType,
            options: [.omitWhitespace, .omitPunctuation, .joinNames]
        ) { tag, _ in
            if tag == .personalName { namesPerson = true }
            return !namesPerson
        }
        return namesPerson
    }

    private static let pointsAtAPerson =
        #"(?i:\b(?:waiter|waitress|server|bartender|barman|barmaid|hostess)\b)|\b(?:[Aa]sk for|[Ww]hen|[Ii]f) \p{Lu}\p{Ll}+\b(?: is| works| serves)?"#

    private static let peopleWorthNaming =
        #"\b(?:chef|cook|owner|owned|founder|founded|opened|run by|created|established|proprietor|restaurateur)\b"#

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

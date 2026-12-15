import Foundation

// MARK: - CityLookupKey

/// How bundled city data is matched to a city, whatever the accents, case or
/// punctuation in either name.
///
/// A key is "CITY|COUNTRYCODE", or "CITY|AREA|COUNTRYCODE" for a row that
/// names its state or province, which tells apart cities in one country that
/// share a name, such as Portland, Maine and Portland, Oregon.
enum CityLookupKey {
    static func make(city: String, administrativeArea: String?, countryCode: String) -> String {
        let names = [city, administrativeArea].compactMap(\.self).map(Self.normalized)
        return (names + [countryCode.uppercased()]).joined(separator: "|")
    }

    /// The keys to try for a city, most specific first, so a city whose row
    /// names no state is still found by its name alone.
    static func candidates(city: String, administrativeArea: String?, countryCode: String) -> [String] {
        let general = Self.make(city: city, administrativeArea: nil, countryCode: countryCode)
        guard let administrativeArea else { return [general] }
        return [Self.make(city: city, administrativeArea: administrativeArea, countryCode: countryCode), general]
    }

    private static func normalized(_ name: String) -> String {
        let folded = name.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: .current
        )
        let tokens = folded.unicodeScalars.split { scalar in
            !CharacterSet.alphanumerics.contains(scalar)
        }
        return tokens.map(String.init).joined(separator: " ").uppercased()
    }
}

import Foundation
import Testing
@testable import Tourism_Beats

struct CityThumbnailStoreTests {
    /// Must match `file_name` in `Scripts/generate_city_thumbnails.py`.
    @Test func resourceNameMatchesTheGeneratorScript() throws {
        let url = try #require(URL(string: "https://upload.wikimedia.org/wikipedia/commons/2/29/x.jpg"))
        #expect(CityThumbnailStore.resourceName(for: url) == "city-thumbnail-fa07ad3f7cdf40b0")
    }

    @Test func everyBundledCityHasAThumbnail() throws {
        let file = try #require(Bundle.main.url(forResource: "cities", withExtension: "json"))
        let cities = try JSONDecoder().decode([BundledCity].self, from: Data(contentsOf: file))
        let missing = cities.filter { CityThumbnailStore.shared.thumbnail(for: $0.imageURL) == nil }
        #expect(missing.isEmpty, "No thumbnail for \(missing.map(\.name))")
    }

    private struct BundledCity: Decodable {
        let name: String
        let imageURL: URL
    }
}

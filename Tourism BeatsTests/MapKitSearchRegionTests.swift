import MapKit
import Testing
@testable import Tourism_Beats

// MARK: - MapKitSearchRegionTests

/// Apple Maps treats a search's region as a hint and favours places near the
/// person, so a city near them came back with their own neighbourhood's
/// places. Every city search holds Apple Maps to the city's area.
@MainActor
struct MapKitSearchRegionTests {
    private static let victoria = CityModel(
        id: "victoria-ca",
        name: "Victoria",
        country: CountryModel(name: "Canada", code: "CA", flag: "🇨🇦"),
        imageURL: URL(string: "https://example.com/victoria.jpg")!,
        coordinate: CLLocationCoordinate2D(latitude: 48.4284, longitude: -123.3656),
        timeZoneIdentifier: "America/Vancouver"
    )

    @Test func restaurantSearchesStayInTheCity() {
        let request = CityRestaurantService.searchRequest(for: Self.victoria, query: "restaurants")

        #expect(request.regionPriority == .required)
        #expect(request.region.center.latitude == 48.4284)
        #expect(request.naturalLanguageQuery == "restaurants")
    }

    @Test func activitySearchesStayInTheCity() {
        let request = CityActivityService.searchRequest(for: Self.victoria, query: "tourist attractions")

        #expect(request.regionPriority == .required)
        #expect(request.region.center.longitude == -123.3656)
    }
}

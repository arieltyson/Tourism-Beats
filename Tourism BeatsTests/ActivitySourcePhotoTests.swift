import Foundation
import Testing
@testable import Tourism_Beats

/// The photos Wikivoyage, OpenStreetMap and Wikidata send with a place, which
/// the activity guide used to drop.
struct ActivitySourcePhotoTests {
    private static let riffelberg = "https://commons.wikimedia.org/wiki/Special:FilePath/Kapelle_Riffelberg.jpg?width=1280"

    // MARK: Commons files

    @Test(arguments: [
        "File:Kapelle Riffelberg.jpg",
        "file:Kapelle Riffelberg.jpg",
        "Image:Kapelle_Riffelberg.jpg",
        "Kapelle Riffelberg.jpg",
        "  File:Kapelle Riffelberg.jpg  ",
        "https://commons.wikimedia.org/wiki/File:Kapelle_Riffelberg.jpg",
        "https://upload.wikimedia.org/wikipedia/commons/a/ab/Kapelle_Riffelberg.jpg"
    ])
    func acceptsEveryWayASourceNamesOneCommonsPhoto(value: String) {
        #expect(WikimediaImageURL.commonsFile(value)?.absoluteString == Self.riffelberg)
    }

    @Test(arguments: [
        "Category:Riffelberg",
        "File:Zermatt map.svg",
        "File:One.jpg;File:Two.jpg",
        "https://example.com/photos/riffelberg.jpg",
        "https://commons.wikimedia.org/wiki/Category:Riffelberg",
        "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Kapelle.jpg/320px-Kapelle.jpg",
        "File:",
        ""
    ])
    func refusesAnythingThatIsNotOnePhotoOnCommons(value: String) {
        #expect(WikimediaImageURL.commonsFile(value) == nil)
    }

    @Test func keepsCharactersThatNeedEncodingInTheFileName() {
        let url = WikimediaImageURL.commonsFile("File:Église Saint-Mauritius (Zermatt).jpg")
        #expect(url?.absoluteString == "https://commons.wikimedia.org/wiki/Special:FilePath/%C3%89glise_Saint-Mauritius_(Zermatt).jpg?width=1280")
    }

    // MARK: Wikivoyage

    @Test func aWikivoyageListingKeepsItsPhoto() throws {
        let wikitext = """
        ==See==
        * {{see
        | name=Kapelle Riffelberg
        | image=Kapelle Riffelberg.jpg
        | wikidata=Q123
        | content=A small chapel above Zermatt.
        }}
        """

        let activity = try #require(
            WikivoyageActivityGuideParser().activities(from: wikitext, guidePageTitle: "Zermatt", topSectionTitle: "See").first
        )

        #expect(activity.imageURL?.absoluteString == Self.riffelberg)
    }

    // MARK: OpenStreetMap

    @Test func anOpenStreetMapPlaceKeepsTheCommonsPhotoItsMapperAttached() throws {
        let elements = try Self.overpassElements([
            #"{"type":"node","lat":46.0,"lon":7.7,"tags":{"name":"Kapelle Riffelberg","amenity":"place_of_worship","wikimedia_commons":"File:Kapelle Riffelberg.jpg"}}"#,
            #"{"type":"node","lat":46.1,"lon":7.8,"tags":{"name":"Beresina-Haus","tourism":"attraction","image":"https://example.com/beresina.jpg"}}"#,
            #"{"type":"node","lat":46.2,"lon":7.9,"tags":{"name":"Dossen Glacier Garden","tourism":"attraction","image":"File:Dossen Glacier Garden.jpg"}}"#
        ])

        let pois = CityActivityService.processOverpassElements(elements, cityName: "Zermatt")
        let photos = Dictionary(uniqueKeysWithValues: pois.map { ($0.name, $0.imageURL?.absoluteString) })

        #expect(photos["Kapelle Riffelberg"] == Self.riffelberg)
        #expect(photos["Beresina-Haus"] == .some(nil), "A photo on another host carries no licence to credit")
        #expect(photos["Dossen Glacier Garden"] == "https://commons.wikimedia.org/wiki/Special:FilePath/Dossen_Glacier_Garden.jpg?width=1280")
    }

    @Test func anArticlesLeadImageComesBeforeTheMappersPhoto() throws {
        let elements = try Self.overpassElements([
            #"{"type":"node","lat":46.0,"lon":7.7,"tags":{"name":"Matterhorn Museum","tourism":"museum","wikimedia_commons":"File:Kapelle Riffelberg.jpg"}}"#
        ])
        let poi = try #require(CityActivityService.processOverpassElements(elements, cityName: "Zermatt").first)
        let page = try JSONDecoder().decode(
            Models.WikiPageDetail.self,
            from: Data(#"{"pageid":1,"title":"Matterhorn Museum","thumbnail":{"source":"https://upload.wikimedia.org/wikipedia/commons/thumb/m/mm/Museum.jpg/320px-Museum.jpg","width":320,"height":240}}"#.utf8)
        )

        #expect(CityActivityService.mapPOIToActivity(poi: poi, page: nil).imageURL?.absoluteString == Self.riffelberg)
        #expect(CityActivityService.mapPOIToActivity(poi: poi, page: page).imageURL?.host() == "upload.wikimedia.org")
    }

    // MARK: Wikidata

    @Test func aWikidataPhotoIsAskedForAtDisplayWidth() async {
        let session = StubURLProtocol.session { _ in
            .json(#"{"entities":{"Q123":{"claims":{"P18":[{"mainsnak":{"datavalue":{"value":"Kapelle Riffelberg.jpg"}}}]}}}}"#)
        }
        let service = CityActivityService(session: session)

        let photos = await service.wikidataImageMap(for: ["Q123"])

        #expect(photos["Q123"]?.absoluteString == Self.riffelberg)
    }

    private static func overpassElements(_ json: [String]) throws -> [Models.OverpassElement] {
        let body = #"{"elements":["# + json.joined(separator: ",") + "]}"
        return try JSONDecoder().decode(Models.OverpassResponse.self, from: Data(body.utf8)).elements
    }
}

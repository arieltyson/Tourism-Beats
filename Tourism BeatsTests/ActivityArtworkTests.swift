import Foundation
import Testing
import UIKit
@testable import Tourism_Beats

/// What an activity's card shows, best first, and never a blank card.
struct ActivityArtworkTests {
    private static let photo = URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/Gornergrat.jpg?width=1280")!
    private static let gornergrat = MapPlace(id: "chapel", latitude: 45.9833, longitude: 7.7744)

    @Test func aPhotoComesFirstAndKeepsThePlaceForWhenItFailsToLoad() {
        let artwork = ActivityArtwork(activity: .stub(id: "chapel", name: "Gornergrat", imageURL: Self.photo))

        #expect(artwork == .photo(Self.photo, place: Self.gornergrat))
        #expect(artwork.withoutPhoto(category: "Landmark", kind: .see) == .place(Self.gornergrat))
    }

    @Test func aPlaceWithoutAPhotoShowsAppleViewOfWhereItIs() {
        let artwork = ActivityArtwork(activity: .stub(id: "chapel", name: "Kapelle Riffelberg"))

        #expect(artwork == .place(Self.gornergrat))
    }

    @Test func aPlaceWithNoLocationShowsWhatKindOfPlaceItIs() {
        let activity = CityActivity.stub(id: "walk", name: "Zermatt walking tour", latitude: nil, longitude: nil)

        #expect(ActivityArtwork(activity: activity) == .illustration(systemImage: "building.2.fill"))
    }

    @Test func aPhotoWithNoLocationFallsBackToTheIllustration() {
        let artwork = ActivityArtwork(activity: .stub(id: "walk", name: "Walk", imageURL: Self.photo, latitude: nil, longitude: nil))

        #expect(artwork.withoutPhoto(category: "Museum", kind: .see) == .illustration(systemImage: "building.columns.fill"))
    }

    @Test(arguments: [
        ("Aquarium", CityActivity.Kind.see, "fish.fill"),
        ("Family Aquarium", .do, "fish.fill"),
        ("Art Gallery", .see, "paintpalette.fill"),
        ("Heritage", .see, "building.columns.fill"),
        ("Viewpoint", .see, "mountain.2.fill"),
        ("Gardens", .see, "leaf.fill"),
        ("Sports", .do, "sportscourt.fill"),
        ("Festival", .do, "music.note"),
        ("Experience", .do, "figure.walk"),
        ("Something new", .see, "binoculars.fill")
    ])
    func theIllustrationNamesTheKindOfPlace(category: String, kind: CityActivity.Kind, symbol: String) {
        #expect(ActivityArtwork.systemImage(category: category, kind: kind) == symbol)
    }

    @Test func everySymbolExists() {
        let symbols = ActivityArtwork.symbolsByKeyword.map(\.symbol)
            + [CityActivity.Kind.see.systemImage, CityActivity.Kind.do.systemImage]
        for symbol in symbols {
            #expect(UIImage(systemName: symbol) != nil, "\(symbol) isn't an SF Symbol")
        }
    }
}

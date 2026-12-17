import CoreLocation
import Foundation
import Synchronization
import Testing
@testable import Tourism_Beats

/// The author and licence shown under a Commons photo, as its licence asks.
struct PhotoCreditTests {
    private static let photo = URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/Kapelle_Riffelberg.jpg?width=1280")!
    private static let filePage = URL(string: "https://commons.wikimedia.org/wiki/File:Kapelle_Riffelberg.jpg")!

    private static func metadata(artist: String?, licence: String?) -> String {
        var fields: [String] = []
        if let artist { fields.append(#""Artist":{"value":"\#(artist)"}"#) }
        if let licence { fields.append(#""LicenseShortName":{"value":"\#(licence)"}"#) }
        return #"{"query":{"pages":[{"title":"File:Kapelle Riffelberg.jpg","imageinfo":[{"extmetadata":{"# + fields.joined(separator: ",") + "}}]}]}}"
    }

    @Test(arguments: [
        ("https://commons.wikimedia.org/wiki/Special:FilePath/Kapelle_Riffelberg.jpg?width=1280", "Kapelle_Riffelberg.jpg"),
        ("https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Kapelle_Riffelberg.jpg/1280px-Kapelle_Riffelberg.jpg", "Kapelle_Riffelberg.jpg"),
        ("https://upload.wikimedia.org/wikipedia/commons/a/ab/Kapelle_Riffelberg.jpg", "Kapelle_Riffelberg.jpg"),
        ("https://upload.wikimedia.org/wikipedia/en/a/ab/Poster.jpg", nil),
        ("https://example.com/Kapelle_Riffelberg.jpg", nil)
    ] as [(String, String?)])
    func findsTheCommonsFileBehindADisplayedImage(url: String, file: String?) {
        #expect(WikimediaImageURL.commonsFileName(fromDisplayURL: URL(string: url)!) == file)
    }

    @Test func readsTheAuthorAndLicenceFromTheFilesRecord() async {
        let session = StubURLProtocol.session { request in
            #expect(request.url?.query()?.contains("titles=File:Kapelle_Riffelberg.jpg") == true)
            return .json(Self.metadata(
                artist: #"<a href=\"//commons.wikimedia.org/wiki/User:Alpine\" title=\"User:Alpine\">Alpine &amp; Co</a>"#,
                licence: "CC BY-SA 4.0"
            ))
        }

        let credit = await CommonsPhotoCreditService(session: session).credit(for: Self.photo)

        #expect(credit == PhotoCredit(author: "Alpine & Co", licence: "CC BY-SA 4.0", filePage: Self.filePage))
        #expect(credit?.text == "Photo: Alpine & Co, CC BY-SA 4.0")
    }

    @Test func aFileWithNoAuthorStillCreditsItsLicence() async {
        let session = StubURLProtocol.session { _ in .json(Self.metadata(artist: nil, licence: "Public domain")) }

        let credit = await CommonsPhotoCreditService(session: session).credit(for: Self.photo)

        #expect(credit?.text == "Photo: Public domain")
    }

    @Test func showsNoCreditWhenTheRecordCannotBeRead() async {
        let session = StubURLProtocol.session { _ in .failure(.timedOut) }

        #expect(await CommonsPhotoCreditService(session: session).credit(for: Self.photo) == nil)
    }

    @Test func asksNothingForAnImageThatIsNotOnCommons() async {
        let requests = Mutex(0)
        let session = StubURLProtocol.session { _ in
            requests.withLock { $0 += 1 }
            return .failure(.badURL)
        }

        let credit = await CommonsPhotoCreditService(session: session).credit(for: URL(string: "https://example.com/a.jpg")!)

        #expect(credit == nil)
        #expect(requests.withLock { $0 } == 0)
    }

    @Test func shortensAVeryLongAuthor() {
        let author = CommonsPhotoCreditService.plainText(String(repeating: "Name ", count: 30))
        #expect(author?.count == 60)
        #expect(author?.hasSuffix("…") == true)
    }

    @MainActor
    @Test func theDetailScreenCreditsThePhotoItShows() async {
        let credit = PhotoCredit(author: "Alpine", licence: "CC BY 4.0", filePage: Self.filePage)
        let viewModel = CityActivityDetailViewModel(
            activity: .stub(id: "chapel", name: "Kapelle Riffelberg", imageURL: Self.photo),
            city: CityModel(
                id: "zermatt-ch",
                name: "Zermatt",
                country: CountryModel(name: "Switzerland", code: "CH", flag: "🇨🇭"),
                imageURL: URL(string: "https://example.com/zermatt.jpg")!,
                coordinate: CLLocationCoordinate2D(latitude: 46.02, longitude: 7.75),
                timeZoneIdentifier: "Europe/Zurich"
            ),
            service: NoWikipedia(),
            creditService: StubCreditProvider(credit: credit)
        )

        await viewModel.loadIfNeeded()

        #expect(viewModel.photoCredit == credit)
    }
}

private struct StubCreditProvider: PhotoCreditProviding {
    let credit: PhotoCredit?
    func credit(for _: URL) async -> PhotoCredit? { self.credit }
}

private struct NoWikipedia: WikipediaSummaryProviding {
    func summary(for _: String, near _: WikipediaLookupContext) async -> WikipediaSummary? { nil }
}

import XCTest

// MARK: - ActivityArtworkLookUITests

/// Drives the app to Zermatt's activities, to a place without a photo and to
/// one with a photo, and asks
/// `dev-harness look` to screenshot each, so a change to activity artwork can
/// be seen in light and dark and at large text sizes:
///
/// ```bash
/// dev-harness look --job ios --text accessibility-large -- \
///     -only-testing:"Tourism BeatsUITests/ActivityArtworkLookUITests" -skip-testing:"Tourism BeatsTests"
/// ```
///
/// Skipped unless `dev-harness look` gives it a folder, so ordinary runs
/// never wait on it.
@MainActor
final class ActivityArtworkLookUITests: XCTestCase {
    /// Long enough for a first visit to build Zermatt's guide and for photos
    /// and Apple Maps views to arrive.
    private static let settleTime: TimeInterval = 25

    private nonisolated static var folder: String {
        ProcessInfo.processInfo.environment["LOOK_DIR"] ?? ""
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(Self.folder.isEmpty, "Run through `dev-harness look --job ios` to take the screenshots.")
    }

    func testActivitiesAndAPlace() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-inMemoryStore", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let map = app.buttons.matching(identifier: "Map").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 20), "No Map tab")
        map.tap()
        let field = app.textFields["Search cities or countries"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Zermatt")
        let zermatt = app.buttons["Zermatt, Switzerland"]
        XCTAssertTrue(zermatt.waitForExistence(timeout: 10))
        zermatt.tap()
        // The city's own page first, with its clock and weather.
        Thread.sleep(forTimeInterval: 3)
        try self.look("city")

        let activities = app.buttons["Activities"].firstMatch
        XCTAssertTrue(activities.waitForExistence(timeout: 10), "No Activities page")
        activities.tap()
        let cards = app.buttons.matching(identifier: "ActivityCard")
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 60), "No activity cards")
        Thread.sleep(forTimeInterval: Self.settleTime)
        try self.look("activities")

        cards.element(boundBy: 1).tap()
        Thread.sleep(forTimeInterval: 8)
        try self.look("place")

        // The first card is the guide's best-known place, which nearly always
        // has a photo, so its page shows the photo's credit.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 10))
        cards.element(boundBy: 0).tap()
        Thread.sleep(forTimeInterval: 8)
        try self.look("photo")
    }

    /// Asks `dev-harness look` for screenshots of the screen as it is, and
    /// waits until they're taken.
    private func look(_ name: String) throws {
        let folder = URL(filePath: Self.folder, directoryHint: .isDirectory)
        try Data().write(to: folder.appending(path: "\(name).ready"))
        let done = folder.appending(path: "\(name).done").path(percentEncoded: false)
        let deadline = Date.now.addingTimeInterval(60)
        while !FileManager.default.fileExists(atPath: done), Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: done), "dev-harness look didn't take \(name)")
    }
}

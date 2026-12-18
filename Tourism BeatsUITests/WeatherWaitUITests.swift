import XCTest

// MARK: - WeatherWaitUITests

/// Opens cities the way a person does, so the app's own log records how long
/// each city's weather took to reach its card, which is the wait a person
/// sees. Looking from outside, a UI test checks the screen only every hundred
/// milliseconds or so and can't see the card while the page is still being
/// built, so the timing comes from the app. It runs only when
/// `Scripts/measure_weather.sh --screen` asks for it, because it calls
/// WeatherKit for real.
@MainActor
final class WeatherWaitUITests: XCTestCase {
    private static let cities = [
        "Paris, France", "Medellin, Colombia", "Kyoto, Japan", "Zermatt, Switzerland",
        "Cape Town, South Africa", "Reykjavik, Iceland", "Lima, Peru", "Hanoi, Vietnam"
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(
            ProcessInfo.processInfo.environment["MEASURE_WEATHER_SCREEN"] != "1",
            "Run through Scripts/measure_weather.sh --screen."
        )
    }

    func testWeatherWait() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-inMemoryStore", "-recordWeatherTimings", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let map = app.buttons.matching(identifier: "Map").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 20), "No Map tab")
        map.tap()

        for name in Self.cities {
            let field = app.textFields["Search cities or countries"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            field.typeText(String(name.prefix { $0 != "," }))
            let result = app.buttons[name]
            XCTAssertTrue(result.waitForExistence(timeout: 10), "No result for \(name)")

            result.tap()
            // The app logs when the weather reaches the card, which the
            // script reads afterwards, so the test only has to wait.
            Thread.sleep(forTimeInterval: 5)
            print("WEATHER_SCREEN opened city=\(name)")

            app.navigationBars.buttons.firstMatch.tap()
            // Deleting the text works whether or not the field shows a clear button.
            if field.waitForExistence(timeout: 10), let text = field.value as? String, !text.isEmpty,
               text != "Search cities or countries"
            {
                field.tap()
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count))
            }
        }
    }
}

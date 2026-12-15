import XCTest

/// The tour of the app: found again behind the `i` of a home screen, and walked through to its end.
final class OnboardingTests: XCTestCase {
    @MainActor
    func testTheTourOpensFromTheGuideAndEndsOnTheForecast() {
        let app = XCUIApplication()
        var arguments = ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES", "-when", "all"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")

        app.buttons["How it works"].firstMatch.tap()
        let tour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take me through it'")).firstMatch
        XCTAssertTrue(tour.waitForExistence(timeout: 5), "the guide does not offer the tour")
        tour.tap()
        XCTAssertTrue(app.staticTexts["Know when it is worth the trip."].waitForExistence(timeout: 8), "the tour did not open")

        // seven screens: what the app is, four questions, and what is on a place's screen
        for title in ["How should it look?", "What do you ride?", "Which are yours?", "What do you mainly want to see in your feed?",
                      "Which place should that card be about?", "Open a place and the whole day is there."] {
            app.buttons["Next"].tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "the tour did not come to \u{201C}\(title)\u{201D}")
        }
        app.buttons["Show me the forecast"].tap()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 8), "the tour did not end on the forecast")
        XCTAssertFalse(app.staticTexts["Open a place and the whole day is there."].exists, "the tour is still up")
    }
}

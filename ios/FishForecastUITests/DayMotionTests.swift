import XCTest

/// Drives a place's screen the way a thumb does and checks, by the frames the system reports, that picking
/// another day moves nothing but what should move: the forecast under the reader's eyes stays where it is.
///
/// The app reads the forecast from GitHub as usual. Two environment variables of the test run change that
/// (give them to `xcodebuild` as `TEST_RUNNER_FF_SOURCE` and `TEST_RUNNER_FF_TRACE`): `FF_SOURCE` is a local
/// copy of `docs/` to read instead, `FF_TRACE` a file the app writes every movement to (see `Trace`).
final class DayMotionTests: XCTestCase {
    private let place = "scheveningen"

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func open(view: String, trace: String) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-link", "fishforecast://spot/\(place)?view=\(view)&section=timeline&day=0"]      // today, also after dark, when a place opens on tomorrow
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).\(trace).log"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 40), "the place's screen did not open")
        pause(3.5)      // the link goes to today and scrolls to the forecast once the screen has settled
        return app
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// The chosen day is the one under the lens: its chip sits in the middle of the strip, which is the middle of the screen.
    @MainActor
    private func expectUnderLens(_ app: XCUIApplication, _ step: Int, _ when: String) {
        let chip = app.buttons["day\(step)"]
        XCTAssertTrue(chip.isSelected, "day \(step) is not the chosen one \(when)")
        XCTAssertEqual(chip.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 1.5, "the chosen day \(step) is not under the lens \(when)")
    }

    /// The Table / Charts switch sits right above the forecast: where it is, is where the forecast is.
    @MainActor
    private func forecastTop(_ app: XCUIApplication) -> CGFloat {
        app.segmentedControls.firstMatch.frame.minY
    }

    /// A flick across the charts, a hand's width under the Table / Charts switch.
    @MainActor
    private func swipe(_ app: XCUIApplication, below top: CGFloat, left: Bool) {
        let window = app.windows.firstMatch
        let y = (top + 260) / window.frame.height
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.8 : 0.2, dy: y))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.25 : 0.75, dy: y))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    func testChartsStayPutWhileTheDayChanges() {
        let app = open(view: "charts", trace: "charts")
        let top = forecastTop(app)
        expectUnderLens(app, 0, "when the place opens")

        for step in [1, 3, 2, 0, 2] {
            app.buttons["day\(step)"].tap()
            pause(1.6)
            XCTAssertEqual(forecastTop(app), top, accuracy: 0.6, "the charts moved up or down when day \(step) was tapped")
            expectUnderLens(app, step, "after a tap on it")
            let page = app.descendants(matching: .any)["charts\(step)"]
            XCTAssertTrue(page.exists, "the charts do not show day \(step)")
            XCTAssertEqual(page.frame.minX, 0, accuracy: 0.6, "the charts of day \(step) are not in place")
        }

        // away from today the strip keeps a way back to it at its end
        XCTAssertTrue(app.buttons["backToToday"].exists, "there is no way back to today on the strip")
        app.buttons["backToToday"].tap()
        pause(1.6)
        expectUnderLens(app, 0, "after the way back to today")
        XCTAssertFalse(app.buttons["backToToday"].exists, "the way back to today is still there on today")
        app.buttons["day2"].tap()
        pause(1.6)

        // a swipe on the charts is the next day, and the strip of days goes with it
        var shown = 2
        for step in [3, 4, 3] {
            swipe(app, below: top, left: step > shown)
            shown = step
            pause(1.6)
            XCTAssertEqual(forecastTop(app), top, accuracy: 0.6, "the charts moved up or down when swiped to day \(step)")
            expectUnderLens(app, step, "after the charts were swiped to it")
        }
    }

    /// A short quick flick on the charts, well under half a page, is the next day too: it is the speed that
    /// says so, not the distance.
    @MainActor
    func testAShortFlickOnTheChartsIsTheNextDay() {
        let app = open(view: "charts", trace: "flick")
        let top = forecastTop(app)
        let window = app.windows.firstMatch
        let y = (top + 260) / window.frame.height
        func flick(_ from: CGFloat, _ to: CGFloat) {
            window.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y)),
                       withVelocity: .fast, thenHoldForDuration: 0)
        }
        flick(0.6, 0.4)
        pause(1.6)
        expectUnderLens(app, 1, "after a short flick to the left on the charts")
        flick(0.6, 0.42)
        pause(1.6)
        expectUnderLens(app, 2, "after a second short flick")
        flick(0.4, 0.6)
        pause(1.6)
        expectUnderLens(app, 1, "after a short flick back")
    }

    /// A drag along the strip of days turns it like a wheel; the charts go with it and stay where they are.
    @MainActor
    func testWheelOfDaysTakesTheChartsAlong() {
        let app = open(view: "charts", trace: "wheel")
        let top = forecastTop(app)
        let from = app.buttons["day1"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let to = app.buttons["day-1"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1.6)
        XCTAssertEqual(forecastTop(app), top, accuracy: 0.6, "the charts moved up or down when the strip was dragged")
        let chosen = (-1...6).first { app.buttons["day\($0)"].isSelected }
        XCTAssertNotNil(chosen, "no day is chosen after the drag")
        XCTAssertNotEqual(chosen, 0, "the drag did not turn the strip")
        if let chosen {
            let page = app.descendants(matching: .any)["charts\(chosen)"]
            XCTAssertTrue(page.exists, "the charts do not show day \(chosen), where the strip stopped")
            XCTAssertEqual(page.frame.minX, 0, accuracy: 0.6, "the charts of day \(chosen) are not in place")
        }
    }

    /// A sideways drag on the screen itself, here on the day card, goes to the next day and back, and the
    /// strip of days turns with it. Up and down still scrolls, and the strip stays in the bar.
    @MainActor
    func testSwipeOnTheScreenChangesTheDay() {
        swipeOnTheScreen("uludag", line: "On the mountain")
    }

    /// The same at a place that opens with a photograph: the strip goes up with it, and then it stays as well.
    @MainActor
    func testSwipeOnTheScreenChangesTheDayUnderAPhotograph() {
        swipeOnTheScreen("scheveningen", line: "Wind and swell")
    }

    @MainActor
    private func swipeOnTheScreen(_ place: String, line title: String) {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-link", "fishforecast://spot/\(place)?view=charts&day=0"]
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).swipe-\(place).log"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.buttons["day0"].waitForExistence(timeout: 40), "the place's screen did not open")
        pause(2)
        expectUnderLens(app, 0, "when the place opens")

        let window = app.windows.firstMatch
        func drag(_ from: CGVector, _ to: CGVector) {
            window.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: to), withVelocity: .fast, thenHoldForDuration: 0)
        }
        // the middle of what is seen of the day card, wherever it stands
        let card = app.descendants(matching: .any).matching(identifier: "day-card").firstMatch.frame
        let y = (card.minY + min(card.maxY, window.frame.height * 0.85)) / 2 / window.frame.height
        drag(CGVector(dx: 0.8, dy: y), CGVector(dx: 0.3, dy: y))
        pause(1.4)
        expectUnderLens(app, 1, "after a swipe to the left on the day card")
        drag(CGVector(dx: 0.3, dy: y), CGVector(dx: 0.8, dy: y))
        pause(1.4)
        expectUnderLens(app, 0, "after a swipe back to the right")

        // up and down is still the page's
        if app.descendants(matching: .any)["banner-name"].exists {
            let under = app.buttons["day0"].frame.minY
            drag(CGVector(dx: 0.5, dy: 0.8), CGVector(dx: 0.5, dy: 0.45))
            pause(1.2)
            XCTAssertLessThan(app.buttons["day0"].frame.minY, under - 100, "the strip of days did not go up with the photograph")
            expectUnderLens(app, 0, "after scrolling the photograph away")
        }
        let before = app.buttons["day0"].frame
        drag(CGVector(dx: 0.5, dy: 0.7), CGVector(dx: 0.5, dy: 0.3))
        pause(1.2)
        expectUnderLens(app, 0, "after scrolling the page")
        XCTAssertEqual(app.buttons["day0"].frame.minY, before.minY, accuracy: 0.6, "the strip of days moved with the page")
        // the map's own line, which names the notes behind it, has come onto the screen
        let line = app.buttons["map-notes"]
        XCTAssertTrue(line.exists && line.label.hasPrefix(title), "the map has no line under it")
        XCTAssertLessThan(line.frame.maxY, window.frame.height, "the page did not scroll up to the map")
    }

    @MainActor
    func testTableStaysPutWhileTheDayChanges() {
        let app = open(view: "table", trace: "table")
        let top = forecastTop(app)
        for step in [1, 3, 0] {
            app.buttons["day\(step)"].tap()
            pause(1.6)
            XCTAssertEqual(forecastTop(app), top, accuracy: 0.6, "the table moved up or down when day \(step) was tapped")
            expectUnderLens(app, step, "after a tap on it, with the table up")
        }
        // dragging the table to the next day chooses that day
        let window = app.windows.firstMatch
        let y = (top + 200) / window.frame.height
        for _ in 0..<4 where app.buttons["day0"].isSelected {       // a day is many hours wide: as many drags as it takes
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: y))
                .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: y)), withVelocity: .slow, thenHoldForDuration: 0.2)
            pause(1.8)
        }
        XCTAssertFalse(app.buttons["day0"].isSelected, "the table was dragged on but today is still the chosen day")
        XCTAssertEqual(forecastTop(app), top, accuracy: 0.6, "the table moved up or down when it was dragged")
    }
}

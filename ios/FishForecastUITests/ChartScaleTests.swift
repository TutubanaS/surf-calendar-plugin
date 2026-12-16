import XCTest

/// The charts on the scale of the day in view. Half a second after the days have come to rest on a day, the
/// numbers on the axis are that day's own, and the forecast has stayed where it was.
///
/// The app says in words what its axes run to ("Wave height up to 2.1, …"): the axis for what it shows, each
/// page for what its own day needs. The test holds the one against the other; the ease between them is read
/// in the trace (`TEST_RUNNER_FF_TRACE`, the `draw … stretch=` lines).
final class ChartScaleTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    private func open(_ id: String, trace: String) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES",
                         "-link", "fishforecast://spot/\(id)?view=charts&section=timeline&day=0"]
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).\(trace).log"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 40), "the place's screen did not open")
        pause(3.5)      // the link goes to today and scrolls to the forecast once the screen has settled
        return app
    }

    /// What the axis shows, and what the page of a day says its own scale is.
    @MainActor
    private func shown(_ app: XCUIApplication) -> String? {
        app.descendants(matching: .any)["chart-axis"].value as? String
    }

    @MainActor
    private func own(_ app: XCUIApplication, _ step: Int) -> String? {
        app.descendants(matching: .any)["charts\(step)"].value as? String
    }

    @MainActor
    private func axisFollowsTheDay(_ id: String, first title: String) {
        let app = open(id, trace: "scale-\(id)")
        let top = app.segmentedControls.firstMatch.frame.minY
        XCTAssertTrue(app.descendants(matching: .any)["chart-axis"].exists, "\(id): the axis does not say what it shows")
        XCTAssertEqual(shown(app), own(app, 0), "\(id): at rest on today the axis is not on today's scale")
        XCTAssertTrue(shown(app)?.hasPrefix(title) == true, "\(id): the axis does not begin with \(title): \(shown(app) ?? "nothing")")

        // a day picked on the strip
        for step in [1, 3, 2, 4] {
            app.buttons["day\(step)"].tap()
            pause(1.9)      // the glide, the half second at rest, the ease
            let wanted = own(app, step)
            XCTAssertNotNil(wanted, "\(id): the charts do not show day \(step)")
            XCTAssertEqual(shown(app), wanted, "\(id): the axis is not on the scale of day \(step) after a tap on it")
            XCTAssertEqual(app.segmentedControls.firstMatch.frame.minY, top, accuracy: 0.6, "\(id): the charts moved up or down for the scale of day \(step)")
        }

        // a swipe on the charts ends the same way
        let window = app.windows.firstMatch
        let y = (top + 260) / window.frame.height
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: y))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: y)), withVelocity: .fast, thenHoldForDuration: 0)
        pause(1.9)
        XCTAssertTrue(app.buttons["day3"].isSelected, "\(id): a swipe on the charts did not go back a day")
        XCTAssertEqual(shown(app), own(app, 3), "\(id): the axis is not on the scale of the day the charts were swiped to")
        XCTAssertEqual(app.segmentedControls.firstMatch.frame.minY, top, accuracy: 0.6, "\(id): the charts moved up or down after the swipe")

        // and so does the way back to today
        app.buttons["backToToday"].tap()
        pause(2.2)
        XCTAssertEqual(shown(app), own(app, 0), "\(id): back on today the axis is not on today's scale")
    }

    @MainActor
    func testTheAxisGoesToTheDayAtTheSea() {
        axisFollowsTheDay("scheveningen", first: "Wave height up to ")
    }

    @MainActor
    func testTheAxisGoesToTheDayOnTheMountain() {
        axisFollowsTheDay("uludag", first: "Snow on the ground up to ")
    }
}

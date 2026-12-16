import XCTest

/// The map of a place: the notes of its hour come up over it at a tap and go at the next, in a card that
/// keeps its size; and once it has scrolled away, a small map stays pinned over the forecast, takes no room
/// in the page, and shows the hour under a finger on a chart or tapped in the table.
///
/// The slide of the small map and the swing of its arrows are read in the trace (`TEST_RUNNER_FF_TRACE`).
final class MapTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Opens a place on tomorrow, whose picked hour is a scored one at any time of the day the test runs,
    /// with the map at the top of the screen.
    @MainActor
    private func open(_ id: String, view: String, trace: String) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-tab", id == "uludag" ? "ski" : "surf", "-onboarded", "YES", "-nointro", "YES",
                         "-link", "fishforecast://spot/\(id)?view=\(view)&section=map&day=1"]
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).\(trace).log"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["wind-map"].waitForExistence(timeout: 40), "\(id): the place's screen did not open")
        pause(3.5)      // the link goes to tomorrow and scrolls to the map once the screen has settled
        return app
    }

    @MainActor
    private func expectSame(_ a: CGRect, _ b: CGRect, _ what: String) {
        XCTAssertEqual(a.minX, b.minX, accuracy: 0.6, what)
        XCTAssertEqual(a.minY, b.minY, accuracy: 0.6, what)
        XCTAssertEqual(a.width, b.width, accuracy: 0.6, what)
        XCTAssertEqual(a.height, b.height, accuracy: 0.6, what)
    }

    // MARK: the notes on the map

    @MainActor
    private func notesComeAndGo(_ id: String, title: String, first step: String) {
        let app = open(id, view: "charts", trace: "notes-\(id)")
        let card = app.descendants(matching: .any)["wind-map"]
        let score = app.descendants(matching: .any)["fact-Score"]
        let picker = app.segmentedControls.firstMatch
        let frame = card.frame, below = picker.frame
        XCTAssertFalse(score.exists, "\(id): the notes are up before the map was tapped")
        XCTAssertTrue(app.buttons["map-notes"].exists, "\(id): the map has no line that leads to its notes")

        // a tap on the map itself, in its upper half
        let spot = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        spot.tap()
        pause(0.9)
        XCTAssertTrue(score.exists, "\(id): a tap on the map did not bring up the notes with their Score line")
        XCTAssertTrue(app.staticTexts[title].exists, "\(id): the notes have no title")
        XCTAssertTrue(app.buttons["How to read wind and swell"].exists, "\(id): the notes have no way to their guide")
        expectSame(card.frame, frame, "\(id): the map's card changed its frame when the notes came up")
        expectSame(picker.frame, below, "\(id): the forecast moved when the notes came up")
        XCTAssertGreaterThanOrEqual(score.frame.minY, frame.minY, "\(id): the Score line begins above the card")

        // a second tap in the same place takes them away
        spot.tap()
        pause(0.9)
        XCTAssertFalse(score.exists, "\(id): a second tap did not take the notes away")
        expectSame(card.frame, frame, "\(id): the map's card changed its frame when the notes went")

        // up again by the line under the map, and the Score line plays the sum of that hour
        app.buttons["map-notes"].tap()
        pause(0.9)
        XCTAssertTrue(score.exists, "\(id): the line under the map did not bring up the notes")
        score.tap()
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The total score'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5), "\(id): the Score line did not open the sum behind the score")
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", step)).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "\(id): the sum does not start with \(step)")
        app.buttons["Done"].tap()
        pause(0.8)

        // and the way back by its own button
        app.buttons["Back to the map"].tap()
        pause(0.9)
        XCTAssertFalse(score.exists, "\(id): the way back to the map did not take the notes away")
        expectSame(card.frame, frame, "\(id): the map's card is not where it was after all that")
    }

    @MainActor
    func testTheNotesComeUpOverTheMapAtTheSea() {
        notesComeAndGo("scheveningen", title: "Wind and swell", first: "Waves at the beach")
    }

    @MainActor
    func testTheNotesComeUpOverTheMapOnTheMountain() {
        notesComeAndGo("uludag", title: "On the mountain", first: "Snow on the ground")
    }

    // MARK: the small map that stays with the forecast

    /// A slow stroke up or down the page, held at its end so that the page stops with the finger.
    @MainActor
    private func stroke(_ app: XCUIApplication, by points: CGFloat) {
        let window = app.windows.firstMatch, height = window.frame.height
        let from: CGFloat = points < 0 ? 0.78 : 0.78 - points / height
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from + points / height)),
                   withVelocity: .slow, thenHoldForDuration: 0.4)
        pause(1.0)
    }

    @MainActor
    private func theSmallMapStays(_ id: String) {
        let app = open(id, view: "charts", trace: "strip-\(id)")
        let strip = app.descendants(matching: .any)["map-strip"]
        let picker = app.segmentedControls.firstMatch
        XCTAssertFalse(strip.exists, "\(id): the small map is pinned while the big one is in view")
        let before = picker.frame.minY

        // up the page until the big map has gone: the small one is there, and the page has moved by the
        // stroke and by nothing else
        let far: CGFloat = 250
        stroke(app, by: -far)
        XCTAssertTrue(strip.exists, "\(id): the small map did not come when the big one had scrolled away")
        let moved = before - picker.frame.minY
        XCTAssertEqual(moved, far, accuracy: 24, "\(id): the forecast moved by \(moved) points for a stroke of \(far): the small map pushed it")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(strip.frame.midX, window.midX, accuracy: 1.5, "\(id): the small map is not in the middle of the screen")
        XCTAssertEqual(strip.frame.height, 96, accuracy: 1, "\(id): the small map is not its own height")
        XCTAssertGreaterThanOrEqual(strip.frame.minY, app.buttons["day1"].frame.maxY - 1, "\(id): the small map lies on the strip of days")

        // back down by the same stroke: the small map goes, and the forecast is where it was
        stroke(app, by: far)
        XCTAssertFalse(strip.exists, "\(id): the small map stayed when the big one came back")
        XCTAssertEqual(picker.frame.minY, before, accuracy: 6, "\(id): the forecast is not back where it was once the small map had gone")
        stroke(app, by: -far)
        XCTAssertTrue(strip.exists, "\(id): the small map did not come the second time")
        let top = picker.frame.minY

        // a finger held on a chart and moved along it: the small map shows the hour under it
        let was = strip.value as? String
        XCTAssertNotNil(was, "\(id): the small map does not say which hour it is about")
        let y = (strip.frame.maxY + 150) / window.height
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: y))
            .press(forDuration: 0.7, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: y)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1.0)
        let now = strip.value as? String
        XCTAssertNotEqual(now, was, "\(id): the small map still shows \(was ?? "nothing") after a finger was moved along a chart")
        XCTAssertTrue(app.buttons["day1"].isSelected, "\(id): moving a finger along a chart changed the day")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the forecast moved while a finger was on a chart")

        // in the table, a tap on an hour: the small map is about that hour
        picker.buttons["Table"].tap()
        pause(1.5)
        XCTAssertTrue(strip.exists, "\(id): the small map left when the table came")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the forecast moved when the table came")
        // an hour somewhere in the middle of the table, by where it is on screen; the table marks it as the chosen one
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: (strip.frame.maxY + 170) / window.height)).tap()
        pause(1.0)
        let chosen = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', score ' AND selected == YES")).firstMatch
        XCTAssertTrue(chosen.exists, "\(id): a tap in the table chose no hour")
        let label = chosen.exists ? chosen.label : ""
        let shown = (strip.value as? String) ?? ""
        XCTAssertTrue(label.contains(" \(shown),"), "\(id): the small map shows \(shown) after a tap on the hour \"\(label)\"")
        XCTAssertNotEqual(shown, now, "\(id): the small map did not change for the hour tapped in the table")

        // a tap on the small map goes back up to the big one, and the small one leaves
        strip.tap()
        pause(1.6)
        XCTAssertFalse(strip.exists, "\(id): the small map stayed after it had gone up to the big one")
        let card = app.descendants(matching: .any)["wind-map"]
        XCTAssertGreaterThanOrEqual(card.frame.minY, app.buttons["day1"].frame.maxY - 1, "\(id): the big map is not under the strip of days after the way up")
        XCTAssertLessThan(card.frame.minY, window.height / 2, "\(id): the big map is not at the top of the screen after the way up")
    }

    @MainActor
    func testTheSmallMapStaysWithTheForecastAtTheSea() {
        theSmallMapStays("scheveningen")
    }

    @MainActor
    func testTheSmallMapStaysWithTheForecastOnTheMountain() {
        theSmallMapStays("uludag")
    }
}

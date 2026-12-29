import XCTest

/// What nobody sees does not move, and costs nothing: the day card's sea, the drawing behind its waves and the
/// streaks on the map stand still under a sheet, under the notes of the hour, out of sight and with the app away,
/// and go on from there. Read off the app's record (`Trace`): a sea that is drawn writes a line a second.
final class RestTests: XCTestCase {
    private var file = ""

    override func setUp() {
        continueAfterFailure = true
        file = "/tmp/ff-rest-\(UUID().uuidString).log"
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: file)
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    private func open(_ link: String, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = more + ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES", "-language", "en", "-photos", "none",
                                "-trace", file, "-link", "fishforecast://spot/\(link)"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(any(app, "day-card").waitForExistence(timeout: 40), "the place did not open")
        pause(5)
        return app
    }

    @MainActor
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func record() -> [String] {
        ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    /// How many seconds of the next few something was drawn in. Nothing is asked of the app meanwhile.
    private func seconds(of what: String, in time: Double = 4) -> Int {
        let before = record().count
        pause(time)
        return record().dropFirst(before).filter { $0.contains(what) }.count
    }

    private func last(_ one: String, or other: String) -> String? {
        record().last { $0.hasSuffix(one) || $0.hasSuffix(other) }.map { $0.hasSuffix(one) ? one : other }
    }

    /// The sum behind the score comes up over the page: the sea and the pier stand still under it, the pier stays in
    /// its place, and both go on when the sheet goes.
    @MainActor
    func testNothingMovesUnderASheet() {
        let app = open("scheveningen?day=1")
        XCTAssertGreaterThanOrEqual(seconds(of: "card frames"), 2, "the sea on the day card does not move")
        any(app, "day-card").tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "a tap on the card did not open the sum")
        pause(2)
        XCTAssertEqual(last("scene held", or: "scene goes on"), "scene held", "the drawing plays on under the sheet")
        XCTAssertEqual(seconds(of: "card frames"), 0, "the sea is drawn under the sheet")
        app.buttons["Done"].tap()
        pause(1.5)
        XCTAssertEqual(last("scene held", or: "scene goes on"), "scene goes on", "the drawing stands still after the sheet has gone")
        XCTAssertGreaterThanOrEqual(seconds(of: "card frames"), 2, "the sea stands still after the sheet has gone")
        XCTAssertEqual(any(app, "day-scene").value as? String, "shown")
        XCTAssertFalse(record().contains { $0.contains("scene rests") }, "the drawing was taken away under the sheet, which is seen as the sheet leaves")
    }

    /// The streaks on the map run while the map is seen: not under the notes, not once the page has gone on, not
    /// with the app away.
    @MainActor
    func testTheStreaksRunOnlyInSight() {
        let app = open("scheveningen?view=charts&section=map&day=1")
        let runs = "sea in sight", rests = "sea out of sight"
        XCTAssertGreaterThanOrEqual(seconds(of: "sea frames", in: 5), 3, "no streaks on the map")
        XCTAssertEqual(last(runs, or: rests), runs)

        app.buttons["map-notes"].tap()
        pause(1.5)
        XCTAssertEqual(last(runs, or: rests), rests, "the streaks run on behind the notes")
        app.buttons["Back to the map"].tap()
        pause(1.2)
        XCTAssertEqual(last(runs, or: rests), runs, "the streaks did not come back with the map")

        let window = app.windows.firstMatch
        func stroke(from: Double, to: Double) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)), withVelocity: .slow, thenHoldForDuration: 0.4)
            pause(1.2)
        }
        stroke(from: 0.8, to: 0.3)
        XCTAssertEqual(last(runs, or: rests), rests, "the streaks run on although the map has scrolled away")
        XCTAssertEqual(seconds(of: "card frames"), 0, "the day card is drawn although it has scrolled away")
        stroke(from: 0.45, to: 0.95)
        XCTAssertEqual(last(runs, or: rests), runs, "the streaks did not come back when the page came back to the map")

        XCUIDevice.shared.press(.home)
        pause(2)
        XCTAssertEqual(last(runs, or: rests), rests, "the streaks run on with the app away")
        app.activate()
        pause(2)
        XCTAssertEqual(last(runs, or: rests), runs, "the streaks did not come back with the app")

        // a place that is open behind another tab
        if !app.tabBars.buttons["Ski"].exists {       // the bar is folded up after a stroke up the page: a tap unfolds it
            app.tabBars.buttons.firstMatch.tap()
            pause(1)
        }
        app.tabBars.buttons["Ski"].tap()
        pause(2)
        XCTAssertEqual(last(runs, or: rests), rests, "the streaks run on behind another tab")
        XCTAssertEqual(seconds(of: "card frames"), 0, "the day card is drawn behind another tab")
    }

    /// In Low Power Mode the card's sea is drawn at half the pace, the drawing behind it stands, and the camera
    /// waits to be asked.
    @MainActor
    func testLowPowerModeSparesThePhone() {
        let app = open("scheveningen", more: ["-power", "low"])
        let lines = { self.record().filter { $0.contains("card frames") } }
        let before = lines().count
        pause(4)
        let paces = lines().dropFirst(before).compactMap { $0.components(separatedBy: "n=").last.flatMap(Int.init) }
        XCTAssertFalse(paces.isEmpty, "the sea stands still in Low Power Mode: it only goes slower")
        XCTAssertLessThanOrEqual(paces.max() ?? 0, 34, "the sea is drawn as often as without Low Power Mode")
        XCTAssertEqual(last("scene held", or: "scene goes on"), "scene held")
        XCTAssertEqual(any(app, "day-scene").value as? String, "shown", "the drawing is gone in Low Power Mode")
        XCTAssertTrue(app.buttons["Watch the live camera at Scheveningen"].exists, "the camera plays without being asked in Low Power Mode")
    }
}

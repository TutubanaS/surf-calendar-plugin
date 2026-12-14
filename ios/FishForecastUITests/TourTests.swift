import XCTest

/// A walk through the app with the record on. It checks nothing: it is how the app is measured. Run it with
/// `TEST_RUNNER_FF_TRACE=/tmp/ff` and read `/tmp/ff.tour.log` (what the app did, with every late frame and
/// every timed piece of work) next to `/tmp/ff.tour.marks` (what the walk was doing, by the wall clock).
/// To measure the optimised app, build with `-configuration Release SWIFT_ACTIVE_COMPILATION_CONDITIONS=TRACE`.
final class TourTests: XCTestCase {
    private var marks: FileHandle?

    private func mark(_ what: String) {
        marks?.write(Data(String(format: "%.3f %@\n", Date().timeIntervalSince1970, what).utf8))
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    private func flick(_ app: XCUIApplication, from: CGVector, to: CGVector) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: from)
            .press(forDuration: 0.03, thenDragTo: window.coordinate(withNormalizedOffset: to), withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    private func up(_ app: XCUIApplication) { flick(app, from: CGVector(dx: 0.5, dy: 0.72), to: CGVector(dx: 0.5, dy: 0.3)) }
    @MainActor
    private func down(_ app: XCUIApplication) { flick(app, from: CGVector(dx: 0.5, dy: 0.35), to: CGVector(dx: 0.5, dy: 0.78)) }

    /// Only the opening of a place, for measuring that by itself. `FF_ARGS` adds launch arguments.
    @MainActor
    func testOpenPlace() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let file = environment["FF_TRACE"] else { throw XCTSkip("no FF_TRACE: nothing to measure into") }
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-trace", "\(file).open.log", "-when", "all", "-view", "charts"]
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let more = environment["FF_ARGS"] { arguments += more.split(separator: " ").map(String.init) }
        app.launchArguments = arguments
        app.launch()
        if app.tabBars.buttons["Surf"].waitForExistence(timeout: 20) { app.tabBars.buttons["Surf"].tap() }
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")
        pause(3)
        app.staticTexts["Scheveningen"].firstMatch.tap()
        pause(4)
        app.navigationBars.buttons.firstMatch.tap()
        pause(2)
        app.staticTexts["Wijk aan Zee"].firstMatch.tap()        // a second place: what only the first one pays for is paid
        pause(4)
    }

    @MainActor
    func testTour() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let file = environment["FF_TRACE"] else { throw XCTSkip("no FF_TRACE: nothing to measure into") }
        FileManager.default.createFile(atPath: "\(file).tour.marks", contents: nil)
        marks = FileHandle(forWritingAtPath: "\(file).tour.marks")

        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-trace", "\(file).tour.log", "-when", "all", "-view", "charts"]
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        mark("launch")
        app.launch()
        // the app opens on the side it was last on
        if app.tabBars.buttons["Surf"].waitForExistence(timeout: 20) { app.tabBars.buttons["Surf"].tap() }
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")
        mark("list up")
        pause(3)

        mark("home scroll")
        for _ in 0..<3 { up(app); pause(0.7) }
        for _ in 0..<3 { down(app); pause(0.7) }

        mark("when")
        let when = app.segmentedControls.firstMatch
        for index in [0, 1, 2] where when.buttons.count > index {
            when.buttons.element(boundBy: index).tap()
            pause(1.2)
        }

        // No question is put to the app while a place opens: looking for something on screen keeps the app's
        // main thread busy answering, and that would be counted as the app being late.
        mark("open place")
        app.staticTexts["Scheveningen"].firstMatch.tap()
        pause(4)
        mark("place open")
        XCTAssertTrue(app.buttons["day0"].exists, "the place did not open")

        mark("days")
        for step in [1, 3, 2, 0] {
            app.buttons["day\(step)"].tap()
            pause(1.2)
        }

        mark("place scroll")
        for _ in 0..<4 { up(app); pause(0.8) }
        for _ in 0..<2 { down(app); pause(0.8) }

        mark("charts")
        let mode = app.segmentedControls.firstMatch
        let y = min(0.85, (mode.frame.maxY + 220) / app.windows.firstMatch.frame.height)
        for _ in 0..<3 { flick(app, from: CGVector(dx: 0.8, dy: y), to: CGVector(dx: 0.25, dy: y)); pause(1.1) }
        for _ in 0..<2 { flick(app, from: CGVector(dx: 0.2, dy: y), to: CGVector(dx: 0.75, dy: y)); pause(1.1) }

        mark("table")
        if mode.buttons["Table"].exists { mode.buttons["Table"].tap() }
        pause(1.5)
        for _ in 0..<3 { flick(app, from: CGVector(dx: 0.85, dy: y), to: CGVector(dx: 0.3, dy: y)); pause(0.9) }
        for step in [2, 0] where app.buttons["day\(step)"].exists {
            app.buttons["day\(step)"].tap()
            pause(1.2)
        }

        mark("back")
        for _ in 0..<4 { down(app); pause(0.6) }
        app.navigationBars.buttons.firstMatch.tap()
        pause(2)

        mark("ski")
        if app.tabBars.buttons["Ski"].exists { app.tabBars.buttons["Ski"].tap() }
        pause(2.5)
        for _ in 0..<3 { up(app); pause(0.7) }
        for _ in 0..<3 { down(app); pause(0.7) }
        mark("end")
    }
}

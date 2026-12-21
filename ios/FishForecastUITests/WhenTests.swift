import XCTest

/// The stretch a home list is ranked for: each of the seven can be chosen, the row scrolls to the ones that
/// do not fit, and the list's title bar then says that stretch and its dates.
final class WhenTests: XCTestCase {
    private func arguments(when: String?) -> [String] {
        var arguments = ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES", "-language", "en"]
        if let when { arguments += ["-when", when] }
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        return arguments
    }

    /// Whether a name lies whole inside the row's track.
    @MainActor
    private func whole(_ button: XCUIElement, in row: XCUIElement) -> Bool {
        button.frame.minX >= row.frame.minX - 0.5 && button.frame.maxX <= row.frame.maxX + 0.5
    }

    /// Needs a forecast that has today in it (GitHub's, or a fresh preview as `TEST_RUNNER_FF_SOURCE`): the
    /// dates are worked out here from the clock, for the Dutch places the list opens with.
    @MainActor
    func testEveryStretchCanBeChosenAndTheTitleBarFollows() {
        let app = XCUIApplication()
        app.launchArguments = arguments(when: "all")
        app.launch()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)             // 1 is Sunday
        func label(_ offset: Int) -> String {
            let date = calendar.date(byAdding: .day, value: offset, to: today)!
            return "\(["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][calendar.component(.weekday, from: date) - 1]) \(calendar.component(.day, from: date))"
        }
        func span(_ from: Int, _ to: Int) -> String { from == to ? label(from) : "\(label(from)) – \(label(to))" }
        let toSunday = (8 - weekday) % 7, toSaturday = (7 - weekday) % 7
        let expected = [
            ("today", "Best today: \(label(0))"),
            ("3days", "Best in the next 3 days: \(span(0, 2))"),
            ("5days", "Best in the next 5 days: \(span(0, 4))"),
            ("7days", "Best in the next 7 days: \(span(0, 6))"),
            ("weekend", "Best this weekend: \(weekday == 1 ? label(0) : span(toSaturday, toSaturday + 1))"),
            ("week", "Best this week: \(span(0, toSunday))"),
            ("all", "Best in the next 2 weeks: until "),
        ]

        let lead = app.descendants(matching: .any).matching(identifier: "list-lead").firstMatch
        XCTAssertTrue(lead.waitForExistence(timeout: 5), "the list has no title bar")
        let row = app.descendants(matching: .any).matching(identifier: "when-row").firstMatch
        XCTAssertTrue(row.exists, "there is no row of stretches")
        let stretches = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'when-' AND identifier != 'when-row'"))
        XCTAssertEqual(stretches.count, 7, "the row of stretches does not have seven")
        XCTAssertEqual((0..<7).map { stretches.element(boundBy: $0).identifier }, expected.map { "when-\($0.0)" }, "the stretches are out of order")
        // the app opened on the last one: it was brought into view
        XCTAssertTrue(whole(app.buttons["when-all"].firstMatch, in: row), "the chosen stretch is not whole in the row when the screen opens")
        let top = row.frame.minY, height = row.frame.height
        var said: Set<String> = []
        for (stretch, words) in expected {
            let button = app.buttons["when-\(stretch)"].firstMatch
            button.tap()
            let told = expectation(for: NSPredicate(format: "label CONTAINS %@", words), evaluatedWith: lead)
            wait(for: [told], timeout: 5)
            XCTAssertTrue(button.isSelected, "\(stretch): tapped, but not the chosen one")
            XCTAssertEqual((0..<7).filter { stretches.element(boundBy: $0).isSelected }.count, 1, "\(stretch): more than one stretch is chosen")
            XCTAssertTrue(whole(button, in: row), "\(stretch): chosen, but not whole in the row")
            XCTAssertEqual(row.frame.minY, top, accuracy: 0.5, "\(stretch): the row moved up or down")
            XCTAssertEqual(row.frame.height, height, accuracy: 0.5, "\(stretch): the row changed its height")
            XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 5), "\(stretch): the list is gone")
            said.insert(lead.label)
        }
        XCTAssertEqual(said.count, 7, "two stretches read the same in the title bar")
    }

    /// A phone's row does not hold seven names: the last one lies beyond its edge until the row is moved, can
    /// then be chosen, and is the one the app comes back with, in view.
    @MainActor
    func testAStretchOutOfViewIsReachedByScrollingAndKept() throws {
        let app = XCUIApplication()
        app.launchArguments = arguments(when: "today")
        app.launch()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")
        let row = app.descendants(matching: .any).matching(identifier: "when-row").firstMatch
        let first = app.buttons["when-today"].firstMatch, last = app.buttons["when-all"].firstMatch
        XCTAssertTrue(row.exists && first.isSelected && whole(first, in: row), "the row did not open on Today")
        try XCTSkipIf(whole(last, in: row), "this screen holds all seven names: nothing to scroll to")

        // a stroke along the row, from its right to its left, and again if the end is not there yet
        for _ in 0..<3 where !whole(last, in: row) {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        }
        XCTAssertTrue(whole(last, in: row), "the row did not scroll to its last name")
        XCTAssertFalse(whole(first, in: row), "the first name is still whole: the row did not move")
        XCTAssertTrue(first.isSelected, "moving the row chose another stretch")
        last.tap()
        XCTAssertTrue(last.isSelected, "the last stretch was tapped, but is not the chosen one")
        let lead = app.descendants(matching: .any).matching(identifier: "list-lead").firstMatch
        wait(for: [expectation(for: NSPredicate(format: "label CONTAINS 'Best in the next 2 weeks: until '"), evaluatedWith: lead)], timeout: 5)

        // a name half in view: tapped, it is chosen and comes in whole
        let half = try XCTUnwrap(["today", "3days", "5days", "7days", "weekend"].map { app.buttons["when-\($0)"].firstMatch }.first {
            $0.frame.minX < row.frame.minX && $0.frame.maxX > row.frame.minX + 12
        }, "no name lies half in view at the row's left edge")
        row.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (half.frame.maxX - row.frame.minX) / 2 + 2, dy: row.frame.height / 2)).tap()
        wait(for: [expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: half)], timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(whole(half, in: row), "the half-visible name was chosen, but did not come in whole")

        last.tap()
        XCTAssertTrue(last.isSelected)
        app.terminate()
        app.launchArguments = arguments(when: nil)
        app.launch()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come back")
        XCTAssertTrue(last.isSelected, "the chosen stretch was not kept")
        XCTAssertTrue(whole(last, in: row), "the kept stretch is not in view when the app comes back")
    }
}

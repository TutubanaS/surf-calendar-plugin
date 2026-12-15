import XCTest

/// The reader's log of sessions: saying how a session was at the foot of a place, finding it under My gear
/// beside the score the forecast gave that hour, changing it there and taking it out again.
///
/// With `TEST_RUNNER_FF_SHOTS=/tmp/x` the walk leaves a picture of every step in that folder: the sheet
/// cannot be opened by a link, so this is the way to look at it.
final class SessionTests: XCTestCase {
    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    @MainActor
    func testLogASessionAndFindItUnderMyGear() throws {
        let app = XCUIApplication()
        // launch arguments in place of what is saved: the test starts with no sessions, and with no gear
        // above them (another test's board would push the log further down the list)
        var arguments = ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES", "-sessions", "none", "-inventory", "none",
                         "-link", "fishforecast://spot/scheveningen?day=0&section=notes"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()

        // before first light nothing of today has begun, and the card offers the days before
        let log = app.buttons.matching(NSPredicate(format: "label IN {'Log a session', 'Log an earlier session'}")).firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 40), "the place did not open with the way to log a session")
        Thread.sleep(forTimeInterval: 2)        // the link scrolls to the foot of the screen once it has settled
        let today = log.label == "Log a session"
        XCTAssertTrue(app.buttons["Something is off"].exists, "the older way to say that something is off is gone")
        shot("1-card")
        log.tap()

        XCTAssertTrue(app.staticTexts["How was it?"].waitForExistence(timeout: 5), "the sheet did not open")
        let said = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The forecast said '")).firstMatch
        XCTAssertTrue(said.exists, "the forecast's own score is not beside the reader's")
        let forecast = try XCTUnwrap(Double(said.label.dropFirst("The forecast said ".count)), "the forecast's score cannot be read")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "a session can be saved before the reader has given it a score")
        shot("2-sheet")

        // the first step gives the score its start at 5.5; five more make 8
        for _ in 0..<6 { app.buttons["Half a point more"].tap() }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'A great one'")).firstMatch.waitForExistence(timeout: 3),
                      "six half points from the middle are not an 8 with its word")
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("Clean and fun\n")
        shot("3-scored")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["It is in your log. Thanks."].waitForExistence(timeout: 5), "the card does not say the session was kept")
        if today {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'You logged 8 for '")).firstMatch.exists,
                          "the day of the session does not show it")
        }
        // two points or more from the forecast: the card offers to send this one session
        XCTAssertEqual(app.buttons["GitHub"].exists, abs(forecast - 8) >= 2, "the forecast said \(forecast) and the reader 8")
        shot("4-saved")

        app.tabBars.buttons["My gear"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scheveningen' AND label CONTAINS 'Clean and fun'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the session is not under My gear")
        XCTAssertTrue(row.label.contains("8.0"), "the reader's score is not in the row: \(row.label)")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'On your one session the forecast '")).firstMatch.exists,
                      "the line that sums the sessions up is not there")
        app.swipeUp()       // the log lies under the gear, below the first screenful, and a list only makes the rows in view
        XCTAssertTrue(app.staticTexts["Send my sessions"].waitForExistence(timeout: 3) || app.buttons["Send my sessions"].exists, "the way to send the sessions is not there")
        shot("5-gear")

        // a tap opens it for changing: half a point less, and the row says so
        row.tap()
        XCTAssertTrue(app.buttons["Remove this session"].waitForExistence(timeout: 5), "the session did not open for changing")
        shot("6-change")
        app.buttons["Half a point less"].tap()
        app.buttons["Save"].tap()
        let changed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scheveningen' AND label CONTAINS '7.5'")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5), "the changed score is not in the row")

        // and a swipe takes it out of the log
        changed.swipeLeft()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5), "a swipe on the session does not offer to delete it")
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Been out? Say how it really was."].waitForExistence(timeout: 5), "the log is not empty after its one session was removed")
        shot("7-empty")
    }
}

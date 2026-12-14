import XCTest

/// The reader's own gear: adding a board, and finding it named where the app says what to take.
final class InventoryTests: XCTestCase {
    @MainActor
    func testAddABoardAndFindItInWhatToTake() {
        let app = XCUIApplication()
        // a launch argument in place of the saved list: the test starts with nothing owned
        var arguments = ["-inventory", "none", "-when", "all"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.staticTexts["Scheveningen"].firstMatch.waitForExistence(timeout: 40), "the list did not come up")

        app.buttons["My gear"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Add a board"].waitForExistence(timeout: 5), "the reader's gear did not open")
        app.staticTexts["Add a board"].tap()
        XCTAssertTrue(app.staticTexts["Fish"].waitForExistence(timeout: 5), "the kinds of board are not listed")
        app.staticTexts["Fish"].tap()
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("Twin fish")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Twin fish"].waitForExistence(timeout: 5), "the board that was added is not in the list")
        XCTAssertTrue(app.staticTexts["Fish"].exists, "the board's kind is not shown under its name")
        app.buttons["Done"].tap()

        app.staticTexts["Scheveningen"].firstMatch.tap()
        let take = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show what to take'")).firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 20), "the place did not open")
        take.tap()
        let named = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Twin fish' OR label CONTAINS 'Nothing of yours suits'")).firstMatch
        XCTAssertTrue(named.waitForExistence(timeout: 5), "what to take does not say anything about the reader's own board")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Yours: Twin fish'")).firstMatch.exists
                      || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Yours: Twin fish'")).firstMatch.exists,
                      "the fish in the ranking is not marked as the reader's")
    }
}

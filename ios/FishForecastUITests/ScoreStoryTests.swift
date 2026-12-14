import XCTest

/// A tap on the day card plays the sum behind the day's score, at the sea and on the mountain.
final class ScoreStoryTests: XCTestCase {
    @MainActor
    private func open(_ id: String) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-nointro", "YES", "-link", "fishforecast://spot/\(id)"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// The score at the top left of the card, by what it says to VoiceOver.
    @MainActor
    private func score(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Best score of the day'")).firstMatch
    }

    @MainActor
    private func playsTheSum(_ id: String, first step: String) {
        let app = open(id)
        let score = score(app)
        XCTAssertTrue(score.waitForExistence(timeout: 40), "the place did not open")
        // not on the score itself: anywhere on the card, here in the middle of its words
        score.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 140, dy: 90)).tap()
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The total score'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5), "a tap on the day card did not open the sum behind the score")
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", step)).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "the sum does not start with \(step)")
        XCTAssertTrue(app.buttons["Done"].exists)
        // nothing reads like a riddle
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'max '")).firstMatch.exists)
        app.buttons["Done"].tap()
        // the button that used to stand under the notes is gone: the card is the way in
        XCTAssertFalse(app.buttons["See how this score adds up"].exists)
    }

    @MainActor
    func testTheCardPlaysTheSumAtTheSea() {
        playsTheSum("scheveningen", first: "Waves at the beach")
    }

    @MainActor
    func testTheCardPlaysTheSumOnTheMountain() {
        playsTheSum("uludag", first: "Snow on the ground")
    }

    /// The words of the card end above the drawing on every day: the card keeps room for the sea and for
    /// the range under its longest text.
    @MainActor
    func testTheWordsStayClearOfTheDrawing() {
        for id in ["scheveningen", "uludag"] {
            let app = open(id)
            let score = score(app)
            XCTAssertTrue(score.waitForExistence(timeout: 40), "the place did not open")
            let words = app.descendants(matching: .any).matching(identifier: "day-more").firstMatch
            let card = app.descendants(matching: .any).matching(identifier: "day-card").firstMatch
            XCTAssertTrue(words.waitForExistence(timeout: 5) && card.exists, "the card's parts are not found")
            let room = card.frame.maxY - words.frame.maxY
            XCTAssertGreaterThanOrEqual(room, id == "uludag" ? 150 : 100, "\(id): the words end \(room) points above the foot of the card, on the drawing")
            app.terminate()
        }
    }
}

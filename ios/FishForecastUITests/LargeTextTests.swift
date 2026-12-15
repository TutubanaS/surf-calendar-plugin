import XCTest

/// The app with the phone's text turned up to the largest of the standard sizes: the fixed parts of a place's
/// screen grow with the words or keep their own size, and nothing ends up on top of anything else.
final class LargeTextTests: XCTestCase {
    /// At the sea and on the mountain the day card's words still end above its drawing and inside the card,
    /// the card is no wider than the screen, and the strip of days and the tab bar are there.
    @MainActor
    func testTheDayCardKeepsItsRoomWithLargeText() {
        for id in ["scheveningen", "uludag"] {
            let app = XCUIApplication()
            var arguments = ["-onboarded", "YES", "-nointro", "YES", "-link", "fishforecast://spot/\(id)",
                             "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
            if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
            app.launchArguments = arguments
            app.launch()
            let words = app.descendants(matching: .any).matching(identifier: "day-more").firstMatch
            let card = app.descendants(matching: .any).matching(identifier: "day-card").firstMatch
            XCTAssertTrue(words.waitForExistence(timeout: 40) && card.exists, "\(id): the place did not open")
            let score = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Best score of the day'")).firstMatch
            XCTAssertTrue(score.exists, "\(id): the card has no score")
            let room = card.frame.maxY - words.frame.maxY
            XCTAssertGreaterThanOrEqual(room, id == "uludag" ? 124 : 30, "\(id): the words end \(room) points above the foot of the card, on the drawing")
            XCTAssertGreaterThanOrEqual(words.frame.minY, score.frame.maxY - 12, "\(id): the words begin on the score")
            XCTAssertGreaterThanOrEqual(words.frame.minX, card.frame.minX, "\(id): the words begin left of the card")
            XCTAssertLessThanOrEqual(words.frame.maxX, card.frame.maxX, "\(id): the words run out of the card")
            let window = app.windows.firstMatch.frame
            XCTAssertGreaterThanOrEqual(card.frame.minX, 0, "\(id): the card has slid off the left edge")
            XCTAssertLessThanOrEqual(card.frame.maxX, window.width, "\(id): the card is wider than the screen")
            XCTAssertEqual(app.tabBars.buttons.count, 4, "\(id): the tab bar lost a tab")
            // the strip of days: the chosen day under the lens in the middle, a neighbour beside it on screen
            let chosen = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'day' AND selected == YES")).firstMatch
            XCTAssertTrue(chosen.exists, "\(id): the strip of days has no chosen day")
            XCTAssertEqual(chosen.frame.midX, window.midX, accuracy: 1.5, "\(id): the chosen day is not under the lens")
            XCTAssertLessThanOrEqual(chosen.frame.maxY, card.frame.minY + 1, "\(id): the strip of days lies on the card")
            app.terminate()
        }
    }
}

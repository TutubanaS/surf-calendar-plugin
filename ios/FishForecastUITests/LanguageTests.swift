import XCTest

/// The app in its other languages: longer words and right-to-left script must leave the screens as they are.
final class LanguageTests: XCTestCase {
    /// In every language the day card keeps its room for the drawing under the longest text, nothing shows a
    /// pattern's raw placeholder, and the tabs are all there.
    @MainActor
    func testTheDayCardKeepsItsRoomInEveryLanguage() {
        for language in ["tr", "nl", "de", "fr", "es", "pt", "ar"] {
            for id in ["scheveningen", "uludag"] {
                let app = XCUIApplication()
                var arguments = ["-onboarded", "YES", "-nointro", "YES", "-language", language, "-link", "fishforecast://spot/\(id)"]
                if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
                app.launchArguments = arguments
                app.launch()
                let words = app.descendants(matching: .any).matching(identifier: "day-more").firstMatch
                let card = app.descendants(matching: .any).matching(identifier: "day-card").firstMatch
                XCTAssertTrue(words.waitForExistence(timeout: 40) && card.exists, "\(language) \(id): the place did not open")
                let room = card.frame.maxY - words.frame.maxY
                XCTAssertGreaterThanOrEqual(room, id == "uludag" ? 124 : 30, "\(language) \(id): the words end \(room) points above the foot of the card")
                XCTAssertLessThanOrEqual(card.frame.width, app.windows.firstMatch.frame.width, "\(language) \(id): the card is wider than the screen")
                XCTAssertGreaterThanOrEqual(card.frame.minX, 0, "\(language) \(id): the card has slid off the left edge")
                XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '%@'")).firstMatch.exists,
                               "\(language) \(id): a text shows a raw placeholder")
                XCTAssertEqual(app.tabBars.buttons.count, 4, "\(language): the tab bar lost a tab")
                app.terminate()
            }
        }
    }
}

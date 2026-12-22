import XCTest

/// The lists by distance: the order button, the kilometres beside the scores, and a place opened in a map app.
final class OrderTests: XCTestCase {
    private func launch(_ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // The Hague: Scheveningen is round the corner
        app.launchArguments = ["-onboarded", "YES", "-nointro", "YES", "-tab", "surf", "-language", "en", "-scope.surf", "NL", "-order", "best",
                               "-here", "52.0705,4.3007"] + more
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { app.launchArguments += ["-source", source] }
        app.launch()
        return app
    }

    private func says(_ element: XCUIElement, _ words: String, not: Bool = false) -> Bool {
        for _ in 0..<25 {
            if element.label.contains(words) != not { return true }
            usleep(200_000)
        }
        return false
    }

    func testTheNearestComeFirst() {
        let app = launch()
        let lead = app.descendants(matching: .any)["list-lead"].firstMatch
        XCTAssertTrue(lead.waitForExistence(timeout: 30))
        XCTAssertTrue(lead.label.contains("Best"), lead.label)
        let order = app.buttons["order"].firstMatch
        XCTAssertTrue(order.exists)
        order.tap()
        app.buttons["Nearest first"].firstMatch.tap()
        XCTAssertTrue(says(lead, "Best", not: true), lead.label)      // the head then only says the stretch
        // the rows, read from the top: each says how far it is, and none is nearer than the one above it
        app.swipeUp()
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS ' km away'")).allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }.map { $0.label }
        XCTAssertGreaterThan(rows.count, 2, "\(rows)")
        let far = rows.compactMap { row -> Int? in
            guard let match = row.range(of: #"[0-9]+(?= km away)"#, options: .regularExpression) else { return nil }
            return Int(row[match])
        }
        XCTAssertEqual(far.count, rows.count, "\(rows)")
        XCTAssertEqual(far, far.sorted(), "\(rows)")
        app.swipeDown()
        order.tap()
        app.buttons["Best score first"].firstMatch.tap()
        XCTAssertTrue(says(lead, "Best"), lead.label)
    }

    func testAPlaceSaysHowFarItIsAndOpensInTheMaps() {
        let app = launch(["-link", "fishforecast://spot/scheveningen?day=0&section=map"])
        let place = app.descendants(matching: .any)["place-where"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 30))
        XCTAssertTrue(place.label.hasPrefix("4 km") || place.label.hasPrefix("5 km"), place.label)
        let look = app.buttons["map-look"].firstMatch
        XCTAssertTrue(look.waitForExistence(timeout: 10))
        look.tap()
        XCTAssertTrue(app.buttons["Open in Google Maps"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open in Apple Maps"].firstMatch.exists)
    }
}

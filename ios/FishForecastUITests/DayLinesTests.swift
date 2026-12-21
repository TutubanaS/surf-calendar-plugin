import XCTest

/// The day card tells a day as a headline and a few short lines, one finding each.
final class DayLinesTests: XCTestCase {
    @MainActor
    private func open(_ id: String, trace: String? = nil, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-nointro", "YES", "-link", "fishforecast://spot/\(id)"] + more
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let trace, let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).\(trace).log"] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    @MainActor
    private func card(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "day-card").firstMatch
    }

    /// The lines of the day on the card, as VoiceOver reads them.
    @MainActor
    private func lines(_ app: XCUIApplication) -> [String] {
        let words = app.descendants(matching: .any).matching(identifier: "day-more").firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 40), "the place did not open")
        let rows = app.descendants(matching: .any).matching(identifier: "day-line")
        return (0..<rows.count).map { rows.element(boundBy: $0).label }
    }

    /// At the sea and on the mountain the card has its headline and four to seven lines under it, the first
    /// about when to go with the score at its end, and each inside the card.
    @MainActor
    func testTheCardTellsTheDayInLines() {
        for id in ["scheveningen", "laax"] {
            let app = open(id, more: ["-language", "en"])
            let said = lines(app)
            XCTAssertTrue((4...7).contains(said.count), "\(id): \(said.count) lines on the card: \(said)")
            XCTAssertTrue(said.first?.hasSuffix("/10") == true, "\(id): the first line is not about when to go: \(said)")
            XCTAssertFalse(said.contains { $0.isEmpty }, "\(id): a line says nothing")
            let card = card(app).frame, rows = app.descendants(matching: .any).matching(identifier: "day-line")
            for index in 0..<rows.count {
                let row = rows.element(boundBy: index).frame
                XCTAssertTrue(row.minX >= card.minX && row.maxX <= card.maxX && row.maxY <= card.maxY, "\(id): line \(index) leaves the card")
            }
            XCTAssertTrue(said.contains { $0.contains(id == "laax" ? "ground" : "beach") || $0.contains("at sea") || $0.contains("too big") || $0.contains("sheltered") },
                          "\(id): no line about \(id == "laax" ? "the snow" : "the waves"): \(said)")
            app.terminate()
        }
    }

    /// The tide is told where the spot names the tide it works at, and nowhere else: Scheveningen does,
    /// Barceloneta lies on a sea that hardly moves.
    @MainActor
    func testTheTideLineIsOnlyAtASpotWithATide() {
        for (id, tidal) in [("scheveningen", true), ("barceloneta", false)] {
            let app = open(id, more: ["-language", "en"])
            let said = lines(app)
            XCTAssertEqual(said.contains { $0.contains("tide") }, tidal, "\(id): \(said)")
            app.terminate()
        }
    }

    /// With `TEST_RUNNER_FF_MEASURE=/tmp/x` the height of the card at a few places is written to that file,
    /// and with `TEST_RUNNER_FF_TRACE` six swipes across the card are recorded: the numbers to hold a change
    /// to the card against. It checks nothing and asks the app nothing while the days move.
    @MainActor
    func testMeasureTheCard() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let file = environment["FF_MEASURE"] else { throw XCTSkip("set TEST_RUNNER_FF_MEASURE to a file") }
        var lines: [String] = []
        for id in ["scheveningen", "laax", "ribeira-dilhas", "uludag"] {
            let app = open(id, trace: id == "scheveningen" || id == "laax" ? "lines-\(id)" : nil)
            let card = card(app)
            XCTAssertTrue(card.waitForExistence(timeout: 40), "\(id) did not open")
            Thread.sleep(forTimeInterval: 2.5)
            lines.append("\(id) card=\(card.frame.height) width=\(card.frame.width)")
            if id == "scheveningen" || id == "laax" {
                let window = app.windows.firstMatch
                let y = card.frame.midY / window.frame.height
                for left in [true, true, true, false, false, false] {
                    window.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.8 : 0.3, dy: y))
                        .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.3 : 0.8, dy: y)),
                               withVelocity: .fast, thenHoldForDuration: 0)
                    Thread.sleep(forTimeInterval: 1.6)
                }
            }
            app.terminate()
        }
        try lines.joined(separator: "\n").appending("\n").write(toFile: file, atomically: true, encoding: .utf8)
    }
}

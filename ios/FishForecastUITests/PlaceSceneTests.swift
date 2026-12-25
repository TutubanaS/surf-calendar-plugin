import XCTest

/// A few places have a scene of their own behind the waves of the day card: the pier at Scheveningen, the eagle
/// over its rock at Kartalkaya. The card is taller there by the room the scene asks for, on every day alike, the
/// drawing stands with its line on the water or on the near range, the words end above the sea as everywhere,
/// and the card is still one thing to tap. Out of sight the drawing is taken out of the window. A place without
/// a scene has the card it always had.
final class PlaceSceneTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    /// Opens a place without its photograph, so that the whole card is on the first screen.
    @MainActor
    private func open(_ id: String, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-nointro", "YES", "-language", "en", "-photos", "none",
                         "-link", "fishforecast://spot/\(id)?day=1"] + more
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = ProcessInfo.processInfo.environment["FF_TRACE"] {
            arguments += ["-trace", "\(file).scene-\(id)\(more.contains("none") ? "-plain" : "").log"]
        }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(any(app, "day-card").waitForExistence(timeout: 40), "\(id): the place did not open")
        pause(2.5)
        return app
    }

    @MainActor
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The card of a place as it is without any scene.
    @MainActor
    private func plainCard(_ id: String) -> CGRect {
        let app = open(id, more: ["-scenes", "none"])
        defer { app.terminate() }
        XCTAssertFalse(any(app, "day-scene").exists, "\(id): a scene although none was asked for")
        return any(app, "day-card").frame
    }

    /// `line` and `room` are the place's entry in `docs/about/index.js`; the drawings are 390 by 190.
    @MainActor
    private func hasItsScene(_ id: String, line: CGFloat, room: CGFloat, mountain: Bool) {
        let plain = plainCard(id)

        let app = open(id)
        let card = any(app, "day-card"), scene = any(app, "day-scene"), words = any(app, "day-more")
        XCTAssertTrue(scene.waitForExistence(timeout: 10), "\(id): no scene of its own on the day card")
        pause(1.0)
        XCTAssertEqual(scene.value as? String, "shown", "\(id): the drawing has not come")
        shot("\(id)-scene")

        // the card: where it was, and taller by the scene's room at its width
        let k = min(1.2, max(0.7, plain.width / 390)), frame = card.frame
        XCTAssertEqual(frame.minY, plain.minY, accuracy: 0.6, "\(id): the card begins elsewhere")
        XCTAssertEqual(frame.width, plain.width, accuracy: 0.6)
        XCTAssertEqual(frame.height - plain.height, (room * k).rounded(), accuracy: 0.6, "\(id): the card is not taller by the scene's room")

        // the drawing: at its size, at the card's right edge, its line on the water line of the back wave or on the near range
        let box = scene.frame
        let over = mountain ? 24 * max(plain.width / 1_200, 112.0 / 170) : 84 * (1 - 62.0 / 120)
        XCTAssertEqual(box.width, 390 * k, accuracy: 1, "\(id): the drawing is not at its size")
        XCTAssertEqual(box.height, 190 * k, accuracy: 1)
        XCTAssertEqual(box.maxX, frame.maxX, accuracy: 1, "\(id): the drawing is not at the card's right edge")
        XCTAssertEqual(box.minY + line * k, frame.maxY - over, accuracy: 1, "\(id): the drawing's line is not on the card's")

        // the words end above the sea or the range, with the scene's room between
        let under = frame.maxY - words.frame.maxY
        XCTAssertGreaterThanOrEqual(under, (mountain ? 124 : 30) + (room * k).rounded() - 0.6, "\(id): the words end \(under) points above the foot of the card")

        // another day: the same card, the same drawing where it was, not loaded again
        for day in ["day3", "day0", "day2"] {
            app.buttons[day].tap()
            pause(1.2)
            XCTAssertEqual(card.frame.height, frame.height, accuracy: 0.6, "\(id), \(day): the card changed its height with the day")
            XCTAssertEqual(scene.frame.minY, box.minY, accuracy: 0.6, "\(id), \(day): the drawing moved with the day")
            XCTAssertEqual(scene.value as? String, "shown", "\(id), \(day): the drawing was loaded again")
            XCTAssertGreaterThanOrEqual(card.frame.maxY - words.frame.maxY, (mountain ? 124 : 30) + (room * k).rounded() - 0.6,
                                        "\(id), \(day): the words are on the drawing's ground")
        }
        shot("\(id)-day2")

        // a tap on the drawing is a tap on the card: the sum behind the score
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45)).tap()
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The total score'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5), "\(id): a tap on the scene did not open the sum behind the score")
        app.buttons["Done"].tap()
        pause(0.8)

        // a stroke sideways over it turns the day, as anywhere on the card
        XCTAssertTrue(app.buttons["day2"].isSelected)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: scene.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
        pause(1.5)
        XCTAssertTrue(app.buttons["day3"].isSelected, "\(id): a stroke over the scene did not turn the day")
        XCTAssertEqual(scene.value as? String, "shown")

        // out of sight it is taken out of the window, and it is back with the card
        let window = app.windows.firstMatch
        for _ in 0..<3 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        pause(1.0)
        XCTAssertLessThan(card.frame.maxY, 0, "\(id): the card is still on the screen")
        XCTAssertEqual(scene.value as? String, "resting", "\(id): the drawing plays on out of sight")
        for _ in 0..<8 where card.frame.minY < frame.minY - 1 {         // below the small map that is pinned under the days
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        shot("\(id)-back")
        pause(1.0)
        XCTAssertEqual(card.frame.minY, frame.minY, accuracy: 1, "\(id): the page did not come back to its top")
        XCTAssertEqual(scene.value as? String, "shown", "\(id): the drawing did not come back with the card")
        XCTAssertEqual(scene.frame.minY, box.minY, accuracy: 1)
    }

    @MainActor
    func testThePierStandsBehindTheWavesAtScheveningen() {
        hasItsScene("scheveningen", line: 139, room: 56, mountain: false)
    }

    @MainActor
    func testTheEagleCirclesOverKartalkaya() {
        hasItsScene("kartalkaya", line: 166, room: 56, mountain: true)
    }

    @MainActor
    func testAPlaceWithoutASceneHasThePlainCard() {
        let plain = plainCard("zandvoort")
        let app = open("zandvoort")
        pause(1.5)
        XCTAssertFalse(any(app, "day-scene").exists, "zandvoort: a scene at a place that has none")
        XCTAssertEqual(any(app, "day-card").frame.height, plain.height, accuracy: 0.6, "zandvoort: the card is not the plain one")
        XCTAssertEqual(any(app, "day-card").frame.minY, plain.minY, accuracy: 0.6)
        let room = any(app, "day-card").frame.maxY - any(app, "day-more").frame.maxY
        XCTAssertGreaterThanOrEqual(room, 30, "zandvoort: the words end \(room) points above the foot of the card")
        shot("zandvoort-plain")
    }

    /// For the record (`TEST_RUNNER_FF_TRACE=<file>`): a place opening and the page going up past the day card
    /// and back, with the scene and with the plain card. Nothing is asked of the app while it moves, and
    /// nothing is checked: the numbers are read off the two records.
    @MainActor
    func testAScrollPastTheCardForTheRecord() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["FF_TRACE"] == nil, "only for the record")
        for more in [["-scenes", "none"], []] {
            let app = open("scheveningen", more: more)
            let window = app.windows.firstMatch
            let low = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)), high = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let middle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), foot = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
            pause(2)
            for _ in 0..<2 {
                low.press(forDuration: 0.05, thenDragTo: high, withVelocity: 700, thenHoldForDuration: 0)
                pause(1.2)
            }
            for _ in 0..<3 {
                middle.press(forDuration: 0.05, thenDragTo: foot, withVelocity: 700, thenHoldForDuration: 0)
                pause(1.2)
            }
            pause(1)
            app.terminate()
        }
    }
}

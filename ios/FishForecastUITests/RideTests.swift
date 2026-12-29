import XCTest

/// The stage of "What to take" in the reader's own hands: the button beside the switch shows how it goes, and from there a ride starts, the metres count, a finger
/// drawn across the picture steers where there is no phone to tilt, a fall begins it again from the start, the
/// best stays, and the way out gives the picture back as it was. Nothing around the picture moves.
/// With `TEST_RUNNER_FF_SHOTS=/tmp/x` it leaves pictures.
final class RideTests: XCTestCase {
    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let shots = ProcessInfo.processInfo.environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(shots)/\(name).png"))
    }

    @MainActor
    private func ride(at place: String, world: String, language: String = "en") {
        let app = XCUIApplication()
        app.launchArguments = ["-tab", world, "-onboarded", "YES", "-inventory", "none", "-when", "all", "-language", language, "-ride.best.\(world)", "0",
                               "-link", "fishforecast://spot/\(place)?section=suggested"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { app.launchArguments += ["-source", source] }
        app.launch()
        let picture = app.otherElements["stage-picture"], start = app.buttons["ride-start"], metres = app.staticTexts["ride-metres"], stop = app.buttons["ride-stop"]
        XCTAssertTrue(picture.waitForExistence(timeout: 90))
        XCTAssertTrue(start.waitForExistence(timeout: 90), "there is no way to ride it")
        let frame = picture.frame, sentence = app.staticTexts["stage-sentence"].frame.minY
        shot(app, "ride-\(world)-1-button")
        XCTAssertTrue(start.isHittable && start.frame.maxY <= frame.minY + 1, "the button \(start.frame) does not stand over the picture \(frame)")
        start.tap()
        let go = app.buttons["ride-go"]
        XCTAssertTrue(go.waitForExistence(timeout: 5), "nothing says how it goes")
        sleep(1)
        let large = picture.frame, screen = app.windows.firstMatch.frame
        XCTAssertTrue(large.height > frame.height * 1.6 && large.maxY <= screen.maxY, "the picture did not grow: \(large)")
        XCTAssertTrue(large.contains(go.frame), "the lesson \(go.frame) is larger than the picture \(large)")
        shot(app, "ride-\(world)-2-lesson")
        go.tap()
        XCTAssertTrue(metres.waitForExistence(timeout: 10), "the metres do not count")
        XCTAssertFalse(start.exists)
        shot(app, "ride-\(world)-3-start")
        XCTAssertTrue(app.descendants(matching: .any)["ride-power"].exists, "the bar is not there")
        // nothing else to press while they ride: no other day, no other board, no way out of the sheet
        XCTAssertFalse(app.segmentedControls.buttons["This day"].exists || app.segmentedControls.buttons["Bu gün"].exists, "the days are still there")
        XCTAssertEqual(app.buttons.matching(identifier: "stage-chip").allElementsBoundByIndex.filter(\.isHittable).count, 0, "another board can be chosen")
        XCTAssertFalse(app.navigationBars.buttons["Done"].exists || app.navigationBars.buttons["Bitti"].exists, "the sheet can be left")
        var seen: [Int] = [], fell = false
        let middle = picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for turn in 0..<16 {
            middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: turn % 2 == 0 ? 70 : -70, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0.6)
            let now = Int(metres.label.prefix { $0.isNumber }) ?? -1
            if let last = seen.last, now < last { fell = true }
            seen.append(now)
            if turn == 2 || turn == 7 { shot(app, "ride-\(world)-4-\(turn)") }
        }
        XCTAssertGreaterThan(seen.max() ?? 0, 15, "\(seen)")
        XCTAssertTrue(fell || seen.count(where: { $0 > 60 }) > 0, "neither a fall nor a long ride: \(seen)")
        XCTAssertEqual(picture.frame, large, "the picture moved")
        stop.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5), "there is no way out")
        XCTAssertFalse(metres.exists)
        sleep(1)
        XCTAssertEqual(picture.frame, frame, "the picture did not go back")
        XCTAssertEqual(app.staticTexts["stage-sentence"].frame.minY, sentence, accuracy: 0.6, "what is under the picture moved")
        shot(app, "ride-\(world)-5-after")
    }

    @MainActor func testDownTheSlope() { ride(at: "st-anton", world: "ski") }
    @MainActor func testAlongTheWave() { ride(at: "scheveningen", world: "surf", language: "tr") }
}

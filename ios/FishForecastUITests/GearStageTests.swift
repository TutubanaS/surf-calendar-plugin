import XCTest

/// The stage in "What to take": the thing on a wave or a slope, on this day or at its best. The test opens it
/// at a spot and at a resort, waits for the picture, switches the day, puts other things on it from the rack
/// (by a tap and by a finger sliding along it) and from the ranking, and holds that the card and everything
/// around it stay where they are and as large as they were.
/// With `TEST_RUNNER_FF_SHOTS=/tmp/x` it leaves a picture of every step.
final class GearStageTests: XCTestCase {
    @MainActor
    func testTheStageAtASpot() { stage(at: "scheveningen", world: "surf") }

    @MainActor
    func testTheStageAtAResort() { stage(at: "st-anton", world: "ski") }

    private var shots: String? { ProcessInfo.processInfo.environment["FF_SHOTS"] }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let shots else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(shots)/\(name).png"))
    }

    /// Where the parts of the sheet stand: the heading above the stage, the card's own parts, and the first
    /// thing under it.
    @MainActor
    private func places(_ app: XCUIApplication) -> [String: CGRect] {
        var all: [String: CGRect] = [:]
        all["groups"] = app.segmentedControls.firstMatch.frame
        all["title"] = app.staticTexts["stage-title"].frame
        all["switch"] = app.segmentedControls.element(boundBy: 1).frame
        all["picture"] = app.otherElements["stage-picture"].frame
        all["rack"] = app.buttons.matching(identifier: "stage-slot").firstMatch.frame
        all["under"] = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tell the app which'")).firstMatch.frame
        return all
    }

    @MainActor
    private func same(_ now: [String: CGRect], _ before: [String: CGRect], _ what: String, but moved: Set<String> = []) {
        for (name, frame) in before where !moved.contains(name) {
            let other = now[name] ?? .zero
            // (the name is as large as its letters, which shrink for a long one: it keeps its line, by its middle)
            XCTAssertTrue(name == "title" ? abs(other.midY - frame.midY) < 0.6
                          : abs(other.minY - frame.minY) < 0.6 && abs(other.height - frame.height) < 0.6 && abs(other.width - frame.width) < 0.6,
                          "\(what): \(name) was \(frame) and is \(other)")
        }
    }

    @MainActor
    private func stage(at place: String, world: String) {
        let app = XCUIApplication()
        var arguments = ["-tab", world, "-onboarded", "YES", "-inventory", "none", "-when", "all", "-language", "en",
                         "-link", "fishforecast://spot/\(place)?section=suggested"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let trace = ProcessInfo.processInfo.environment["FF_TRACE"] { arguments += ["-trace", "\(trace)-\(world).log"] }
        app.launchArguments = arguments
        app.launch()

        let title = app.staticTexts["stage-title"], sentence = app.staticTexts["stage-sentence"], picture = app.otherElements["stage-picture"]
        XCTAssertTrue(title.waitForExistence(timeout: 60), "what to take did not open with its stage")
        XCTAssertTrue(picture.exists, "the stage has no picture")
        let shown = NSPredicate(format: "value == 'shown'")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 60)
        let slots = app.buttons.matching(identifier: "stage-slot")
        XCTAssertGreaterThan(slots.count, 2, "the rack does not have the ranking's rows")
        let pick = slots.firstMatch.label           // "Groveller, Today's pick"
        let ashore = title.label == "Stay ashore"
        XCTAssertTrue(ashore || pick.hasPrefix(title.label + ","), "the stage opens on \(title.label), the pick is \(pick)")
        // the pick has its mark, and only the pick
        XCTAssertEqual(slots.firstMatch.value as? String, "The pick of the day")
        XCTAssertTrue(slots.firstMatch.isSelected)
        XCTAssertNotEqual(slots.element(boundBy: 1).value as? String, "The pick of the day")
        let start = places(app)
        XCTAssertGreaterThan(start["picture"]!.height, 200)
        // the picture first, the rack under it, then the name, and every slot on the screen at once
        XCTAssertGreaterThan(start["rack"]!.minY, start["picture"]!.maxY - 1, "the rack is not under the picture")
        XCTAssertGreaterThan(start["title"]!.minY, start["rack"]!.maxY - 1, "the name is not under the rack")
        XCTAssertGreaterThan(start["under"]!.minY, start["title"]!.maxY, "the ranking does not follow the stage")
        let screen = app.windows.firstMatch.frame
        for index in 0..<slots.count {
            let slot = slots.element(boundBy: index).frame
            XCTAssertTrue(slot.minX >= 0 && slot.maxX <= screen.width + 0.5 && abs(slot.minY - start["rack"]!.minY) < 0.6, "slot \(index) is not in the row: \(slot)")
        }
        shot(app, "\(world)-1-day")

        let day = app.segmentedControls.buttons["This day"], best = app.segmentedControls.buttons["At its best"]
        let dayWords = sentence.label
        if !ashore {
            // the pick stands there on this day; at its best it has another sentence
            XCTAssertTrue(day.isSelected, "the pick does not open on this day")
            best.tap()
            XCTAssertTrue(best.isSelected)
            XCTAssertNotEqual(sentence.label, dayWords, "the sentence did not change with the day")
            wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 30)
            same(places(app), start, "at its best")
            shot(app, "\(world)-2-best")
        } else {
            XCTAssertFalse(best.exists && best.isHittable, "the advice to take nothing has no best day to switch to")
        }

        // another row: it opens at its best, with its own name and words
        let second = slots.element(boundBy: 1)
        let name = second.label
        second.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(name.hasPrefix(title.label + ","), "the stage shows \(title.label), chosen was \(name)")
        XCTAssertEqual(slots.firstMatch.value as? String, "The pick of the day", "the pick lost its mark")
        XCTAssertTrue(second.isSelected && best.isSelected, "another row opens at its best")
        XCTAssertNotEqual(sentence.label, dayWords)
        let bestWords = sentence.label
        same(places(app), start, "another row")
        shot(app, "\(world)-3-other")
        day.tap()
        XCTAssertTrue(day.isSelected)
        XCTAssertNotEqual(sentence.label, bestWords, "the sentence did not change with the day")
        same(places(app), start, "another row on this day")
        sleep(3)
        XCTAssertEqual(picture.value as? String, "shown")
        shot(app, "\(world)-4-other-day")

        // a finger sliding along the rack chooses as it goes: from the first to the last
        let last = slots.element(boundBy: slots.count - 1)
        slots.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.6)
        sleep(1)
        XCTAssertTrue(last.isSelected && last.label.hasPrefix(title.label + ","), "the slide ended on \(title.label), the last is \(last.label)")
        same(places(app), start, "after a slide along the rack")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 30)
        shot(app, "\(world)-4a-slid")

        // a row of the ranking far down the sheet: it goes on the stage, and the stage comes into view
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Number 3 of'"))
        app.swipeUp()
        app.swipeUp()
        if picture.frame.maxY < 100 {         // (a short ranking leaves the stage in view)
            XCTAssertEqual(picture.value as? String, "resting", "the picture goes on out of sight")
        }
        shot(app, "\(world)-4b-down")
        let third = rows.firstMatch
        XCTAssertTrue(third.waitForExistence(timeout: 5), "the ranking's third row is not a button")
        // (under the bar a row still counts as within reach: it is brought clear of the bar and of the sheet's foot)
        for _ in 0..<4 where third.frame.minY < 150 || third.frame.maxY > screen.height - 40 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: third.frame.minY < 150 ? 180 : -180)))
            sleep(1)
        }
        let wanted = slots.element(boundBy: 2).label
        third.tap()
        sleep(1)
        XCTAssertTrue(wanted.hasPrefix(title.label + ","), "the stage shows \(title.label), the row was \(wanted)")
        XCTAssertTrue(title.isHittable && picture.isHittable, "the stage did not come back into view")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 30)
        let end = places(app)
        for name in ["title", "switch", "picture", "under"] {
            XCTAssertEqual(end[name]!.midY - end["rack"]!.minY, start[name]!.midY - start["rack"]!.minY, accuracy: 0.6, "\(name) moved inside the sheet")
            if name != "title" { XCTAssertEqual(end[name]!.height, start[name]!.height, accuracy: 0.6, "\(name) changed its height") }
        }
        shot(app, "\(world)-5-row")

        // another group has no stage, and the first has it again
        let groups = app.segmentedControls.firstMatch
        for _ in 0..<3 where groups.frame.minY < 130 { picture.swipeDown() }        // (under the bar it still counts as within reach)
        groups.buttons.element(boundBy: 2).tap()
        shot(app, "\(world)-6-group")
        XCTAssertFalse(title.waitForExistence(timeout: 2), "a group without a stage shows one")
        groups.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(ashore ? title.label == "Stay ashore" : pick.hasPrefix(title.label + ","), "back at the group, the pick is on the stage again")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 30)

        // closed, it is gone: the record of a traced run says "stage ended" here
        app.buttons["Done"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "what to take did not close")
        sleep(1)
    }
}

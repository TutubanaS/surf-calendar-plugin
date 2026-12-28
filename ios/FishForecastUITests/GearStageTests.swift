import XCTest

/// The stage in "What to take": the thing on a wave or a slope, on this day or at its best. The test opens it
/// at a spot and at a resort, waits for the picture, switches the day with the switch that lies over the
/// picture's top, puts other things on it from the chips under the picture and from the ranking, and holds
/// that every chip is within reach at once and that the card and everything around it stay where they are
/// and as large as they were.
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

    /// Where the parts of the sheet stand: the heading above the stage, the card's own parts (every chip),
    /// and the first thing under it.
    @MainActor
    private func places(_ app: XCUIApplication, withSwitch: Bool) -> [String: CGRect] {
        var all: [String: CGRect] = [:]
        all["groups"] = app.segmentedControls.firstMatch.frame
        if withSwitch { all["switch"] = app.segmentedControls.element(boundBy: 1).frame }
        all["picture"] = app.otherElements["stage-picture"].frame
        let chips = app.buttons.matching(identifier: "stage-chip")
        for index in 0..<chips.count { all["chip \(index)"] = chips.element(boundBy: index).frame }
        all["sentence"] = app.staticTexts["stage-sentence"].frame
        all["under"] = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tell the app which'")).firstMatch.frame
        return all
    }

    @MainActor
    private func same(_ now: [String: CGRect], _ before: [String: CGRect], _ what: String) {
        for (name, frame) in before {
            let other = now[name] ?? .zero
            // (the sentence is as tall as its words; it keeps its place, and what is under it says the room is kept)
            XCTAssertTrue(abs(other.minY - frame.minY) < 0.6 && abs(other.minX - frame.minX) < 0.6
                          && (name == "sentence" || abs(other.height - frame.height) < 0.6 && abs(other.width - frame.width) < 0.6),
                          "\(what): \(name) was \(frame) and is \(other)")
        }
    }

    /// The name on the chip that is on the stage: "Groveller, Today's pick".
    @MainActor
    private func chosen(_ app: XCUIApplication) -> String {
        let chips = app.buttons.matching(identifier: "stage-chip")
        return (0..<chips.count).map { chips.element(boundBy: $0) }.filter(\.isSelected).map(\.label).joined(separator: " + ")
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

        let sentence = app.staticTexts["stage-sentence"], picture = app.otherElements["stage-picture"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 90), "what to take did not open with its stage")
        XCTAssertTrue(picture.exists, "the stage has no picture")
        let shown = NSPredicate(format: "value == 'shown'")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 120)
        let chips = app.buttons.matching(identifier: "stage-chip")
        XCTAssertGreaterThan(chips.count, 2, "the things of the group are not there to choose from")
        let pick = chips.firstMatch.label           // "Groveller, Today's pick"
        let ashore = pick.hasPrefix("Leave the board at home")
        XCTAssertEqual(chosen(app), pick, "the stage does not open on the pick")
        // the pick has its mark, and only the pick
        XCTAssertTrue(pick.hasSuffix("The pick of the day"), pick)
        XCTAssertFalse(chips.element(boundBy: 1).label.contains("The pick of the day"))

        let start = places(app, withSwitch: !ashore)
        let frame = start["picture"]!, screen = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.height, 200)
        // every chip under the picture, inside the card and within reach at once: nothing to scroll sideways
        for index in 0..<chips.count {
            let chip = start["chip \(index)"]!
            XCTAssertTrue(chip.minX >= frame.minX - 0.5 && chip.maxX <= frame.maxX + 0.5 && chip.minY > frame.maxY && chip.width > 60,
                          "chip \(index) is not in the card under the picture: \(chip)")
            XCTAssertTrue(chips.element(boundBy: index).label.count > 3, "chip \(index) has no name")
            for other in 0..<index { XCTAssertFalse(chip.intersects(start["chip \(other)"]!), "chips \(other) and \(index) lie on each other") }
        }
        XCTAssertGreaterThan(start["sentence"]!.minY, start["chip \(chips.count - 1)"]!.maxY, "the sentence is not under the chips")
        XCTAssertGreaterThan(start["under"]!.minY, start["sentence"]!.maxY, "the ranking does not follow the stage")
        XCTAssertLessThan(frame.maxX, screen.width)
        shot(app, "\(world)-1-day")

        let day = app.segmentedControls.buttons["This day"], best = app.segmentedControls.buttons["At its best"]
        let dayWords = sentence.label
        if !ashore {
            // the switch lies over the top of the picture
            let lever = start["switch"]!
            XCTAssertTrue(frame.contains(lever) && lever.minY - frame.minY < 30, "the switch \(lever) is not at the top of the picture \(frame)")
            // the pick stands there on this day; at its best it has another sentence
            XCTAssertTrue(day.isSelected, "the pick does not open on this day")
            best.tap()
            XCTAssertTrue(best.isSelected)
            XCTAssertNotEqual(sentence.label, dayWords, "the sentence did not change with the day")
            wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 60)
            same(places(app, withSwitch: true), start, "at its best")
            shot(app, "\(world)-2-best")
        } else {
            XCTAssertFalse(best.exists, "the advice to take nothing has no best day to switch to")
        }

        // another one: it opens at its best, with its own words
        let second = chips.element(boundBy: 1)
        second.tap()
        XCTAssertTrue(best.waitForExistence(timeout: 5))
        XCTAssertEqual(chosen(app), second.label, "the stage does not show what was chosen")
        XCTAssertEqual(chips.firstMatch.label, pick, "the pick lost its mark")
        XCTAssertTrue(best.isSelected, "another one opens at its best")
        XCTAssertNotEqual(sentence.label, dayWords)
        let bestWords = sentence.label
        sleep(1)
        var before = start
        if ashore { before["switch"] = nil }
        same(places(app, withSwitch: false), before.filter { $0.key != "switch" }, "another one")
        shot(app, "\(world)-3-other")
        day.tap()
        XCTAssertTrue(day.isSelected)
        XCTAssertNotEqual(sentence.label, bestWords, "the sentence did not change with the day")
        same(places(app, withSwitch: false), before.filter { $0.key != "switch" }, "another one on this day")
        sleep(3)
        XCTAssertEqual(picture.value as? String, "shown")
        shot(app, "\(world)-4-other-day")

        // the last one
        let last = chips.element(boundBy: chips.count - 1)
        XCTAssertTrue(last.isHittable, "the last chip is out of reach")
        last.tap()
        sleep(1)
        XCTAssertEqual(chosen(app), last.label)
        same(places(app, withSwitch: false), before.filter { $0.key != "switch" }, "the last one")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 60)
        shot(app, "\(world)-4a-last")
        if shots != nil {
            // for the eye: on this day the one that fits least soon falls, and between two rides the fish winds back
            if world == "ski" { chips.element(boundBy: 2).tap() }
            day.tap()
            for index in 0..<(world == "ski" ? 130 : 70) { shot(app, "\(world)-rw-\(1000 + index)") }
        }

        // a row of the ranking far down the sheet: it goes on the stage, and the stage comes into view
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Number 3 of'"))
        app.swipeUp()
        app.swipeUp()
        if picture.frame.maxY < 100 {         // (a short ranking leaves the stage in view)
            XCTAssertEqual(picture.value as? String, "resting", "the picture goes on out of sight")
        }
        let third = rows.firstMatch
        XCTAssertTrue(third.waitForExistence(timeout: 5), "the ranking's third row is not a button")
        // (under the bar a row still counts as within reach: it is brought clear of the bar and of the sheet's foot)
        for _ in 0..<4 where third.frame.minY < 150 || third.frame.maxY > screen.height - 40 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: third.frame.minY < 150 ? 180 : -180)))
            sleep(1)
        }
        let wanted = chips.element(boundBy: 2).label
        third.tap()
        sleep(2)
        XCTAssertEqual(chosen(app), wanted)
        XCTAssertTrue(picture.isHittable, "the stage did not come back into view")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 60)
        let end = places(app, withSwitch: false)
        for (name, was) in before where name != "groups" && name != "switch" && name != "picture" {
            XCTAssertEqual(end[name]!.minY - end["picture"]!.minY, was.minY - frame.minY, accuracy: 0.6, "\(name) moved inside the sheet")
        }
        XCTAssertEqual(end["picture"]!.height, frame.height, accuracy: 0.6)
        shot(app, "\(world)-5-row")

        // another group has no stage, and the first has it again
        let groups = app.segmentedControls.firstMatch
        for _ in 0..<3 where groups.frame.minY < 130 { picture.swipeDown() }        // (under the bar it still counts as within reach)
        groups.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(sentence.waitForNonExistence(timeout: 5), "a group without a stage shows one")
        groups.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(sentence.waitForExistence(timeout: 5))
        XCTAssertEqual(chosen(app), pick, "back at the group, the pick is on the stage again")
        wait(for: [expectation(for: shown, evaluatedWith: picture)], timeout: 60)

        // closed, it is gone: the record of a traced run says "stage ended" here
        app.buttons["Done"].tap()
        XCTAssertTrue(sentence.waitForNonExistence(timeout: 5), "what to take did not close")
        sleep(1)
    }
}

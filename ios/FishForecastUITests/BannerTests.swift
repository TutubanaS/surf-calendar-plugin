import XCTest

/// A place with a photograph opens with it: the name large on the picture and not in the bar, the strip of days
/// under it and the day card under that. As the page goes up the strip goes with it to its own place in the bar
/// and stays there, and the name comes into the bar. "See more" brings the words about the place where the
/// photograph is. A place without a photograph is as it always was, with those words on a card.
final class BannerTests: XCTestCase {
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

    @MainActor
    private func open(_ id: String, section: String = "", more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-nointro", "YES", "-language", "en",
                         "-link", "fishforecast://spot/\(id)?day=1" + (section.isEmpty ? "" : "&section=\(section)")] + more
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).banner-\(id).log"] }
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

    /// A slow stroke up or down the page, held at its end so that the page stops with the finger.
    @MainActor
    private func stroke(_ app: XCUIApplication, by points: CGFloat) {
        let window = app.windows.firstMatch, height = window.frame.height
        let from: CGFloat = points < 0 ? 0.8 : 0.55
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from + points / height)),
                   withVelocity: .slow, thenHoldForDuration: 0.4)
        pause(0.8)
    }

    /// Where the strip of days has its place in the bar: read at a place without a photograph.
    @MainActor
    private func placeOfTheStrip() -> CGFloat {
        let app = open("uludag", more: ["-photos", "none"])
        defer { app.terminate() }
        XCTAssertFalse(any(app, "place-banner").exists || any(app, "banner-name").exists, "uludag: a banner at a place without a photograph")
        XCTAssertTrue(any(app, "place-title").exists && any(app, "place-where").exists, "uludag: the bar does not name the place")
        let strip = app.buttons["day1"].frame, card = any(app, "day-card").frame
        XCTAssertTrue(app.buttons["day1"].isSelected, "uludag: the day asked for is not the chosen one")
        XCTAssertEqual(card.minY - strip.maxY, 14, accuracy: 8, "uludag: the day card is not right under the strip")
        shot("without")
        stroke(app, by: -160)
        XCTAssertEqual(app.buttons["day1"].frame.minY, strip.minY, accuracy: 0.6, "uludag: the strip moved with the page")
        XCTAssertTrue(any(app, "place-title").exists, "uludag: the name left the bar")
        return strip.minY
    }

    @MainActor
    func testAPlaceOpensWithItsPhotographAndOneWithoutAsBefore() {
        let pinned = placeOfTheStrip()

        let app = open("scheveningen")
        let window = app.windows.firstMatch.frame, picture = any(app, "place-banner"), name = any(app, "banner-name")
        let chip = app.buttons["day1"], card = any(app, "day-card"), title = any(app, "place-title")
        XCTAssertTrue(picture.exists && name.exists, "scheveningen: no photograph with the name on it")
        XCTAssertEqual(name.label, "Scheveningen")
        XCTAssertFalse(title.exists, "scheveningen: the name is in the bar while it is large on the photograph")
        XCTAssertLessThanOrEqual(picture.frame.minY, 0.6, "scheveningen: the photograph does not reach the top of the screen")
        XCTAssertEqual(picture.frame.width, window.width, accuracy: 0.6, "scheveningen: the photograph is not as wide as the screen")
        XCTAssertGreaterThanOrEqual(name.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "scheveningen: the name lies under the bar's buttons")
        XCTAssertGreaterThanOrEqual(chip.frame.minY, picture.frame.maxY - 2, "scheveningen: the strip of days lies on the photograph")
        let gap = card.frame.minY - chip.frame.maxY, first = chip.frame, high = card.frame.height
        XCTAssertEqual(gap, 14, accuracy: 8, "scheveningen: the day card is not right under the strip")
        shot("with")

        // the strip works where it stands: a tap, and a drag along it
        app.buttons["day2"].tap()
        pause(1.6)
        XCTAssertTrue(app.buttons["day2"].isSelected, "scheveningen: a tap on the strip under the photograph chose no day")
        XCTAssertEqual(app.buttons["day2"].frame.midX, window.midX, accuracy: 1.5, "scheveningen: the chosen day is not under the lens")
        app.buttons["day1"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.buttons["day2"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1.6)
        XCTAssertTrue(chip.isSelected, "scheveningen: a drag along the strip under the photograph did not turn it")
        // and a sideways stroke on the photograph turns the days like one anywhere else
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.55))
            .press(forDuration: 0.05, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.55)), withVelocity: .fast, thenHoldForDuration: 0)
        pause(1.6)
        XCTAssertTrue(app.buttons["day2"].isSelected, "scheveningen: a stroke across the photograph did not turn the day")
        chip.tap()
        pause(1.6)
        XCTAssertEqual(card.frame.height, high, accuracy: 0.6, "scheveningen: the card changed its height with the day")
        XCTAssertEqual(chip.frame.minY, first.minY, accuracy: 0.6, "scheveningen: the strip moved up or down with the day")

        // a little up the page: the strip goes with it, the card stays right under it
        stroke(app, by: -110)
        XCTAssertLessThan(chip.frame.minY, first.minY - 60, "scheveningen: the strip did not go up with the page")
        XCTAssertGreaterThan(chip.frame.minY, pinned, "scheveningen: the strip is in the bar too early")
        XCTAssertEqual(card.frame.minY - chip.frame.maxY, gap, accuracy: 1, "scheveningen: strip and card came apart on the way up")
        shot("half")

        // and further: the strip stays in its place in the bar, with the name over it
        stroke(app, by: -220)
        XCTAssertEqual(chip.frame.minY, pinned, accuracy: 0.6, "scheveningen: the strip is not in its place in the bar")
        XCTAssertTrue(title.exists && any(app, "place-where").exists, "scheveningen: the name did not come into the bar")
        XCTAssertFalse(name.exists, "scheveningen: the large name is still there")
        stroke(app, by: -160)
        XCTAssertEqual(chip.frame.minY, pinned, accuracy: 0.6, "scheveningen: the strip left its place in the bar")
        app.buttons["day2"].tap()
        pause(1.6)
        XCTAssertTrue(app.buttons["day2"].isSelected, "scheveningen: a tap on the strip in the bar chose no day")
        shot("up")

        // back at the top everything is as it was
        for _ in 0..<4 { stroke(app, by: 260) }
        pause(1)
        XCTAssertEqual(chip.frame.minY, first.minY, accuracy: 0.6, "scheveningen: the strip is not back under the photograph")
        XCTAssertTrue(name.exists && !title.exists, "scheveningen: the names are not back as they were")
        XCTAssertLessThanOrEqual(picture.frame.minY, 0.6, "scheveningen: the photograph is not back")
    }

    /// The strip under the photograph lies in the page: a stroke up or down that begins on it scrolls the page, slow
    /// or quick, and turns no day.
    @MainActor
    func testAStrokeUpThePageMayBeginOnTheStrip() {
        let app = open("scheveningen")
        let chip = app.buttons["day1"], first = chip.frame
        for (what, speed) in [("slow", XCUIGestureVelocity.slow), ("quick", .fast)] {
            chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -1.6)), withVelocity: speed, thenHoldForDuration: 0.4)
            pause(0.8)
            XCTAssertLessThan(chip.frame.minY, first.minY - 60, "a \(what) stroke up that began on the strip did not scroll the page")
            XCTAssertTrue(chip.isSelected, "a \(what) stroke up that began on the strip turned the day")
            if speed == .slow {
                chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 4)), withVelocity: speed, thenHoldForDuration: 0.4)
            } else {
                for _ in 0..<2 { stroke(app, by: 260) }     // it ran on until the strip was in the bar, which is not the page's to move
            }
            pause(1)
            XCTAssertEqual(chip.frame.minY, first.minY, accuracy: 0.6, "the page did not come back after a \(what) stroke")
            XCTAssertTrue(chip.isSelected, "the way back from a \(what) stroke turned the day")
        }
    }

    /// "See more" brings the words about the place where the photograph was, and the page under it moves down by
    /// what they need; a tap on the name or the photograph does the same, and the next one takes them back.
    @MainActor
    func testTheWordsAboutThePlaceComeInThePhotographsPlace() {
        let app = open("scheveningen")
        let more = app.buttons["banner-more"], words = any(app, "about-words"), name = any(app, "banner-name")
        let chip = app.buttons["day1"], card = any(app, "day-card"), picture = any(app, "place-banner")
        XCTAssertEqual(more.label, "See more")
        XCTAssertFalse(words.exists, "the words are there before anybody asked")
        XCTAssertFalse(any(app, "about-card").exists, "a card about the place as well as the words on the photograph")
        let closed = (chip: chip.frame, card: card.frame, name: name.frame)

        more.tap()
        pause(1)
        XCTAssertEqual(more.label, "See less")
        XCTAssertTrue(words.exists, "\"See more\" brought nothing")
        XCTAssertTrue(any(app, "about-facts").exists, "no facts")
        XCTAssertTrue(any(app, "about-best").label.hasPrefix("Best for surf"), "no best months: \(any(app, "about-best").label)")
        XCTAssertTrue(any(app, "about-busy").label.contains("July and August"), "no busiest months: \(any(app, "about-busy").label)")
        XCTAssertTrue(any(app, "about-year").exists, "no year")
        XCTAssertTrue(any(app, "photo-credit").label.hasPrefix("Photo: "), "nobody is named for the photograph")
        XCTAssertLessThan(name.frame.minY, closed.name.minY - 40, "the name did not move up")
        XCTAssertGreaterThanOrEqual(name.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "the name went under the bar's buttons")
        XCTAssertGreaterThanOrEqual(words.frame.minY, more.frame.maxY, "the words lie on the line under the name")
        XCTAssertLessThanOrEqual(any(app, "photo-credit").frame.maxY, chip.frame.minY - 30, "the words run into the waves")
        XCTAssertEqual(card.frame.minY - chip.frame.minY, closed.card.minY - closed.chip.minY, accuracy: 0.6, "strip and card came apart")
        XCTAssertEqual(card.frame.height, closed.card.height, accuracy: 0.6, "the day card changed its height")
        shot("open")

        // another day does not touch it (the strip is under the tab bar now: a little up the page first)
        let opened = card.frame
        stroke(app, by: -200)
        XCTAssertEqual(card.frame.minY - chip.frame.minY, closed.card.minY - closed.chip.minY, accuracy: 1, "strip and card came apart on the way up")
        let up = card.frame
        shot("open-half")
        app.buttons["day2"].tap()
        pause(1.6)
        XCTAssertTrue(app.buttons["day2"].isSelected, "the strip under the words did not take a tap")
        XCTAssertEqual(card.frame.minY, up.minY, accuracy: 0.6, "the page moved with the day")
        XCTAssertTrue(words.exists, "the words went with the day")
        chip.tap()
        pause(1.6)

        // up the page: the strip takes its place in the bar as ever
        for _ in 0..<3 { stroke(app, by: -300) }
        XCTAssertLessThan(chip.frame.minY, 140, "the strip is not in the bar")
        XCTAssertTrue(any(app, "place-title").exists, "the name did not come into the bar")
        shot("open-up")
        for _ in 0..<5 { stroke(app, by: 260) }
        pause(0.8)
        shot("open-back")
        XCTAssertEqual(card.frame.minY, opened.minY, accuracy: 0.6, "the page is not back where it was")

        more.tap()
        pause(1)
        XCTAssertEqual(more.label, "See more")
        XCTAssertFalse(words.exists, "\"See less\" left the words")
        XCTAssertEqual(chip.frame.minY, closed.chip.minY, accuracy: 0.6, "the page did not come back up")
        XCTAssertEqual(name.frame.minY, closed.name.minY, accuracy: 0.6, "the name did not go back")

        for (what, where_) in [("photograph", picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))), ("name", name.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)))] {
            where_.tap()
            pause(1)
            XCTAssertTrue(words.exists, "a tap on the \(what) did not open the words")
            more.tap()
            pause(1)
            XCTAssertFalse(words.exists)
        }

        // another place opens closed, and so does this one the next time
        more.tap()
        pause(1)
        app.navigationBars.buttons.firstMatch.tap()
        pause(1.5)
        app.staticTexts["Scheveningen"].firstMatch.tap()
        pause(2.5)
        XCTAssertEqual(more.label, "See more", "the place opened with its words up")
        XCTAssertFalse(words.exists)
    }

    /// At a place without a photograph the same words are on a card between the gear and the map, one height on every day.
    @MainActor
    func testTheCardAboutAPlaceWithoutAPhotographIsTheSameOnEveryDay() {
        let app = open("barceloneta", section: "about", more: ["-photos", "none"])
        let card = any(app, "about-card")
        XCTAssertTrue(card.exists, "no card about the place")
        XCTAssertEqual(any(app, "about-title").label, "About Barceloneta")
        XCTAssertTrue(any(app, "about-facts").exists, "no facts")
        XCTAssertGreaterThanOrEqual(card.frame.minY, app.buttons["day1"].frame.maxY - 1, "the card is not under the strip of days")
        let before = card.frame
        shot("card")
        for step in [2, 3, 1] {
            app.buttons["day\(step)"].tap()
            pause(1.6)
            XCTAssertEqual(card.frame.minY, before.minY, accuracy: 0.6, "the card moved for day \(step)")
            XCTAssertEqual(card.frame.height, before.height, accuracy: 0.6, "the card changed its height for day \(step)")
        }
    }
}

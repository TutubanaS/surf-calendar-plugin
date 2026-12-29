import XCTest

/// The book of the boards at the foot of "What to take": the button under the stage leads to it, every weight
/// button puts its own picture and words on the drawing, a number on the drawing leads to its reason, a slider
/// changes the verdict, a question opens, and none of it moves what stands above.
/// With `TEST_RUNNER_FF_SHOTS=/tmp/x` it leaves pictures; `testLook` only makes pictures, in the languages of
/// `TEST_RUNNER_FF_LOOK` ("en,tr,de"), of the boards of `TEST_RUNNER_FF_BOARDS`.
final class BoardBookTests: XCTestCase {
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let shots = environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(shots)/\(name).png"))
    }

    /// "What to take" at a spot, with a board on its stage.
    @MainActor
    private func open(_ board: String, language: String = "en", _ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tab", "surf", "-onboarded", "YES", "-inventory", "none", "-when", "all", "-language", language,
                               "-link", "fishforecast://spot/scheveningen?section=suggested"] + more
        if let source = environment["FF_SOURCE"] { app.launchArguments += ["-source", source] }
        if let trace = environment["FF_TRACE"] { app.launchArguments += ["-trace", "\(trace)-book.log"] }
        app.launch()
        XCTAssertTrue(app.staticTexts["stage-sentence"].waitForExistence(timeout: 90), "what to take did not open with its stage")
        choose(board, app)
        return app
    }

    @MainActor
    private func choose(_ board: String, _ app: XCUIApplication) {
        let chip = app.buttons.matching(NSPredicate(format: "identifier == 'stage-chip' AND label BEGINSWITH %@", board)).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "no \(board)")
        chip.tap()
    }

    /// Scrolls until a thing stands between the bar and the lower part of the screen.
    @MainActor
    private func bring(_ thing: XCUIElement, _ app: XCUIApplication, _ line: UInt = #line) {
        let screen = app.windows.firstMatch.frame.height
        for _ in 0..<14 {
            let y = thing.frame.midY
            if y > 190, y < screen - 170 { return }
            let step = max(-420, min(420, screen * 0.5 - y)), from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: step < 0 ? 0.8 : 0.3))
            from.press(forDuration: 0.03, thenDragTo: from.withOffset(CGVector(dx: 0, dy: step)), withVelocity: .default, thenHoldForDuration: 0.1)
        }
        XCTFail("could not bring \(thing) into view", line: line)
    }

    /// How far below the book's title everything that can be asked for stands.
    @MainActor
    private func places(_ app: XCUIApplication) -> [String: CGFloat] {
        let top = app.staticTexts["book-title"].frame.minY
        var all = ["drawing": app.descendants(matching: .any)["book-drawing"].frame.minY - top]
        for (name, list) in [("question", app.buttons.matching(identifier: "book-question")), ("part", app.descendants(matching: .any).matching(identifier: "book-part"))] {
            for index in 0..<list.count { all["\(name) \(index)"] = list.element(boundBy: index).frame.minY - top }
        }
        all["verdict"] = app.staticTexts["book-verdict"].frame.minY - top
        return all
    }

    @MainActor
    private func same(_ now: [String: CGFloat], _ before: [String: CGFloat], _ what: String) {
        XCTAssertEqual(Set(now.keys), Set(before.keys), what)
        for (name, y) in before { XCTAssertEqual(now[name] ?? -1, y, accuracy: 0.6, "\(what): \(name) moved") }
    }

    @MainActor
    func testTheBookOfTheBoards() {
        let app = open("Fish")
        let door = app.buttons["stage-book"], title = app.staticTexts["book-title"], drawing = app.descendants(matching: .any)["book-drawing"].firstMatch
        XCTAssertFalse(title.exists, "the book was made with the sheet")
        bring(door, app)
        door.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the button does not lead to the book")
        sleep(1)
        XCTAssertEqual(title.label, "Fish, from the drawing board")
        XCTAssertTrue(title.frame.minY > 80 && title.frame.minY < 330, "the book does not begin at the top: \(title.frame)")
        XCTAssertTrue(drawing.label.hasPrefix("Fish, drawn from above"))
        shot(app, "book-1")

        // the weight: each button has its own picture and words, and nothing moves
        let start = places(app), weights = app.buttons.matching(identifier: "book-weight")
        XCTAssertEqual(weights.count, 3)
        var said: Set<String> = []
        for index in 0..<weights.count {
            weights.element(boundBy: index).tap()
            shot(app, "book-2-\(index)-coming")
            sleep(1)
            XCTAssertTrue(weights.element(boundBy: index).isSelected)
            XCTAssertTrue((drawing.value as? String ?? "").hasPrefix(weights.element(boundBy: index).label), "\(String(describing: drawing.value))")
            said.insert(drawing.value as? String ?? "")
            same(places(app), start, "weight \(index)")
            shot(app, "book-2-\(index)")
        }
        XCTAssertEqual(said.count, 3)

        // a number on the drawing leads to its reason
        let numbers = app.buttons.matching(identifier: "book-number"), parts = app.descendants(matching: .any).matching(identifier: "book-part")
        XCTAssertEqual(numbers.count, 4)
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(numbers.element(boundBy: 2).label, "3, Two fins")
        numbers.element(boundBy: 2).tap()
        sleep(1)
        let part = parts.element(boundBy: 2)
        XCTAssertTrue(part.label.contains("Two fins"), part.label)
        XCTAssertTrue(part.frame.minY > 100 && part.frame.maxY < app.windows.firstMatch.frame.height, "the reason did not come into view: \(part.frame)")
        shot(app, "book-3-part")

        // a slider changes the verdict, and the answer keeps its room
        let verdict = app.staticTexts["book-verdict"]
        bring(app.sliders.element(boundBy: 1), app)
        shot(app, "book-4-sliders")
        var heads: Set<String> = [verdict.label]
        for (slider, places) in [(0, [0.0, 1.0, 0.25]), (2, [0.0, 0.9, 0.2]), (3, [0.0, 1.0])] {
            let handle = app.sliders.element(boundBy: slider)
            bring(handle, app)
            for place in places {
                handle.adjust(toNormalizedSliderPosition: place)
                heads.insert(verdict.label)
                same(self.places(app), start, "slider \(slider) at \(place)")
            }
        }
        XCTAssertGreaterThan(heads.count, 2, "the sliders do not change the verdict: \(heads)")
        bring(verdict, app)
        shot(app, "book-5-verdict")

        // a question opens under itself
        let questions = app.buttons.matching(identifier: "book-question")
        XCTAssertEqual(questions.count, 5)
        let third = questions.element(boundBy: 2), answer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No, they overlap. Take the fish'")).firstMatch
        XCTAssertFalse(answer.exists)
        bring(third, app)
        third.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 3), "the question does not open")
        sleep(1)
        var now = places(app)
        for name in ["drawing", "verdict", "question 0", "question 1", "question 2"] { XCTAssertEqual(now[name]!, start[name]!, accuracy: 0.6, "\(name) moved") }
        XCTAssertGreaterThan(now["question 3"]!, start["question 3"]! + 30)
        shot(app, "book-6-question")
        third.tap()
        XCTAssertTrue(answer.waitForNonExistence(timeout: 3), "the question does not close")
        sleep(1)
        same(places(app), start, "closed again")

        // the next board has its own page, open at the same thing to do
        let chip = app.buttons.matching(identifier: "stage-chip").firstMatch
        for _ in 0..<8 where chip.frame.minY < 120 { app.swipeDown(velocity: .fast) }
        choose("Longboard", app)
        XCTAssertTrue(app.staticTexts["Longboard, from the drawing board"].waitForExistence(timeout: 3))
        bring(door, app)
        door.tap()
        sleep(1)
        XCTAssertEqual(weights.count, 4)
        XCTAssertTrue(weights.element(boundBy: 2).isSelected, "the next board opens with another thing to do")
        now = places(app)
        weights.element(boundBy: 3).tap()
        sleep(1)
        XCTAssertTrue((drawing.value as? String ?? "").hasPrefix("On the nose"))
        same(places(app), now, "on the nose")
    }

    /// Only the boards have a page: the skis' stage has no way to one.
    @MainActor
    func testTheSkisHaveNone() {
        let app = XCUIApplication()
        app.launchArguments = ["-tab", "ski", "-onboarded", "YES", "-inventory", "none", "-language", "en", "-link", "fishforecast://spot/st-anton?section=suggested"]
        if let source = environment["FF_SOURCE"] { app.launchArguments += ["-source", source] }
        app.launch()
        XCTAssertTrue(app.staticTexts["stage-sentence"].waitForExistence(timeout: 90))
        XCTAssertFalse(app.buttons["stage-book"].exists)
    }

    @MainActor
    func testLook() throws {
        guard let look = environment["FF_LOOK"], environment["FF_SHOTS"] != nil else { throw XCTSkip("set TEST_RUNNER_FF_LOOK and TEST_RUNNER_FF_SHOTS") }
        for language in look.components(separatedBy: ",") {
            for board in (environment["FF_BOARDS"] ?? "Fish").components(separatedBy: ",") {
                let app = open(board, language: language, environment["FF_ARGS"]?.components(separatedBy: " ") ?? [])
                bring(app.buttons["stage-book"], app)
                shot(app, "look-\(language)-\(board)-0")
                app.buttons["stage-book"].tap()
                XCTAssertTrue(app.staticTexts["book-title"].waitForExistence(timeout: 5))
                app.buttons.matching(identifier: "book-weight").element(boundBy: 1).tap()
                sleep(1)
                for page in 1...7 {
                    shot(app, "look-\(language)-\(board)-\(page)")
                    let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.88))
                    from.press(forDuration: 0.03, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -620)), withVelocity: .default, thenHoldForDuration: 0.1)
                }
            }
        }
    }
}

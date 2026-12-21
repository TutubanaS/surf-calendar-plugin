import XCTest

/// The map of a place: the notes of its hour come up over it at a tap and go at the next, in a card that
/// keeps its size; and once it has scrolled away, a small map stays pinned over the forecast, takes no room
/// in the page, and shows the hour under a finger on a chart or tapped in the table.
///
/// The map itself can be moved, pinched and shown from a satellite, and on a surf spot streaks run over its
/// water along the paths of the hour's swell: whose a stroke on it is (the page's, the map's, the days') is held here, stroke by
/// stroke. How the map stands is read off `map-state`, a line a Debug build keeps for this.
///
/// The slide of the small map and the swing of its arrows are read in the trace (`TEST_RUNNER_FF_TRACE`).
final class MapTests: XCTestCase {
    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    override func setUp() {
        continueAfterFailure = true
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Opens a place on tomorrow, whose picked hour is a scored one at any time of the day the test runs,
    /// with the map at the top of the screen.
    @MainActor
    private func open(_ id: String, view: String, trace: String, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = more + ["-tab", id == "uludag" ? "ski" : "surf", "-onboarded", "YES", "-nointro", "YES",
                         "-link", "fishforecast://spot/\(id)?view=\(view)&section=map&day=1"]
        let environment = ProcessInfo.processInfo.environment
        if let source = environment["FF_SOURCE"] { arguments += ["-source", source] }
        if let file = environment["FF_TRACE"] { arguments += ["-trace", "\(file).\(trace).log"] }
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["wind-map"].waitForExistence(timeout: 40), "\(id): the place's screen did not open")
        pause(3.5)      // the link goes to tomorrow and scrolls to the map once the screen has settled
        return app
    }

    @MainActor
    private func expectSame(_ a: CGRect, _ b: CGRect, _ what: String) {
        XCTAssertEqual(a.minX, b.minX, accuracy: 0.6, what)
        XCTAssertEqual(a.minY, b.minY, accuracy: 0.6, what)
        XCTAssertEqual(a.width, b.width, accuracy: 0.6, what)
        XCTAssertEqual(a.height, b.height, accuracy: 0.6, what)
    }

    // MARK: the notes on the map

    @MainActor
    private func notesComeAndGo(_ id: String, title: String, first step: String) {
        let app = open(id, view: "charts", trace: "notes-\(id)")
        let card = app.descendants(matching: .any)["wind-map"]
        let score = app.descendants(matching: .any)["fact-Score"]
        let picker = app.segmentedControls.firstMatch
        let frame = card.frame, below = picker.frame
        XCTAssertFalse(score.exists, "\(id): the notes are up before the map was tapped")
        XCTAssertTrue(app.buttons["map-notes"].exists, "\(id): the map has no line that leads to its notes")

        // a tap on the map itself, in its upper half
        let spot = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        spot.tap()
        pause(0.9)
        XCTAssertTrue(score.exists, "\(id): a tap on the map did not bring up the notes with their Score line")
        XCTAssertTrue(app.staticTexts[title].exists, "\(id): the notes have no title")
        XCTAssertTrue(app.buttons["How to read wind and swell"].exists, "\(id): the notes have no way to their guide")
        expectSame(card.frame, frame, "\(id): the map's card changed its frame when the notes came up")
        expectSame(picker.frame, below, "\(id): the forecast moved when the notes came up")
        XCTAssertGreaterThanOrEqual(score.frame.minY, frame.minY, "\(id): the Score line begins above the card")

        // a second tap in the same place takes them away
        spot.tap()
        pause(0.9)
        XCTAssertFalse(score.exists, "\(id): a second tap did not take the notes away")
        expectSame(card.frame, frame, "\(id): the map's card changed its frame when the notes went")

        // up again by the line under the map, and the Score line plays the sum of that hour
        app.buttons["map-notes"].tap()
        pause(0.9)
        XCTAssertTrue(score.exists, "\(id): the line under the map did not bring up the notes")
        score.tap()
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The total score'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5), "\(id): the Score line did not open the sum behind the score")
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", step)).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "\(id): the sum does not start with \(step)")
        app.buttons["Done"].tap()
        pause(0.8)

        // and the way back by its own button
        app.buttons["Back to the map"].tap()
        pause(0.9)
        XCTAssertFalse(score.exists, "\(id): the way back to the map did not take the notes away")
        expectSame(card.frame, frame, "\(id): the map's card is not where it was after all that")
    }

    @MainActor
    func testTheNotesComeUpOverTheMapAtTheSea() {
        notesComeAndGo("scheveningen", title: "Wind and swell", first: "Waves at the beach")
    }

    @MainActor
    func testTheNotesComeUpOverTheMapOnTheMountain() {
        notesComeAndGo("uludag", title: "On the mountain", first: "Snow on the ground")
    }

    // MARK: the small map that stays with the forecast

    /// A slow stroke up or down the page, held at its end so that the page stops with the finger.
    @MainActor
    private func stroke(_ app: XCUIApplication, by points: CGFloat) {
        let window = app.windows.firstMatch, height = window.frame.height
        let from: CGFloat = points < 0 ? 0.78 : 0.78 - points / height
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from + points / height)),
                   withVelocity: .slow, thenHoldForDuration: 0.4)
        pause(1.0)
    }

    @MainActor
    private func theSmallMapStays(_ id: String) {
        let app = open(id, view: "charts", trace: "strip-\(id)")
        let strip = app.descendants(matching: .any)["map-strip"]
        let picker = app.segmentedControls.firstMatch
        XCTAssertFalse(strip.exists, "\(id): the small map is pinned while the big one is in view")
        let before = picker.frame.minY

        // up the page until the big map has gone: the small one is there, and the page has moved by the
        // stroke and by nothing else
        let far: CGFloat = 250
        stroke(app, by: -far)
        XCTAssertTrue(strip.exists, "\(id): the small map did not come when the big one had scrolled away")
        let moved = before - picker.frame.minY
        XCTAssertEqual(moved, far, accuracy: 24, "\(id): the forecast moved by \(moved) points for a stroke of \(far): the small map pushed it")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(strip.frame.midX, window.midX, accuracy: 1.5, "\(id): the small map is not in the middle of the screen")
        XCTAssertEqual(strip.frame.height, 96, accuracy: 1, "\(id): the small map is not its own height")
        XCTAssertGreaterThanOrEqual(strip.frame.minY, app.buttons["day1"].frame.maxY - 1, "\(id): the small map lies on the strip of days")

        // back down by the same stroke: the small map goes, and the forecast is where it was
        stroke(app, by: far)
        XCTAssertFalse(strip.exists, "\(id): the small map stayed when the big one came back")
        XCTAssertEqual(picker.frame.minY, before, accuracy: 6, "\(id): the forecast is not back where it was once the small map had gone")
        stroke(app, by: -far)
        XCTAssertTrue(strip.exists, "\(id): the small map did not come the second time")
        let top = picker.frame.minY

        // a finger held on a chart and moved along it: the small map shows the hour under it
        let was = strip.value as? String
        XCTAssertNotNil(was, "\(id): the small map does not say which hour it is about")
        let y = (strip.frame.maxY + 150) / window.height
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: y))
            .press(forDuration: 0.7, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: y)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1.0)
        let now = strip.value as? String
        XCTAssertNotEqual(now, was, "\(id): the small map still shows \(was ?? "nothing") after a finger was moved along a chart")
        XCTAssertTrue(app.buttons["day1"].isSelected, "\(id): moving a finger along a chart changed the day")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the forecast moved while a finger was on a chart")

        // in the table, a tap on an hour: the small map is about that hour
        picker.buttons["Table"].tap()
        pause(1.5)
        XCTAssertTrue(strip.exists, "\(id): the small map left when the table came")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the forecast moved when the table came")
        // an hour somewhere in the middle of the table, by where it is on screen; the table marks it as the chosen one
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: (strip.frame.maxY + 170) / window.height)).tap()
        pause(1.0)
        let chosen = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', score ' AND selected == YES")).firstMatch
        XCTAssertTrue(chosen.exists, "\(id): a tap in the table chose no hour")
        let label = chosen.exists ? chosen.label : ""
        let shown = (strip.value as? String) ?? ""
        XCTAssertTrue(label.contains(" \(shown),"), "\(id): the small map shows \(shown) after a tap on the hour \"\(label)\"")
        XCTAssertNotEqual(shown, now, "\(id): the small map did not change for the hour tapped in the table")

        // a tap on the small map goes back up to the big one, and the small one leaves
        strip.tap()
        pause(1.6)
        XCTAssertFalse(strip.exists, "\(id): the small map stayed after it had gone up to the big one")
        let card = app.descendants(matching: .any)["wind-map"]
        XCTAssertGreaterThanOrEqual(card.frame.minY, app.buttons["day1"].frame.maxY - 1, "\(id): the big map is not under the strip of days after the way up")
        XCTAssertLessThan(card.frame.minY, window.height / 2, "\(id): the big map is not at the top of the screen after the way up")
    }

    @MainActor
    func testTheSmallMapStaysWithTheForecastAtTheSea() {
        theSmallMapStays("scheveningen")
    }

    @MainActor
    func testTheSmallMapStaysWithTheForecastOnTheMountain() {
        theSmallMapStays("uludag")
    }

    // MARK: the map under a hand

    /// How the map stands: its zoom, where its middle lies from the place (in web-map pixels of zoom 14), what
    /// it is made of, and the swell whose streaks are on it.
    private struct Stand {
        var zoom = 0.0, x = 0.0, y = 0.0, look = "", sea: String?
    }

    @MainActor
    private func stand(_ app: XCUIApplication) -> Stand {
        var stand = Stand()
        let line = (app.descendants(matching: .any)["map-state"].value as? String) ?? ""
        for part in line.split(separator: " ") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { continue }
            switch pair[0] {
            case "z": stand.zoom = Double(pair[1]) ?? 0
            case "x": stand.x = Double(pair[1]) ?? 0
            case "y": stand.y = Double(pair[1]) ?? 0
            case "look": stand.look = pair[1]
            case "sea": stand.sea = pair[1]
            default: break
            }
        }
        return stand
    }

    /// On a surf spot the streaks of the hour's swell are on the map; on a mountain there is no sea to draw.
    @MainActor
    func testTheWaveMapIsOnASpotAndNotOnAMountain() {
        let app = open("scheveningen", view: "charts", trace: "waves-scheveningen")
        // the sea is fetched, unpacked and solved away from the screen: a Debug build takes a few seconds over it
        var sea: String?
        for _ in 0..<40 where sea == nil {
            pause(0.5)
            sea = stand(app).sea
        }
        let parts = (sea ?? "").split(separator: "/").compactMap { Int($0) }
        XCTAssertEqual(parts.count, 2, "scheveningen: no wave map on the map (\(sea ?? "nothing"))")
        if parts.count == 2 {
            XCTAssertEqual(parts[0] % 5, 0, "the swell's direction is not told to 5 degrees")
            XCTAssertTrue((0..<360).contains(parts[0]) && (3...20).contains(parts[1]), "a swell from \(parts[0]) degrees every \(parts[1]) s")
        }
        shot("waves-scheveningen")
        app.terminate()

        let mountain = open("uludag", view: "charts", trace: "waves-uludag")
        pause(6)
        XCTAssertEqual(stand(mountain).zoom, 13, accuracy: 0.01, "uludag: the map does not start at its own zoom")
        XCTAssertNil(stand(mountain).sea, "uludag: a wave map on a mountain")
        shot("waves-uludag")
    }

    /// One finger: up or down it is the page's, sideways it is the map's, and never the days'.
    @MainActor
    private func aStrokeIsThePagesOrTheMaps(_ id: String) {
        let app = open(id, view: "charts", trace: "stroke-\(id)")
        let card = app.descendants(matching: .any)["wind-map"]
        let picker = app.segmentedControls.firstMatch
        let recentre = app.buttons["map-recentre"]
        let first = stand(app), top = picker.frame.minY
        XCTAssertFalse(recentre.exists, "\(id): a way back to the start on a map that was not moved")

        var now = first
        let back = top
        // sideways: the map goes with the finger, the page and the day stay
        let reach = card.frame.width * 0.4, k = pow(2, first.zoom - 14)
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.4)
        pause(1.0)
        now = stand(app)
        XCTAssertEqual(now.x - first.x, reach / k, accuracy: 30 / k, "\(id): a stroke of \(reach) points to the left moved the map by \(now.x - first.x) pixels of zoom 14")
        XCTAssertEqual(now.zoom, first.zoom, accuracy: 0.01, "\(id): a stroke changed the zoom")
        XCTAssertEqual(picker.frame.minY, back, accuracy: 0.6, "\(id): the page moved under a sideways stroke on the map")
        XCTAssertTrue(app.buttons["day1"].isSelected, "\(id): a sideways stroke on the map turned the day")
        XCTAssertFalse(app.descendants(matching: .any)["fact-Score"].exists, "\(id): a stroke on the map brought the notes up")
        XCTAssertTrue(recentre.exists, "\(id): no way back to the start after the map was moved")
        shot("moved-\(id)")

        // and a stroke the other way takes it back that way
        let held = stand(app)
        let from = card.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.3))
        from.press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1.0)
        XCTAssertLessThan(stand(app).x, held.x - 60 / k, "\(id): a stroke to the right did not bring the map back")
        XCTAssertEqual(picker.frame.minY, back, accuracy: 0.6, "\(id): the page moved under a stroke on the map")

        // the line under the map still turns the days, as the cards above do
        let foot = app.buttons["map-notes"]
        foot.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: foot.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0.1)
        pause(2.0)
        XCTAssertTrue(app.buttons["day2"].isSelected, "\(id): a sideways stroke on the line under the map did not turn the day")

        // and the way back to the start
        recentre.tap()
        pause(1.2)
        now = stand(app)
        XCTAssertEqual(now.x, 0, accuracy: 0.5, "\(id): the map is not back at the place")
        XCTAssertEqual(now.y, 0, accuracy: 0.5, "\(id): the map is not back at the place")
        XCTAssertEqual(now.zoom, first.zoom, accuracy: 0.01, "\(id): the map is not back at its first zoom")
        XCTAssertFalse(recentre.exists, "\(id): the way back stayed on a map that is back")

        // a thumb on its way up the page, right across the map: the page goes, the map stays
        let before = picker.frame.minY
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.1)), withVelocity: .slow, thenHoldForDuration: 0.1)
        // the map was moved a moment ago: it says how to move it this way too
        XCTAssertTrue(app.staticTexts["map-hint"].waitForExistence(timeout: 1.2), "\(id): the map does not say how to move it up and down")
        pause(2.5)
        XCTAssertFalse(app.staticTexts["map-hint"].exists, "\(id): the map's hint stayed")
        let scrolled = before - picker.frame.minY
        XCTAssertEqual(scrolled, card.frame.height * 0.5, accuracy: 30, "\(id): a stroke up the map moved the page by \(scrolled) points")
        now = stand(app)
        XCTAssertEqual(now.x, 0, accuracy: 0.5, "\(id): a stroke up the map moved the map")
        XCTAssertEqual(now.y, 0, accuracy: 0.5, "\(id): a stroke up the map moved the map")
        XCTAssertFalse(recentre.exists, "\(id): the map says it was moved after a stroke that scrolled the page")
    }

    @MainActor
    func testAStrokeIsThePagesOrTheMapsAtTheSea() {
        aStrokeIsThePagesOrTheMaps("scheveningen")
    }

    @MainActor
    func testAStrokeIsThePagesOrTheMapsOnTheMountain() {
        aStrokeIsThePagesOrTheMaps("uludag")
    }

    /// Two fingers pinch the map nearer and further, two taps bring it a step nearer; the page stays where it
    /// is, and neither brings the notes up.
    @MainActor
    private func twoFingersZoomTheMap(_ id: String) {
        let app = open(id, view: "charts", trace: "pinch-\(id)")
        let card = app.descendants(matching: .any)["wind-map"]
        let picker = app.segmentedControls.firstMatch
        let score = app.descendants(matching: .any)["fact-Score"]
        let picture = app.descendants(matching: .any)["map-picture"]
        let first = stand(app), top = picker.frame.minY, frame = card.frame

        picture.pinch(withScale: 2.2, velocity: 1.5)
        pause(2.5)
        let near = stand(app)
        XCTAssertGreaterThan(near.zoom, first.zoom + 0.5, "\(id): two fingers moving apart did not bring the map nearer")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the page moved under a pinch on the map")
        XCTAssertFalse(score.exists, "\(id): a pinch brought the notes up")
        XCTAssertTrue(app.buttons["map-recentre"].exists, "\(id): no way back to the start after a pinch")
        shot("near-\(id)")

        picture.pinch(withScale: 0.4, velocity: -1.5)
        pause(2.5)
        let far = stand(app)
        XCTAssertLessThan(far.zoom, near.zoom - 0.5, "\(id): two fingers moving together did not take the map further away")
        XCTAssertEqual(picker.frame.minY, top, accuracy: 0.6, "\(id): the page moved under a pinch on the map")
        shot("far-\(id)")

        // two taps: a step nearer, about the point under them, and no notes
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).doubleTap()
        pause(1.2)
        XCTAssertEqual(stand(app).zoom, min(far.zoom + 1, id == "uludag" ? 17 : 18), accuracy: 0.02, "\(id): two taps did not bring the map one step nearer")
        XCTAssertFalse(score.exists, "\(id): two taps on the map brought the notes up")
        expectSame(card.frame, frame, "\(id): the map's card changed its frame under the fingers")

        // the map never leaves the field around its place, however far it is pushed
        for _ in 0..<3 {
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        pause(2.0)
        let pushed = stand(app)
        XCTAssertLessThanOrEqual(pushed.x, 1800, "\(id): the map was pushed out of its field")
        XCTAssertGreaterThan(pushed.x, 100, "\(id): three strokes did not move the map")

        app.buttons["map-recentre"].tap()
        pause(1.2)
        let back = stand(app)
        XCTAssertEqual(back.zoom, first.zoom, accuracy: 0.01, "\(id): the way back did not undo the zoom")
        XCTAssertEqual(back.x, 0, accuracy: 0.5, "\(id): the way back did not bring the place to the middle")
        XCTAssertFalse(app.buttons["map-recentre"].exists, "\(id): the way back stayed on a map that is back")

        // after all that a single tap still brings the notes up, and the next takes them away
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        pause(1.0)
        XCTAssertTrue(score.exists, "\(id): a tap on the map did not bring the notes up after the map was moved")
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        pause(1.0)
        XCTAssertFalse(score.exists, "\(id): a second tap did not take the notes away")
        expectSame(card.frame, frame, "\(id): the map's card is not where it was")
    }

    @MainActor
    func testTwoFingersZoomTheMapAtTheSea() {
        twoFingersZoomTheMap("scheveningen")
    }

    @MainActor
    func testTwoFingersZoomTheMapOnTheMountain() {
        twoFingersZoomTheMap("uludag")
    }

    /// Map or satellite: chosen on the map, kept for the next start, and each side has its own.
    @MainActor
    private func satelliteIsRemembered(_ id: String) {
        // (the choice is not given as a launch argument: one of those would hide what the app then keeps)
        var app = open(id, view: "charts", trace: "look-\(id)")
        if stand(app).look != "map" {       // left over from a run that broke off
            app.buttons["map-look"].tap()
            app.buttons["Map"].tap()
            pause(1.5)
        }
        XCTAssertEqual(stand(app).look, "map", "\(id): the map does not start as a map")
        let frame = app.descendants(matching: .any)["wind-map"].frame
        app.buttons["map-look"].tap()
        let satellite = app.buttons["Satellite"]
        XCTAssertTrue(satellite.waitForExistence(timeout: 4), "\(id): the map's button offers no satellite picture")
        satellite.tap()
        pause(2.5)
        XCTAssertEqual(stand(app).look, "satellite", "\(id): the map did not turn to the satellite picture")
        XCTAssertEqual(app.buttons["map-look"].value as? String, "Satellite", "\(id): the button does not say what the map is made of")
        expectSame(app.descendants(matching: .any)["wind-map"].frame, frame, "\(id): the map's card changed its frame with the satellite picture")
        shot("satellite-\(id)")
        app.terminate()

        // the next start, with nothing said about it: still the satellite picture
        app = open(id, view: "charts", trace: "look-again-\(id)")
        XCTAssertEqual(stand(app).look, "satellite", "\(id): the satellite picture was not remembered")
        app.buttons["map-look"].tap()
        let map = app.buttons["Map"]
        XCTAssertTrue(map.waitForExistence(timeout: 4), "\(id): the map's button offers no map")
        map.tap()
        pause(1.5)
        XCTAssertEqual(stand(app).look, "map", "\(id): the map did not turn back")
    }

    @MainActor
    func testSatelliteIsRememberedAtTheSea() {
        satelliteIsRemembered("scheveningen")
    }

    @MainActor
    func testSatelliteIsRememberedOnTheMountain() {
        satelliteIsRemembered("uludag")
    }
}

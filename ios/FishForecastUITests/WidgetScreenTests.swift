import XCTest

/// Puts the widget where it can be looked at: on the simulator's home screen (small and medium), on its lock
/// screen (under the clock and beside the date), through its settings (the other sport, a place by name) and
/// through a tap into the app. These drive SpringBoard by the names iOS 27 gives its buttons and they change
/// the simulator's screens, so they are skipped unless asked for with `TEST_RUNNER_FF_WIDGET=1`; run
/// `testAddToHomeScreen` first, on a simulator of your own. With `TEST_RUNNER_FF_WIDGET_DUMP=<folder>` every
/// step leaves a picture and the screen's elements there. To see made-up days, put a `today-override.json`
/// into the widget's caches (`TodayStore`).
final class WidgetScreenTests: XCTestCase {
    private func dump(_ app: XCUIApplication, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FF_WIDGET_DUMP"] else { return }
        try? app.debugDescription.write(toFile: "\(folder)/\(name).txt", atomically: true, encoding: .utf8)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    @MainActor
    func testAddToHomeScreen() throws {
        guard ProcessInfo.processInfo.environment["FF_WIDGET"] != nil else { throw XCTSkip("no FF_WIDGET: the home screen stays as it is") }
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES"]
        app.launch()                                   // the system learns of the widget with the app
        Thread.sleep(forTimeInterval: 3)
        XCUIDevice.shared.press(.home)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for page in 0..<2 {                            // small, then medium
            Thread.sleep(forTimeInterval: 1.5)
            board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 1.6)
            dump(board, "1-jiggle-\(page)")
            let edit = board.buttons["Edit"]
            XCTAssertTrue(edit.waitForExistence(timeout: 5), "the home screen did not start to be edited")
            edit.tap()
            dump(board, "2-edit-\(page)")
            let add = board.buttons["Add Widget"]
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            add.tap()
            let search = board.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 8))
            search.tap()
            search.typeText("Fish Forecast")
            Thread.sleep(forTimeInterval: 1.5)
            dump(board, "3-search-\(page)")
            let found = board.collectionViews.cells.containing(NSPredicate(format: "label CONTAINS[c] 'Fish Forecast'")).firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 8), "the system does not offer the widget")
            found.tap()
            Thread.sleep(forTimeInterval: 2)
            dump(board, "4-gallery-\(page)")
            for _ in 0..<page {
                board.swipeLeft()
                Thread.sleep(forTimeInterval: 1)
            }
            let place = board.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch
            XCTAssertTrue(place.waitForExistence(timeout: 5))
            place.tap()
            Thread.sleep(forTimeInterval: 1.5)
            dump(board, "5-placed-\(page)")
            let done = board.buttons["Done"]
            if done.waitForExistence(timeout: 3) { done.tap() } else { XCUIDevice.shared.press(.home) }
        }
        Thread.sleep(forTimeInterval: 4)               // time for the widget to fetch and draw
    }

    /// Turns the upper widget (the medium one) to the ski side through its own settings.
    @MainActor
    func testTurnToSki() throws {
        guard ProcessInfo.processInfo.environment["FF_WIDGET"] != nil else { throw XCTSkip("no FF_WIDGET: the home screen stays as it is") }
        XCUIDevice.shared.press(.home)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        Thread.sleep(forTimeInterval: 1.5)
        let widget = board.icons.matching(NSPredicate(format: "label == 'Fish Forecast' AND value == 'Widget'")).firstMatch
        for _ in 0..<4 where !widget.isHittable {       // the widgets may be on a later page
            board.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(widget.isHittable, "no Fish Forecast widget on the home screen")
        widget.press(forDuration: 1.2)
        dump(board, "6-menu")
        let edit = board.buttons["Edit Widget"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        Thread.sleep(forTimeInterval: 2)
        dump(board, "7-settings")
        let side = board.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Surf' OR value CONTAINS[c] 'Surf'")).firstMatch
        XCTAssertTrue(side.waitForExistence(timeout: 5))
        side.tap()
        Thread.sleep(forTimeInterval: 1)
        dump(board, "8-choices")
        let ski = board.buttons["Ski"]
        XCTAssertTrue(ski.waitForExistence(timeout: 5))
        ski.tap()
        Thread.sleep(forTimeInterval: 1)
        dump(board, "9-chosen")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        Thread.sleep(forTimeInterval: 4)
    }

    /// Chooses a place for the lower widget (the small one) from the list in its settings.
    @MainActor
    func testChooseAPlace() throws {
        guard ProcessInfo.processInfo.environment["FF_WIDGET"] != nil else { throw XCTSkip("no FF_WIDGET: the home screen stays as it is") }
        XCUIDevice.shared.press(.home)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        Thread.sleep(forTimeInterval: 1.5)
        let widgets = board.icons.matching(NSPredicate(format: "label == 'Fish Forecast' AND value == 'Widget'"))
        for _ in 0..<4 where !widgets.firstMatch.isHittable {
            board.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
        }
        let widget = widgets.element(boundBy: Int(ProcessInfo.processInfo.environment["FF_WIDGET_INDEX"] ?? "1") ?? 1)       // 0: the upper one
        XCTAssertTrue(widget.isHittable, "no second Fish Forecast widget on the home screen")
        widget.press(forDuration: 1.2)
        let edit = board.buttons["Edit Widget"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let add = board.buttons["editor.list.add-item"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        Thread.sleep(forTimeInterval: 3)
        dump(board, "10-places")
        let name = ProcessInfo.processInfo.environment["FF_WIDGET_PLACE"] ?? "Domburg"
        let search = board.searchFields.firstMatch
        if search.waitForExistence(timeout: 3) {
            search.tap()
            search.typeText(name)
            Thread.sleep(forTimeInterval: 2)
            dump(board, "11-found")
        }
        let place = board.staticTexts[name].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 5), "the list of places does not offer \(name)")
        place.tap()
        Thread.sleep(forTimeInterval: 1.5)
        dump(board, "12-chosen")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        Thread.sleep(forTimeInterval: 4)
    }

    /// Puts the widget on the lock screen, under the clock.
    @MainActor
    func testAddToLockScreen() throws {
        guard ProcessInfo.processInfo.environment["FF_WIDGET"] != nil else { throw XCTSkip("no FF_WIDGET: the lock screen stays as it is") }
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))          // the lock screen, lit
        Thread.sleep(forTimeInterval: 2)
        dump(board, "20-locked")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 2)
        dump(board, "21-pressed")
        let customize = board.buttons["Customize"]
        XCTAssertTrue(customize.waitForExistence(timeout: 5))
        customize.tap()
        Thread.sleep(forTimeInterval: 3)
        dump(board, "22-customize")
        let ours = board.buttons["com.tutubanas.FishForecast.Widget:BestToday"]
        if !ours.exists {
            board.buttons["grouped-widgets-reticle-view"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 3)
            dump(board, "23-gallery")
            let offered = board.cells["Fish Forecast"].firstMatch
            XCTAssertTrue(offered.waitForExistence(timeout: 5), "the lock screen is not offered the widget")
            offered.tap()
            Thread.sleep(forTimeInterval: 3)
            dump(board, "24-ours")
            let rectangular = board.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Fish Forecast' AND value CONTAINS 'Widget'")).firstMatch
            XCTAssertTrue(rectangular.waitForExistence(timeout: 5))
            rectangular.tap()
            Thread.sleep(forTimeInterval: 1.5)
            let close = board.buttons["close"].firstMatch
            if close.exists { close.tap() }
            Thread.sleep(forTimeInterval: 1)
            let grabber = board.buttons["Sheet Grabber"].firstMatch                    // the list of apps: down with it
            if grabber.exists {
                grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.1, thenDragTo: board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
            }
            Thread.sleep(forTimeInterval: 1.5)
        }
        dump(board, "25-added")
        // the line above the clock
        board.buttons["inline-widget-reticle-view"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2.5)
        dump(board, "26-inline")
        let inline = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Fish Forecast'")).firstMatch
        if inline.waitForExistence(timeout: 4) {
            inline.tap()
            Thread.sleep(forTimeInterval: 1.5)
            dump(board, "27-inline-chosen")
            let close = board.buttons["close"].firstMatch
            if close.exists { close.tap() }
        }
        Thread.sleep(forTimeInterval: 1)
        if !board.buttons["editing-done"].isHittable {
            board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
            Thread.sleep(forTimeInterval: 1)
        }
        board.buttons["editing-done"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        dump(board, "28-done")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()     // out of the collections, back to the lock screen
        Thread.sleep(forTimeInterval: 3)
        dump(board, "29-lock")
    }

    /// A tap on the widget opens its place in the app.
    @MainActor
    func testATapOpensThePlace() throws {
        guard ProcessInfo.processInfo.environment["FF_WIDGET"] != nil else { throw XCTSkip("no FF_WIDGET: the home screen stays as it is") }
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES"]
        app.launch()
        Thread.sleep(forTimeInterval: 6)                // the forecast has to be there for the link to find its place
        XCUIDevice.shared.press(.home)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        Thread.sleep(forTimeInterval: 1.5)
        let widget = board.icons.matching(NSPredicate(format: "label == 'Fish Forecast' AND value == 'Widget'")).firstMatch
        for _ in 0..<4 where !widget.isHittable {
            board.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(widget.isHittable, "no Fish Forecast widget on the home screen")
        let name = widget.staticTexts.element(boundBy: 1).label          // under "Today"
        widget.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8), "the tap did not open the app")
        Thread.sleep(forTimeInterval: 3)
        dump(app, "30-opened")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", String(name.prefix(8)))).firstMatch.waitForExistence(timeout: 5),
                      "the app did not open \(name)")
    }
}

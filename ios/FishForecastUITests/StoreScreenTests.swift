import XCTest

/// The plain screens the App Store pictures are made of (`ios/Store/pictures`), in one language at a time. Skipped unless
/// asked for with `TEST_RUNNER_FF_STORE=<folder>`; `TEST_RUNNER_FF_LANG` is the language (`en`, `nl`), `TEST_RUNNER_FF_SOURCE`
/// a frozen copy of `docs/` so that every picture is of the same forecast, `TEST_RUNNER_FF_DAY` the day shown (days from
/// today). For an iPhone 17 Pro Max simulator, whose screen is the store's 1320 x 2868.
final class StoreScreenTests: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private var day: String { environment["FF_DAY"] ?? "1" }

    @MainActor
    private func open(_ more: [String], wait: TimeInterval = 7) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-nointro", "YES", "-language", environment["FF_LANG"] ?? "en", "-inventory", "none", "-sessions", "none",
                               "-theme", "light", "-when", "7days", "-view", "charts", "-lead.surf", "best", "-lead.ski", "best", "-mapLook.surf", "satellite",
                               "-favourites.surf", "(\"costa-da-caparica\",\"imsouane-bay\",moledo,supertubos)", "-favourites.ski", "(lech,\"st-anton\",\"alpe-dhuez\",obergurgl)"] + more
        if let source = environment["FF_SOURCE"] { app.launchArguments += ["-source", source] }
        app.launch()
        Thread.sleep(forTimeInterval: wait)
        return app
    }

    @MainActor
    private func keep(_ name: String) throws {
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(environment["FF_STORE"]!)/\(name).png"))
    }

    @MainActor
    func testScreens() throws {
        guard environment["FF_STORE"] != nil else { throw XCTSkip("no FF_STORE: no pictures asked for") }
        _ = open(["-tab", "surf"]); try keep("home")
        _ = open(["-tab", "ski"]); try keep("skihome")
        _ = open(["-link", "fishforecast://spot/imsouane-bay?view=charts&section=map&day=\(day)"], wait: 12); try keep("map")
        _ = open(["-link", "fishforecast://spot/lech?view=charts&section=map&day=\(day)"], wait: 10); try keep("skimap")
        _ = open(["-link", "fishforecast://spot/moledo?day=\(day)&story=1"], wait: 14); try keep("score")
        for (place, name) in [("moledo", "gear"), ("lech", "skigear")] {
            let app = open(["-link", "fishforecast://spot/\(place)?day=\(day)"], wait: 9)
            try keep(place == "lech" ? "ski" : "place")
            let words = environment["FF_LANG"] == "nl" ? "Toon wat je meeneemt" : "Show what to take"
            let take = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", environment["FF_TAKE"] ?? words)).firstMatch
            XCTAssertTrue(take.waitForExistence(timeout: 10), "no way into what to take")
            take.tap()
            Thread.sleep(forTimeInterval: 3)
            try keep(name)
        }
    }

    /// Leaves the simulator on the page of the home screen with the widgets (`WidgetScreenTests` puts them there; the
    /// language of a widget is the phone's). The test's own app stands on that page too: remove it, then take the picture.
    @MainActor
    func testTurnToTheWidgets() throws {
        guard environment["FF_STORE"] != nil else { throw XCTSkip("no FF_STORE: no pictures asked for") }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 where !board.icons.matching(NSPredicate(format: "label == 'Fish Forecast'")).firstMatch.isHittable {
            board.swipeLeft()
            Thread.sleep(forTimeInterval: 1.5)
        }
    }
}

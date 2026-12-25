import XCTest

/// The name of a place in the bar at the top stands in one spot at every place: right after the way back,
/// whether the name is four letters or thirty. Left to itself the bar puts a short title in the middle and
/// a long one at the side. A place with a photograph has its name large on it first; the page is moved up then,
/// and the name in the bar is held to the same spot.
final class PlaceTitleTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    /// Opens a place and measures its title: the name, the way back before it and the star after it.
    @MainActor
    private func title(_ id: String, tab: String, more: [String] = []) -> (name: CGRect, back: CGRect, star: CGRect) {
        let app = XCUIApplication()
        var arguments = ["-tab", tab, "-onboarded", "YES", "-nointro", "YES", "-link", "fishforecast://spot/\(id)"] + more
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        let name = app.descendants(matching: .any)["place-title"]
        XCTAssertTrue(app.descendants(matching: .any)["day-card"].waitForExistence(timeout: 40), "\(id): the place did not open")
        Thread.sleep(forTimeInterval: 1.5)      // the screen has slid in
        if app.descendants(matching: .any)["banner-name"].exists {
            XCTAssertFalse(name.exists, "\(id): the name is in the bar and on the photograph")
            let window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.4)
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(name.exists, "\(id): the bar does not name the place")
        let back = app.navigationBars.buttons.firstMatch
        let star = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'my spots' OR label ENDSWITH 'my resorts'")).firstMatch
        XCTAssertTrue(back.exists && star.exists, "\(id): the bar has lost the way back or the star")
        XCTAssertTrue(app.descendants(matching: .any)["place-where"].exists, "\(id): the bar does not say where the place is")
        let frames = (name.frame, back.frame, star.frame)
        app.terminate()
        return frames
    }

    @MainActor
    private func namesStandInOneSpot(_ more: [String], _ size: String) {
        let places = [("laax", "ski"), ("uludag", "ski"), ("scheveningen", "surf"), ("terschelling", "surf")]
        var first: CGRect?
        for (id, tab) in places {
            let bar = title(id, tab: tab, more: more)
            XCTAssertGreaterThanOrEqual(bar.name.minX, bar.back.maxX, "\(id), \(size): the name begins on the way back")
            XCTAssertLessThanOrEqual(bar.name.maxX, bar.star.minX + 0.5, "\(id), \(size): the name runs under the star")
            XCTAssertLessThan(bar.name.minX, bar.back.maxX + 24, "\(id), \(size): the name does not begin right after the way back")
            if let first {
                XCTAssertEqual(bar.name.minX, first.minX, accuracy: 0.6, "\(id), \(size): the name begins somewhere else than at \(places[0].0)")
                // by its middle: a long name is set a little smaller, and is then a little less high
                XCTAssertEqual(bar.name.midY, first.midY, accuracy: 0.6, "\(id), \(size): the name stands higher or lower than at \(places[0].0)")
            }
            first = first ?? bar.name
        }
    }

    @MainActor
    func testTheNameStandsInOneSpotForEveryPlace() {
        namesStandInOneSpot([], "usual text")
    }

    @MainActor
    func testTheNameStandsInOneSpotWithLargeText() {
        namesStandInOneSpot(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"], "largest text")
    }
}

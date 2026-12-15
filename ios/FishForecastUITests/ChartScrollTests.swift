import XCTest

/// With the charts filling the screen, the page still goes up and down under a thumb, also when the stroke
/// leans sideways the way a thumb's does.
final class ChartScrollTests: XCTestCase {
    @MainActor
    func testThePageScrollsUpAndDownOverTheCharts() {
        let app = XCUIApplication()
        var arguments = ["-onboarded", "YES", "-nointro", "YES", "-link", "fishforecast://spot/scheveningen?view=charts&section=timeline&day=0"]
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 40), "the place's screen did not open")
        Thread.sleep(forTimeInterval: 3.5)
        let window = app.windows.firstMatch
        func drag(from: CGVector, to: CGVector) {
            window.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: to), withVelocity: .default, thenHoldForDuration: 0.1)
            Thread.sleep(forTimeInterval: 1.2)
        }
        // up the page, leaning a fifth sideways: the charts go up, and the day stays
        let before = picker.frame.minY
        drag(from: CGVector(dx: 0.55, dy: 0.75), to: CGVector(dx: 0.45, dy: 0.4))
        let moved = picker.exists ? picker.frame.minY : -1_000
        XCTAssertLessThan(moved, before - 60, "a stroke up over the charts did not move the page (\(before) to \(moved))")
        XCTAssertTrue(app.buttons["day0"].isSelected, "a stroke up over the charts changed the day")
        // and down again
        drag(from: CGVector(dx: 0.45, dy: 0.45), to: CGVector(dx: 0.55, dy: 0.8))
        XCTAssertGreaterThan(picker.frame.minY, moved + 60, "a stroke down over the charts did not move the page")
        XCTAssertTrue(app.buttons["day0"].isSelected, "a stroke down over the charts changed the day")
    }
}

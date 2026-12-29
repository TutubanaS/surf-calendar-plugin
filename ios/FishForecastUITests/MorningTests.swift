import XCTest

/// The morning note, seen arriving. `-morningNow 8` makes a Debug build show today's note for the surf side
/// eight seconds later instead of at six (`Morning.showNow`); the test says yes to the system's question,
/// leaves the app and reads the banner. The week the app plans is read off its record (`-trace <file>`).
///
/// These change the simulator's notification settings for the app, like a reader's first "Allow" does.
/// With `TEST_RUNNER_FF_SHOTS=/tmp/x` each banner is kept as a picture in that folder.
final class MorningTests: XCTestCase {
    /// The home screen: the system's question and the banner are its, not the app's.
    @MainActor
    private var board: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["FF_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    /// The app with the owner's two spots starred and one resort, whatever an earlier test left starred.
    @MainActor
    private func launch(_ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-tab", "surf", "-onboarded", "YES", "-nointro", "YES",
                         "-favourites.surf", "(scheveningen, \"wijk-aan-zee\")", "-favourites.ski", "(laax)"] + more
        if let source = ProcessInfo.processInfo.environment["FF_SOURCE"] { arguments += ["-source", source] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// Says yes to "Fish Forecast would like to send you notifications" (asked once per installation) and
    /// waits until the app's record says the note is on its way. Returns that line of the record.
    @MainActor
    private func allowAndWait(record file: String) -> String? {
        for _ in 0..<60 {
            let yes = board.alerts.buttons["Allow"]
            if yes.exists { yes.tap() }
            let lines = (try? String(contentsOfFile: file, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
            if let line = lines.first(where: { $0.contains("morning now: ") }) { return line }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return nil
    }

    /// The banner on the home screen, by the score every note carries. (A widget there has a "/10" of its own, which stands alone.)
    @MainActor
    private func banner() -> XCUIElement {
        board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '/10' AND label != '/10'")).firstMatch
    }

    @MainActor
    private func noteArrives(language: String) {
        let file = "/tmp/ff-morning-\(UUID().uuidString).log"
        defer { try? FileManager.default.removeItem(atPath: file) }
        let app = launch(["-morningNow", "8", "-language", language, "-trace", file])
        let sent = allowAndWait(record: file)
        XCTAssertTrue(sent?.contains("title=") == true, "\(language): the app did not send its note: \(sent ?? "no word of it in the record")")
        XCUIDevice.shared.press(.home)       // a note for an app in front is not shown as a banner
        let banner = banner()
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "\(language): no note arrived")
        let says = banner.label
        Thread.sleep(forTimeInterval: 1)        // it is still sliding in when it is first found
        shot("morning-\(language)")
        print("MORNING NOTE \(language): \(says)")
        XCTAssertTrue(says.contains("Scheveningen") || says.contains("Wijk aan Zee"), "\(language): the note names none of the starred spots: \(says)")
        XCTAssertFalse(says.contains("%@"), "\(language): the note shows a raw placeholder: \(says)")
        if language == "tr" {
            XCTAssertFalse(says.contains("today") || says.contains("your spots"), "the Turkish note has English in it: \(says)")
        }
        // the banner leaves by itself; the next test should not find this one
        Thread.sleep(forTimeInterval: 7)
        app.terminate()
    }

    @MainActor
    func testTheNoteArrives() {
        noteArrives(language: "en")
    }

    @MainActor
    func testTheNoteArrivesInTurkish() {
        noteArrives(language: "tr")
    }

    /// With the notes switched on the coming week is planned: at most seven for each side that has starred
    /// places, one a day, each at six.
    @MainActor
    func testAWeekIsPlanned() throws {
        let file = "/tmp/ff-morning-\(UUID().uuidString).log"
        defer { try? FileManager.default.removeItem(atPath: file) }
        // the note "now" is put far off: here it only asks for the permission the planning needs
        let app = launch(["-morning", "YES", "-morningNow", "3000", "-language", "en", "-trace", file])
        XCTAssertNotNil(allowAndWait(record: file), "the app did not get as far as its notes")
        var planned: [String] = []
        for _ in 0..<40 where planned.isEmpty {
            Thread.sleep(forTimeInterval: 1)
            let lines = (try? String(contentsOfFile: file, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
            // the last time the week was planned, and only once all of its lines are written
            guard let last = lines.lastIndex(where: { $0.contains("morning planned count=") }),
                  let count = Int(lines[last].components(separatedBy: "count=").last ?? ""), count > 0,
                  lines.count > last + count else { continue }
            planned = Array(lines[(last + 1)...(last + count)])
        }
        app.terminate()
        XCTAssertFalse(planned.isEmpty, "nothing was planned")
        print("MORNING PLAN\n" + planned.joined(separator: "\n"))
        for side in ["surf", "ski"] {
            let notes = planned.filter { $0.contains("id=morning-\(side)-") }
            // today's is only planned before six, so a week is six or seven notes
            XCTAssertTrue((6...7).contains(notes.count), "\(side): \(notes.count) notes planned for the week")
            let days = notes.compactMap { line -> String? in
                guard let at = line.components(separatedBy: " at=").last?.prefix(16) else { return nil }
                XCTAssertTrue(at.hasSuffix(" 06:00"), "\(side): a note is not planned for six: \(line)")
                return String(at.prefix(10))
            }
            XCTAssertEqual(Set(days).count, notes.count, "\(side): two notes on one day")
            XCTAssertTrue(notes.allSatisfy { $0.contains("/10") }, "\(side): a note without a score")
        }
        XCTAssertEqual(planned.filter { $0.contains("id=morning-surf-") || $0.contains("id=morning-ski-") }.count, planned.count, "a note for neither side")
    }
}

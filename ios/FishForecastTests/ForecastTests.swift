import Foundation
import Testing
@testable import FishForecast

/// The files in `Fixtures`, which travel inside the test bundle: a test in the simulator cannot
/// count on reading the repository itself (macOS guards folders such as Desktop and Documents).
private enum Fixtures {
    private final class Marker {}

    static func file(_ name: String) throws -> Data {
        let dot = try #require(name.lastIndex(of: "."))
        let url = try #require(Bundle(for: Marker.self).url(forResource: String(name[..<dot]), withExtension: String(name[name.index(after: dot)...])),
                               "\(name) is not in the test bundle")
        return try Data(contentsOf: url)
    }

    static func text(_ name: String) throws -> String { String(decoding: try file(name), as: UTF8.self) }

    /// A few places cut from `docs/data.js` and `docs/ski.js`, in the bot's own format.
    static func dataset(_ world: World) throws -> Dataset {
        try Payload.decode(world, script: file(ForecastSource.file(world)))
    }

    /// The page's own gear rules, ranking code and camera lines, as they were when the fixtures were taken.
    @MainActor static func engine() throws -> GearEngine {
        try #require(GearEngine(gear: text("gear.js"), view: text("gear-view.js"), jokes: text("jokes.js")))
    }
}

// MARK: - the port against the page

/// What `docs/index.html` wrote for a few places, captured from the page itself together with the data it read
/// (`Fixtures/data.js`, `Fixtures/ski.js`), its gear files and the moment it ran. The app has to say the same,
/// word for word.
///
/// When the rules or the wording change in `surfwindows.py` and the page, change the Swift port with them and
/// capture again: `node ios/Tools/page_fixtures.mjs` for the day card, and for the rest serve `docs/`, and for the fixture places read off the page the list line and score for each
/// "When", the map notes, and for every day the card's headline and its lines (each as "verdict|words|number"),
/// the "What to take" tiles and the camera frame; save them with `Date.now()`, those places cut from the data
/// files, and `docs/design/*.js` of that moment. The card's lines were captured again later with the page run at
/// the fixture's own moment (`Date.now` set to `now`, the fixture files served in place of the live ones), which
/// gave back every headline as it stood. `lines.json`, with `lines-data.js` and `lines-ski.js`, is a second,
/// smaller capture of the card alone from a newer forecast, for what this one is too old to show: the tide a
/// spot works at and thunderstorms.
private struct Page: Decodable {
    struct Side: Decodable {
        let now: Double
        let headline: [String]
        let places: [String: Place]
    }

    struct Place: Decodable {
        /// For "today", "weekend" and "all": the row's line and its score.
        let lists: [String: [String]]
        let when: String
        let facts: [String]
        let days: [Day]
    }

    struct Day: Decodable {
        let day: String
        let head: String
        /// "good|Go 12:00–17:00|5.5/10"
        let lines: [String]
        let gearTitle: String?
        let gearWhen: String?
        /// "Board|Groveller"
        let tiles: [String]
        let camTitle: String?
        let camText: String?
    }

    let surf: Side
    let ski: Side

    func side(_ world: World) -> Side { world == .ski ? ski : surf }

    static func load() throws -> Page {
        try JSONDecoder().decode(Page.self, from: Fixtures.file("page.json"))
    }
}

/// The card's lines as the page wrote them for a few places of a newer forecast (see `Page`).
private struct PageLines: Decodable {
    struct Day: Decodable {
        let day: String
        let head: String
        let lines: [String]
    }

    /// The same places at a later moment: while a window runs, and after it.
    struct Moment: Decodable {
        let now: Double
        let surf: [String: [Day]]
        let ski: [String: [Day]]

        func side(_ world: World) -> [String: [Day]] { world == .ski ? ski : surf }
    }

    let now: Double
    let surf: [String: [Day]]
    let ski: [String: [Day]]
    let later: [Moment]

    func side(_ world: World) -> [String: [Day]] { world == .ski ? ski : surf }
}

private extension DaySay {
    /// The lines the way the fixtures keep them.
    var written: [String] { lines.map { "\($0.verdict.rawValue)|\($0.text)|\($0.number)" } }
}

@MainActor
@Suite("The app says what the page says")
struct PageParity {
    @Test(arguments: World.allCases)
    func headline(_ world: World) throws {
        let page = try Page.load().side(world), now = Date(timeIntervalSince1970: page.now)
        let data = try Fixtures.dataset(world)
        let headline = Overview.headline(data, mine: data.places.filter { data.defaults.contains($0.id) }, now: now)
        let sub = headline.lead + (headline.score.map { Num.short($0) + "/10" } ?? "") + headline.trail
        #expect([headline.title, sub] == page.headline)
        #expect(headline.titleLines.joined(separator: " ") == headline.title)
    }

    /// The list, ranked for each of the seven stretches.
    @Test(arguments: World.allCases)
    func lists(_ world: World) throws {
        let page = try Page.load().side(world), now = Date(timeIntervalSince1970: page.now)
        for place in try Fixtures.dataset(world).places {
            let expected = try #require(page.places[place.id], "no page text for \(place.id)")
            for when in When.allCases {
                let summary = Overview.summarize(place, in: when, now: now)
                #expect([summary.line, summary.score.map { Num.short($0) } ?? "–"] == expected.lists[when.rawValue], "\(place.id) \(when)")
            }
        }
    }

    /// Every day in words, and what to take on it.
    @Test(arguments: World.allCases)
    func dayCards(_ world: World) throws {
        let page = try Page.load().side(world), now = Date(timeIntervalSince1970: page.now)
        let data = try Fixtures.dataset(world), engine = try Fixtures.engine()
        #expect(engine.ranks)
        for place in data.places {
            let expected = try #require(page.places[place.id])
            #expect(place.days.count == expected.days.count, "\(place.id)")
            for (day, want) in zip(place.days, expected.days) {
                let date = PlaceClock.civil(day.id), label = "\(place.id) \(want.day)"
                #expect(String(format: "%04d-%02d-%02d", date.year, date.month, date.day) == want.day, "\(place.id)")
                let say = DaySummary.make(place, day: day, now: now, minScore: data.minScore) { engine.suitName($0) }
                #expect(say.head == want.head, "\(label)")
                #expect(say.written == want.lines, "\(label)")
                #expect((4...7).contains(say.lines.count), "\(label)")
                #expect((say.gearPoor ? "If you go anyway" : engine.title(world)) == want.gearTitle, "\(label)")
                #expect(say.gearWhen == want.gearWhen, "\(label)")
                #expect(engine.tiles(world, say.gear).map { "\($0.label)|\($0.name)" } == want.tiles, "\(label)")
            }
        }
    }

    /// The card's lines where a spot names the tide it works at, on thunderstorm days and from a sheltered side:
    /// a newer forecast than the one above, held to the page the same way.
    @Test(arguments: World.allCases)
    func dayLinesWithTideAndThunder(_ world: World) throws {
        let page = try JSONDecoder().decode(PageLines.self, from: Fixtures.file("lines.json"))
        let now = Date(timeIntervalSince1970: page.now), engine = try Fixtures.engine()
        let data = try Payload.decode(world, script: Fixtures.file(world == .ski ? "lines-ski.js" : "lines-data.js"))
        var seen = Set<String>()
        for place in data.places {
            let expected = try #require(page.side(world)[place.id], "no page text for \(place.id)")
            #expect(place.days.count == expected.count, "\(place.id)")
            for (day, want) in zip(place.days, expected) {
                let say = DaySummary.make(place, day: day, now: now, minScore: data.minScore) { engine.suitName($0) }
                #expect(say.head == want.head, "\(place.id) \(want.day)")
                #expect(say.written == want.lines, "\(place.id) \(want.day)")
                for line in say.lines {
                    if line.text.contains("tide") { seen.insert("\(place.id) tide") }
                    if line.text.hasPrefix("Thunder") { seen.insert("thunder") }
                    if line.text.contains("sheltered") { seen.insert("sheltered") }
                    if line.text.hasPrefix("Buoy") { seen.insert("\(place.id) buoy") }
                    if line.text.hasPrefix("Early look") { seen.insert("\(place.id) early") }
                }
            }
        }
        #expect(seen.contains("thunder"))
        if world == .surf {
            // a tide line at the spots that name a tide, never at the one whose sea hardly moves
            #expect(seen.isSuperset(of: ["scheveningen tide", "viana-cabedelo tide", "pantin tide", "sheltered"]))
            #expect(!seen.contains("barceloneta tide"))
            // the buoy on the day that is not over yet, and the early look on the short seas alone
            #expect(seen.contains("viana-cabedelo buoy") && !seen.contains("scheveningen buoy"))
            #expect(seen.isSuperset(of: ["scheveningen early", "barceloneta early"]) && !seen.contains("pantin early"))
        }
    }

    /// The same days at later moments: the card is about the hours still ahead, of a window that has begun it tells
    /// what is left, and good hours that are over get a line of their own.
    @Test(arguments: World.allCases)
    func dayLinesLaterThatDay(_ world: World) throws {
        let page = try JSONDecoder().decode(PageLines.self, from: Fixtures.file("lines.json")), engine = try Fixtures.engine()
        let data = try Payload.decode(world, script: Fixtures.file(world == .ski ? "lines-ski.js" : "lines-data.js"))
        #expect(page.later.count >= 3)
        var over = 0
        for moment in page.later {
            let now = Date(timeIntervalSince1970: moment.now)
            for place in data.places {
                let expected = try #require(moment.side(world)[place.id])
                #expect(place.days.count == expected.count, "\(place.id)")
                for (day, want) in zip(place.days, expected) {
                    let say = DaySummary.make(place, day: day, now: now, minScore: data.minScore) { engine.suitName($0) }
                    #expect(say.head == want.head, "\(place.id) \(want.day) at \(now)")
                    #expect(say.written == want.lines, "\(place.id) \(want.day) at \(now)")
                    over += say.lines.filter { $0.verdict == .plain && $0.text.hasPrefix("Good hours were") }.count
                }
            }
        }
        #expect(over > 0)
    }

    /// The notes beside the map, for the hour a place opens on.
    @Test(arguments: World.allCases)
    func mapNotes(_ world: World) throws {
        let page = try Page.load().side(world), now = Date(timeIntervalSince1970: page.now)
        let engine = try Fixtures.engine()
        for place in try Fixtures.dataset(world).places {
            let expected = try #require(page.places[place.id])
            let today = try #require(place.currentDay(now: now))
            let report = HourFacts.report(place, hour: place.defaultHour(of: today, now: now)) { engine.suit($0) }
            #expect(report.when == expected.when, "\(place.id)")
            #expect(report.facts.map { "\($0.label)|\($0.text)\($0.note.isEmpty ? "" : " " + $0.note)" } == expected.facts, "\(place.id)")
        }
    }

    /// A camera films today only: what its frame says on the other days.
    @Test(arguments: World.allCases)
    func cameraOnOtherDays(_ world: World) throws {
        let page = try Page.load().side(world), now = Date(timeIntervalSince1970: page.now)
        let engine = try Fixtures.engine()
        var checked = 0
        for place in try Fixtures.dataset(world).places where CameraKind(place) != .none {
            let expected = try #require(page.places[place.id])
            for (day, want) in zip(place.days, expected.days) where day.id != place.clock.dayNumber(now) {
                let card = CameraWords.otherDay(place, day: day, now: now, later: engine.later, earlier: engine.earlier)
                #expect(card.title == want.camTitle, "\(place.id) \(want.day)")
                #expect(card.text == want.camText, "\(place.id) \(want.day)")
                checked += 1
            }
        }
        #expect(checked > 10)
    }
}

// MARK: - what to take

@MainActor
@Suite("What to take")
struct Gear {
    /// 1.2 m of wind chop with 25 kn straight onto the beach.
    let blownOut: [String: Double] = ["size": 1.2, "period": 5, "wind": 26, "onshore": 25, "cross": 5, "offshore": 0, "water": 9, "air": 6, "sun": 0]

    @Test func ranksAGroupBestFirst() throws {
        let engine = try Fixtures.engine()
        let board = try #require(engine.ranking(.surf, group: "Board",
                                                ["size": 1.4, "period": 6, "wind": 15, "onshore": 14, "cross": 5, "offshore": 0, "water": 9, "air": 6, "sun": 0]))
        #expect(board.rows.first?.on == true && board.rows.dropFirst().allSatisfy { !$0.on })
        let scores = board.rows.compactMap(\.score)
        #expect(scores == scores.sorted(by: >))
        #expect(board.rows.first?.grade == "Today's pick")
        #expect(!board.facts.isEmpty)
    }

    /// When the pick is to leave the board at home, nothing below it is offered as a second choice.
    @Test func leavingTheBoardAtHomeOffersNothingElse() throws {
        let engine = try Fixtures.engine()
        let board = try #require(engine.ranking(.surf, group: "Board", blownOut))
        #expect(board.rows.first?.name == "Leave the board at home")
        #expect(board.rows.count > 3)
        #expect(board.rows.dropFirst().allSatisfy { $0.grade == "Not today" && $0.off })
        // nothing to pack either: the "Also" group stays away
        #expect(!engine.tiles(.surf, blownOut).contains { $0.group == "Also" })
    }

    @Test func namesTheWetsuitForTheSentence() throws {
        let engine = try Fixtures.engine()
        #expect(engine.suit(["water": 9, "air": 6, "wind": 20]) == "a hooded 6/5 with thick boots and gloves")
        #expect(engine.suit(["water": 24, "air": 28, "wind": 5, "sun": 1]) == "boardshorts")
        // the day card's line names it by its tile
        #expect(engine.suitName(["water": 9, "air": 6, "wind": 20]) == "6/5 hooded")
        // without the ranking the sentence goes by the water alone, as the page does when the file is missing
        #expect(DaySummary.suitWords(["water": 9], nil) == "a 5/4 or 6/5 with boots, gloves and hood")
    }

    @Test func readsTheCameraLines() throws {
        let engine = try Fixtures.engine()
        #expect(engine.later.count == 10 && engine.earlier.count == 10)
        #expect(engine.later.contains { $0.surf != $0.ski })
    }

    @Test func doesWithoutScriptsThatDoNotLoad() {
        #expect(GearEngine(gear: "this is not javascript", view: "nor is this", jokes: nil) == nil)
    }

    /// The wind as the beach feels it, on a beach that faces west.
    @Test func splitsTheWind() {
        let onshore = DaySummary.windParts(speed: 10, from: 270, facing: 270)
        #expect(onshore.onshore == 10 && onshore.cross == 0 && onshore.offshore == 0)
        let offshore = DaySummary.windParts(speed: 10, from: 90, facing: 270)
        #expect(offshore.offshore == 10 && offshore.onshore == 0)
        let across = DaySummary.windParts(speed: 10, from: 0, facing: 270)
        #expect(across.cross == 10 && across.onshore == 0 && across.offshore == 0)
    }
}

// MARK: - the lists

@Suite("When")
struct Stretches {
    /// Friday 11 December 2026, late in the evening at the spot.
    let friday = Date(timeIntervalSince1970: 1_797_019_200)

    @Test func coversTheDaysOfAStretch() throws {
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        #expect(Overview.span(place, in: .today, now: friday) == "Fri 11")
        #expect(Overview.span(place, in: .weekend, now: friday) == "Sat 12 – Sun 13")
        #expect(Overview.days(place, in: .all, now: friday).first?.id == place.clock.dayNumber(friday))
        // on the Sunday the weekend is that day alone; on the Monday it is the next one
        #expect(Overview.span(place, in: .weekend, now: friday.addingTimeInterval(2 * 86_400)) == "Sun 13")
        #expect(Overview.span(place, in: .weekend, now: friday.addingTimeInterval(3 * 86_400)) == "Sat 19 – Sun 20")
    }

    @Test func aRowOpensTheDayItIsAbout() throws {
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        let weekend = Overview.summarize(place, in: .weekend, now: friday)
        let days = Overview.days(place, in: .weekend, now: friday).map(\.id)
        #expect(weekend.day.map(days.contains) == true)
        // on the last day of the forecast, a Thursday, there is no weekend left in it
        let late = Overview.summarize(place, in: .weekend, now: friday.addingTimeInterval(13 * 86_400))
        #expect(late.score == nil && late.day == nil && late.line == "No forecast for this weekend")
    }

    /// `friday` moved on by whole days: 3 is Monday 14, 6 Thursday 17, 13 Thursday 24, the forecast's last day.
    private func day(_ offset: Double) -> Date { friday.addingTimeInterval(offset * 86_400) }

    /// The next 3 days are today and the two after it, whatever the weekday.
    @Test func theNext3DaysAreTodayAndTwoMore() throws {
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        #expect(Overview.span(place, in: .threeDays, now: day(3)) == "Mon 14 – Wed 16")
        #expect(Overview.span(place, in: .threeDays, now: day(6)) == "Thu 17 – Sat 19")
        #expect(Overview.span(place, in: .threeDays, now: day(1)) == "Sat 12 – Mon 14")
        #expect(Overview.span(place, in: .threeDays, now: day(2)) == "Sun 13 – Tue 15")
        #expect(Overview.days(place, in: .threeDays, now: day(3)).map(\.id) == (0..<3).map { place.clock.dayNumber(day(3)) + $0 })
        // at the end of the forecast it is the days that are left
        #expect(Overview.span(place, in: .threeDays, now: day(12)) == "Wed 23 – Thu 24")
        #expect(Overview.span(place, in: .threeDays, now: day(13)) == "Thu 24")
    }

    /// The next 5 and the next 7 days go the same way: today and the days after it, whatever the weekday,
    /// and at the end of the forecast the days that are left.
    @Test func theNext5And7DaysAreTodayAndTheDaysAfterIt() throws {
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        // Monday, Thursday, Saturday, Sunday
        for (offset, five, seven) in [(3.0, "Mon 14 – Fri 18", "Mon 14 – Sun 20"), (6, "Thu 17 – Mon 21", "Thu 17 – Wed 23"),
                                      (1, "Sat 12 – Wed 16", "Sat 12 – Fri 18"), (2, "Sun 13 – Thu 17", "Sun 13 – Sat 19")] {
            #expect(Overview.span(place, in: .fiveDays, now: day(offset)) == five)
            #expect(Overview.span(place, in: .sevenDays, now: day(offset)) == seven)
            let today = place.clock.dayNumber(day(offset))
            #expect(Overview.days(place, in: .fiveDays, now: day(offset)).map(\.id) == (0..<5).map { today + $0 })
            #expect(Overview.days(place, in: .sevenDays, now: day(offset)).map(\.id) == (0..<7).map { today + $0 })
        }
        // from a Monday the next 7 days are the week; from any other day they run past its Sunday
        #expect(Overview.days(place, in: .sevenDays, now: day(3)) == Overview.days(place, in: .week, now: day(3)))
        #expect(Overview.days(place, in: .sevenDays, now: day(6)).count > Overview.days(place, in: .week, now: day(6)).count)
        // the forecast ends on Thursday 24
        #expect(Overview.span(place, in: .fiveDays, now: day(8)) == "Sat 19 – Wed 23")
        #expect(Overview.span(place, in: .fiveDays, now: day(10)) == "Mon 21 – Thu 24")
        #expect(Overview.span(place, in: .sevenDays, now: day(7)) == "Fri 18 – Thu 24")
        #expect(Overview.span(place, in: .sevenDays, now: day(10)) == "Mon 21 – Thu 24")
        #expect(Overview.span(place, in: .fiveDays, now: day(13)) == "Thu 24" && Overview.span(place, in: .sevenDays, now: day(13)) == "Thu 24")
    }

    /// This week is today to the coming Sunday: on a Saturday the weekend, on a Sunday that day alone.
    @Test func thisWeekEndsOnItsSunday() throws {
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        #expect(Overview.span(place, in: .week, now: day(3)) == "Mon 14 – Sun 20")
        #expect(Overview.days(place, in: .week, now: day(3)).count == 7)
        #expect(Overview.span(place, in: .week, now: day(6)) == "Thu 17 – Sun 20")
        #expect(Overview.span(place, in: .week, now: day(1)) == "Sat 12 – Sun 13")
        #expect(Overview.days(place, in: .week, now: day(1)) == Overview.days(place, in: .weekend, now: day(1)))
        #expect(Overview.span(place, in: .week, now: day(2)) == "Sun 13")
        #expect(Overview.days(place, in: .week, now: day(2)) == Overview.days(place, in: .today, now: day(2)))
        // a week whose Sunday lies past the forecast is the days that are left of it
        #expect(Overview.span(place, in: .week, now: day(10)) == "Mon 21 – Thu 24")
        // every stretch begins today and lies inside the whole forecast, and the week holds the next 3 days' share of it
        for offset in 0...13 {
            let now = day(Double(offset)), all = Overview.days(place, in: .all, now: now).map(\.id)
            for when in When.allCases where when != .weekend {
                let days = Overview.days(place, in: when, now: now).map(\.id)
                #expect(days.first == place.clock.dayNumber(now) && days == Array(all.prefix(days.count)), "\(when) on day \(offset)")
            }
        }
    }

    /// The day is the place's own: late on a Sunday evening by UTC it is Monday already at Scheveningen and on
    /// Palandöken, and still Sunday in Portugal.
    @Test func aStretchGoesByThePlacesOwnClock() throws {
        let surf = try Fixtures.dataset(.surf), ski = try Fixtures.dataset(.ski)
        let edge = Date(timeIntervalSince1970: 1_797_019_200 + 2 * 86_400 + 3.5 * 3_600)      // Sunday 13 December, 23:30 UTC
        let north = try #require(surf.byID["scheveningen"]), west = try #require(surf.byID["ribeira-dilhas"])
        let east = try #require(ski.byID["palandoken"])
        #expect(Overview.span(north, in: .week, now: edge) == "Mon 14 – Sun 20")
        #expect(Overview.span(west, in: .week, now: edge) == "Sun 13")
        #expect(Overview.span(east, in: .week, now: edge) == "Mon 14 – Sun 20")
        #expect(Overview.span(north, in: .threeDays, now: edge) == "Mon 14 – Wed 16")
        #expect(Overview.span(west, in: .threeDays, now: edge) == "Sun 13 – Tue 15")
        #expect(Overview.span(east, in: .threeDays, now: edge) == "Mon 14 – Wed 16")
        #expect(Overview.span(north, in: .fiveDays, now: edge) == "Mon 14 – Fri 18")
        #expect(Overview.span(west, in: .fiveDays, now: edge) == "Sun 13 – Thu 17")
        #expect(Overview.span(east, in: .fiveDays, now: edge) == "Mon 14 – Fri 18")
        #expect(Overview.span(north, in: .sevenDays, now: edge) == "Mon 14 – Sun 20")
        #expect(Overview.span(west, in: .sevenDays, now: edge) == "Sun 13 – Sat 19")
        #expect(Overview.span(east, in: .sevenDays, now: edge) == "Mon 14 – Sun 20")
    }

    /// A row is about the stretch: its window touches it, its hour and the day it opens lie in it, and the
    /// list is in the order of what the stretch holds.
    @Test(arguments: World.allCases)
    func theListFollowsTheStretch(_ world: World) throws {
        let data = try Fixtures.dataset(world), now = day(3)
        for when in When.allCases {
            var summaries: [String: PlaceSummary] = [:]
            for place in data.places {
                let summary = Overview.summarize(place, in: when, now: now), days = Overview.days(place, in: when, now: now)
                summaries[place.id] = summary
                let first = try #require(days.first), last = try #require(days.last), hours = place.hours
                let from = hours[first.all.lowerBound].time, to = hours[last.all.upperBound - 1].end
                #expect(summary.day.map { days.map(\.id).contains($0) } == true, "\(place.id) \(when)")
                if let window = summary.window {
                    #expect(window.start < to && window.end > from && summary.score == window.best, "\(place.id) \(when)")
                    #expect(!place.windows.contains { $0.end > now && $0.start < to && $0.end > from && $0.best > window.best }, "\(place.id) \(when)")
                } else {
                    #expect(!place.windows.contains { $0.end > now && $0.start < to && $0.end > from }, "\(place.id) \(when)")
                    // the best hour still ahead; of a stretch that is over (today, in the evening) the best it had
                    let light = days.flatMap(\.light), left = light.filter { hours[$0].time.addingTimeInterval(3_600) > now }
                    #expect(summary.score == (left.isEmpty ? light : left).map { hours[$0].score }.max(), "\(place.id) \(when)")
                    #expect(summary.bestIndex.map { hours[$0].time >= from && hours[$0].time < to } == true, "\(place.id) \(when)")
                }
            }
            let ranked = Overview.ranked(data.places, summaries: summaries)
            let ranks = ranked.map { summaries[$0.id]?.rank ?? 0 }
            #expect(ranks == ranks.sorted(by: >), "\(when)")
            // a place with a window in the stretch stands above every place without one
            let windows = ranked.map { summaries[$0.id]?.hasWindow == true }
            #expect(!zip(windows, windows.dropFirst()).contains { !$0 && $1 }, "\(when)")
        }
        // a longer stretch never holds less: the score of a place can only stay or rise from 3 days to 5, to 7 (the week, on this Monday), to the whole forecast
        for place in data.places {
            let rank = { (when: When) in Overview.summarize(place, in: when, now: now).rank }
            #expect(rank(.threeDays) <= rank(.fiveDays) && rank(.fiveDays) <= rank(.sevenDays) && rank(.sevenDays) == rank(.week) && rank(.week) <= rank(.all), "\(place.id)")
        }
    }

    /// A place without a scored day has no day in any stretch: its row says so in the stretch's words, has no
    /// score, opens no day and stands under every place that has one.
    @Test func aStretchWithoutADaySaysSo() throws {
        let data = try Fixtures.dataset(.surf), place = try #require(data.byID["scheveningen"])
        let bare = Place(world: place.world, id: "bare", name: "Bare", country: place.country, countryName: place.countryName, region: place.region,
                         clock: place.clock, latitude: nil, longitude: nil, notes: nil, webcam: nil, hours: [], windows: [], kind: place.kind)
        for (when, line) in [(When.threeDays, "No forecast for in the next 3 days"), (.fiveDays, "No forecast for in the next 5 days"),
                             (.sevenDays, "No forecast for in the next 7 days"), (.week, "No forecast for this week")] {
            let summary = Overview.summarize(bare, in: when, now: friday)
            #expect(Overview.days(bare, in: when, now: friday).isEmpty && Overview.span(bare, in: when, now: friday) == "not in this forecast")
            #expect(summary.line == line && summary.score == nil && summary.day == nil && summary.window == nil)
            let summaries = [bare.id: summary, place.id: Overview.summarize(place, in: when, now: friday)]
            #expect(Overview.ranked([bare, place], summaries: summaries).map(\.id) == [place.id, bare.id])
        }
    }

    /// The picker's order, and the names a stored choice and `-when` go by.
    @Test func theStretchesKeepTheirOrderAndNames() {
        #expect(When.allCases.map(\.rawValue) == ["today", "3days", "5days", "7days", "weekend", "week", "all"])
        #expect(When.allCases.map(\.title) == ["Today", "3 days", "5 days", "7 days", "Weekend", "Week", "2 weeks"])
        #expect(When.allCases.map(\.phrase) == ["today", "in the next 3 days", "in the next 5 days", "in the next 7 days", "this weekend", "this week", "in the next 2 weeks"])
    }
}

// MARK: - the data files as the bot writes them

@Suite("Reading the data files")
struct DataFiles {
    @Test(arguments: World.allCases)
    func decodesPlacesWithTheirDays(_ world: World) throws {
        let data = try Fixtures.dataset(world)
        #expect(Set(data.places.map(\.id)).count == data.places.count)
        #expect(data.countries.map(\.count).reduce(0, +) == data.places.count)
        #expect(data.feedBase.hasPrefix("https://"))
        #expect(data.defaults.allSatisfy { data.byID[$0] != nil })
        for place in data.places {
            #expect(!place.days.isEmpty, "\(place.id)")
            #expect(zip(place.hours, place.hours.dropFirst()).allSatisfy { $0.time < $1.time && $0.end <= $1.time }, "\(place.id)")
            #expect(place.days.flatMap(\.light).allSatisfy { place.hours[$0].isDay }, "\(place.id)")
            #expect(place.days.allSatisfy { day in day.all.allSatisfy { place.clock.dayNumber(place.hours[$0].time) == day.id } }, "\(place.id)")
            switch place.kind {
            case .surf(let info): #expect(info.hours.count == place.hours.count && info.hours.allSatisfy { $0.surf >= 0 })
            case .ski(let info): #expect(info.hours.count == place.hours.count)
            }
        }
    }

    @Test func ownSpotsAreTheDefaults() throws {
        #expect(try Fixtures.dataset(.surf).defaults == ["scheveningen", "wijk-aan-zee"])
        #expect(try Fixtures.dataset(.ski).defaults.isEmpty)
    }

    /// The coast table, the hand-set swell window, and an entry from before sizes were measured at the beach.
    @Test func readsTheCoastOfEverySpot() throws {
        let surf = try Fixtures.dataset(.surf)
        let table = try #require(surf.byID["cadzand"]?.surf), byHand = try #require(surf.byID["scheveningen"]?.surf)
        let shares = try #require(table.reachTable)
        #expect(shares.count == 36 && byHand.reachTable == nil)
        #expect(abs(table.reach(5) - (shares[0] + shares[1]) / 2) < 1e-9)       // half-way between two entries of the table
        #expect(abs(table.reach(355) - (shares[35] + shares[0]) / 2) < 1e-9)    // and around north
        #expect(byHand.reach(300) == 1)
        #expect(table.reachByPeriod == nil && table.reach(5, period: 12) == table.reach(5))       // a file from before the sea floor
        var floor = table
        floor.reachByPeriod = ReachTables(periods: [7, 10, 13, 16], rows: [40, 60, 80, 120].map { Array(repeating: $0, count: 36) })
        #expect(floor.reach(5, period: 4) == 0.4 && abs(floor.reach(5, period: 8.5) - 0.5) < 1e-9 && abs(floor.reach(5, period: 20) - 1.2) < 1e-9)
        #expect(floor.reach(5) == table.reach(5))
        #expect(ReachTables(periods: [7, 10], rows: [[1]]) == nil)
        let old = try #require(surf.byID["areia-branca"]?.surf)        // carried over by the bot: no "sf" in the file
        let hour = try #require(old.hours.first { $0.height > 0.5 })
        #expect(hour.surf == old.surf(height: hour.height, direction: hour.swellDir, period: hour.period))
    }

    /// How far a place is, the order that makes, and the links to the two map apps.
    @Test func knowsHowFarThePlacesAre() throws {
        let data = try Fixtures.dataset(.surf)
        let schev = try #require(data.byID["scheveningen"]), here = Whereabouts(latitude: 52.0705, longitude: 4.3007)       // The Hague
        let km = try #require(here.kilometres(to: schev))
        #expect(km > 3 && km < 6)
        #expect(Whereabouts.words(0.3) == "<1 km" && Whereabouts.words(4.4) == "4 km")
        #expect(abs(here.kilometres(41.0082, 28.9784) - 2_236) < 2)            // Istanbul, by the law of cosines
        let near = here.nearestFirst(data.places)
        #expect(near.count == data.places.count)
        let distances = near.map { here.kilometres(to: $0) ?? .infinity }
        #expect(distances == distances.sorted() && near.first?.country == "NL")
        #expect(MapsLink.google(schev)?.absoluteString == "https://www.google.com/maps/search/?api=1&query=\(schev.latitude!),\(schev.longitude!)")
        #expect(MapsLink.apple(schev)?.host() == "maps.apple.com")
    }

    @Test func findsCamerasAndCalendars() throws {
        let surf = try Fixtures.dataset(.surf), ski = try Fixtures.dataset(.ski)
        let scheveningen = try #require(surf.byID["scheveningen"])
        #expect(CameraKind(scheveningen) == .play(player: try #require(scheveningen.cam), page: try #require(scheveningen.webcam)))
        #expect(try CameraKind(#require(ski.byID["winterberg"])) == .none)
        #expect(surf.calendarScores == [5, 6, 7, 8])
        #expect(surf.feedURL(for: scheveningen)?.absoluteString.hasSuffix("/cal/scheveningen.ics") == true)
        #expect(surf.feedURL(for: scheveningen, from: 5)?.absoluteString.hasSuffix("/cal/scheveningen.ics") == true)
        #expect(surf.feedURL(for: scheveningen, from: 7)?.absoluteString.hasSuffix("/cal/7/scheveningen.ics") == true)
    }

    @Test func refusesWhatIsNotADataFile() {
        #expect(throws: (any Error).self) { try Payload.decode(.surf, script: Data("<html>not found</html>".utf8)) }
        #expect(throws: (any Error).self) { try Payload.decode(.surf, script: Data("window.SURF={\"spots\":[]};".utf8)) }
    }

    /// A place whose lists do not line up is left out instead of taking the app down.
    @Test func leavesOutAPlaceWithAShortList() throws {
        var script = try Fixtures.text("ski.js")
        let before = try Fixtures.dataset(.ski).places.count
        let range = try #require(script.range(of: "\"ws\":["))
        script.replaceSubrange(range, with: "\"ws\":[7,")
        #expect(try Payload.decode(.ski, script: Data(script.utf8)).places.count == before - 1)
    }
}

// MARK: - small parts

@Suite("Bearings and numbers")
struct Helpers {
    @Test func compass() {
        #expect(Geo.compass(0) == "N")
        #expect(Geo.compass(349) == "N")
        #expect(Geo.compass(300) == "WNW")
        #expect(Geo.compass(-90) == "W")
        #expect(Geo.angDiff(350, 10) == 20)
    }

    @Test func arcsWrapOverNorth() {
        let arc = Arc(start: 260, end: 20)
        #expect(arc.contains(300) && arc.contains(10) && !arc.contains(100))
        #expect(arc.reach(300) == 1)
        #expect(arc.reach(140) == 0)                                    // 60 degrees or more outside: nothing gets in
        #expect(abs(arc.reach(40) - cos(30 * Double.pi / 180)) < 1e-9)   // 20 degrees outside
    }

    /// The page rounds with JavaScript's `Math.round`: halves go up, also below zero.
    @Test func roundsLikeThePage() {
        #expect(Num.short(6.5) == "6.5")
        #expect(Num.short(7.04) == "7")
        #expect(Num.one(1) == "1.0")
        #expect(Num.one(-0.85) == "-0.8")
        #expect(Num.one(-0.04) == "0.0")
        #expect(Num.minus(-6.5) == "−6")
        #expect(Num.int(2.5) == 3)
    }

    @Test func bands() {
        #expect(Band(score: 8, minScore: 5) == .fire)
        #expect(Band(score: 6.5, minScore: 5) == .good)
        #expect(Band(score: 5, minScore: 5) == .ok)
        #expect(Band(score: 4.9, minScore: 5) == .flat)
    }
}

@Suite("Time at a place")
struct Clock {
    let amsterdam = PlaceClock(identifier: "Europe/Amsterdam")
    /// Friday 11 December 2026, 16:21 in Amsterdam.
    let now = Date(timeIntervalSince1970: 1_797_002_505)

    @Test func readsTheLocalDayAndHour() {
        #expect(amsterdam.hhmm(now) == "16:21")
        #expect(amsterdam.dayLabel(now) == "Fri 11")
        #expect(amsterdam.dateLabel(now) == "Fri 11 Dec")
        #expect(amsterdam.city == "Amsterdam")
        #expect(PlaceClock(identifier: "Europe/Istanbul").hhmm(now) == "18:21")
        #expect(PlaceClock(identifier: "Europe/Bucharest").hhmm(now) == "17:21")
    }

    @Test func namesDays() {
        #expect(amsterdam.dayName(now, now: now) == "Today")
        #expect(amsterdam.dayName(now.addingTimeInterval(86_400), now: now, lower: true) == "tomorrow")
        #expect(amsterdam.dayName(now.addingTimeInterval(-86_400), now: now) == "Yesterday")
        #expect(amsterdam.dayName(now.addingTimeInterval(3 * 86_400), now: now) == "Monday")
        #expect(amsterdam.dayName(now.addingTimeInterval(8 * 86_400), now: now) == "Sat 19 Dec")
    }

    @Test func findsMidnightAcrossAClockChange() {
        // 29 March 2026: the clocks go forward in Amsterdam
        let day = amsterdam.dayNumber(Date(timeIntervalSince1970: 1_774_778_400))
        let start = amsterdam.start(ofDay: day), next = amsterdam.start(ofDay: day + 1)
        #expect(amsterdam.hhmm(start) == "00:00" && amsterdam.hhmm(next) == "00:00")
        #expect(next.timeIntervalSince(start) == 23 * 3_600)
        #expect(PlaceClock.civil(day).month == 3 && PlaceClock.civil(day).day == 29)
    }
}

/// Speed-ups must not change an answer: each shortcut against the plain way it replaces.
struct ShortcutTests {
    /// `PlaceClock` keeps one offset for the stretch around now in which the clocks do not change. Whatever
    /// the moment, inside that stretch or years away from it, it must say what the zone itself says.
    @Test func clockAgreesWithTheZone() {
        for name in ["Europe/Amsterdam", "Europe/Istanbul", "Africa/Casablanca", "Europe/Lisbon", "America/Los_Angeles", "Australia/Sydney"] {
            let zone = TimeZone(identifier: name)!, clock = PlaceClock(identifier: name)
            var date = Date().addingTimeInterval(-400 * 86_400)
            let end = Date().addingTimeInterval(400 * 86_400)
            while date < end {
                #expect(clock.secondsFromGMT(date) == zone.secondsFromGMT(for: date), "\(name) at \(date)")
                let local = Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
                #expect(clock.hour(date) == ((local % 86_400) + 86_400) % 86_400 / 3_600)
                date = date.addingTimeInterval(3_600 * 7 + 1_800)
            }
        }
    }

    /// The repository can ask for a newer app: versions compare number by number.
    @Test func knowsAnOlderVersion() throws {
        let asked = try JSONDecoder().decode(AppRequirement.self, from: Data(#"{"minimum": "1.10", "message": "", "url": ""}"#.utf8))
        #expect(asked.outdates("1.9") && asked.outdates("1.0") && asked.outdates("0.99"))
        #expect(!asked.outdates("1.10") && !asked.outdates("1.10.1") && !asked.outdates("2.0"))
        #expect(!AppRequirement(minimum: nil).outdates("1.0") && !AppRequirement(minimum: "").outdates("1.0"))
        #expect(AppRequirement(minimum: "1.0.1").outdates("1.0") && !AppRequirement(minimum: "1.0").outdates("1.0"))
    }

    /// The sum the app plays out for an hour's score is the forecast's own score, for every scored hour of the
    /// fixture's spots.
    @Test func theScoreStoryAddsUpToTheScore() throws {
        var told = 0, agreed = 0
        for place in try Fixtures.dataset(.surf).places {
            guard case .surf(let info) = place.kind else { continue }
            for index in place.hours.indices where place.hours[index].isDay {
                guard let story = ScoreStory.surf(info, hour: info.hours[index], core: place.hours[index]) else { continue }
                told += 1
                if story.agrees { agreed += 1 }
            }
        }
        #expect(told > 100)
        // not all: one spot of the fixture is an entry carried over from an older run, without its sizes at the
        // beach. A reading that sits on a limit of the tables is taken a hair under it where that makes the sum
        // come out (the file rounds; `ScoreStory.settled`): without that, one hour in sixteen disagreed
        #expect(Double(agreed) >= Double(told) * 0.97, "\(agreed) of \(told) sums agree with the forecast's score")
    }

    /// The same on the mountain: `score_ski()` retold from the tables in `ski.js`, for every lift hour of the
    /// fixture's resorts.
    @Test func theSkiScoreStoryAddsUpToTheScore() throws {
        var told = 0, agreed = 0
        for place in try Fixtures.dataset(.ski).places {
            guard case .ski(let info) = place.kind else { continue }
            #expect(info.rules != nil, "the ski file's tables are read")
            for index in place.hours.indices where place.hours[index].isDay {
                guard let story = ScoreStory.ski(info, hour: info.hours[index], core: place.hours[index]) else { continue }
                told += 1
                if story.agrees { agreed += 1 }
                // a ceiling is only told where it brought the sum down
                for step in story.steps { if let cap = step.cap, let from = step.from { #expect(from > cap) } }
            }
        }
        #expect(told > 100)
        #expect(Double(agreed) >= Double(told) * 0.97, "\(agreed) of \(told) sums agree with the forecast's score")
    }

    /// A ceiling that is told brings the sum down, and says from where: one the sum is already under is left out.
    @Test func aCeilingIsToldOnlyWhereItHolds() throws {
        var held = 0
        for place in try Fixtures.dataset(.surf).places {
            guard case .surf(let info) = place.kind else { continue }
            for index in place.hours.indices where place.hours[index].isDay {
                guard let story = ScoreStory.surf(info, hour: info.hours[index], core: place.hours[index]) else { continue }
                for step in story.steps {
                    guard let cap = step.cap else { continue }
                    held += 1
                    #expect(step.from.map { $0 > cap } == true)
                    #expect(step.points == nil)
                }
            }
        }
        #expect(held > 0)
    }

    /// Notes come with the same file: for a place or for everyone, and between two days when it says so.
    @Test func readsTheNotes() throws {
        let file = #"{"minimum": "1.0", "notes": [{"place": "kartalkaya", "kind": "memory", "title": "In memory", "text": "…"}, {"title": "Hello", "from": "2026-12-01", "until": "2026-12-31"}, {"place": "x"}]}"#
        let asked = try JSONDecoder().decode(AppRequirement.self, from: Data(file.utf8))
        let notes = try #require(asked.notes)
        #expect(notes.count == 3 && notes[0].isMemory && notes[0].place == "kartalkaya" && !notes[1].isMemory)
        let inside = ISO8601DateFormatter().date(from: "2026-12-14T10:00:00Z")!, after = ISO8601DateFormatter().date(from: "2027-01-02T10:00:00Z")!
        #expect(notes[0].shows(on: inside) && notes[0].shows(on: after))
        #expect(notes[1].shows(on: inside) && !notes[1].shows(on: after))
        #expect(!notes[2].shows(on: inside))        // nothing to say
        #expect(try JSONDecoder().decode(AppRequirement.self, from: Data(#"{"minimum": "1.0"}"#.utf8)).notes == nil)
    }

    /// One decimal as digits must read exactly like the format string it replaced.
    @Test func numbersReadTheSame() {
        var x = -30.0
        while x < 130 {
            let v = Num.round(x * 10) / 10
            #expect(Num.one(x) == String(format: "%.1f", v == 0 ? 0 : v), "\(x)")
            #expect(Num.short(x) == (v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)), "\(x)")
            x += 0.013
        }
        for x in [0.0, -0.0, 0.04, -0.04, -0.05, 0.05, 9.95, -9.95, 99.949, 1e9, .nan, .infinity] {
            let v = Num.round(x * 10) / 10
            #expect(Num.one(x) == String(format: "%.1f", v == 0 ? 0 : v), "\(x)")
        }
    }
}

// MARK: - the tide and the thunderstorm in the score

/// Two small data files as the bot writes them (`to_data()` and `to_ski_data()` were run on made-up hours, and
/// the scores are `score_hour()`'s and `score_ski()`'s own): spots that name the tide they work at, with hours
/// all round the tide, and hours with a thunderstorm at sea and on the mountain.
private enum Synthetic {
    static let surf = #"""
        window.SURF={"generated":1797314400,"min_score":5.0,"forecast_days":14,"min_window_hours":2,"past_days":0,"defaults":[],"feed_base":"https://example.org/","cal_scores":[5.0],"home_up_to":5.0,"cal_alarm":"06:00","countries":{"NL":"Netherlands","PT":"Portugal","MA":"Morocco","TR":"Türkiye"},
        "profiles":{"windswell":{"flat":0.5,"mild":0.7,"best":[1.5,2.5],"too_big":null,"chop_t":6,"chop_h":1.2,"swell_t":8,"ref_t":8,"size":[[0.5,0.0],[0.7,0.5],[1.0,1.0],[1.5,2.5],[2.5,3.5],[null,3.0]],"period":[[6,0.0],[7,1.0],[8,2.0],[10,3.0],[null,3.5]]},"groundswell":{"flat":0.5,"mild":0.8,"best":[1.6,2.3],"too_big":3.0,"chop_t":7,"chop_h":2.0,"swell_t":11,"ref_t":12,"size":[[0.5,0.0],[0.8,1.0],[1.2,2.0],[1.6,3.0],[2.3,3.5],[3.0,1.5],[null,0.5]],"period":[[7,0.0],[9,0.5],[11,1.5],[13,2.5],[null,3.0]]}},"trains":{"mean_models":["meteofrance_wave"],"to_peak":1.18},
        "rules":{"thunder":[95,96,99],"thunder_cap":2.0,"tide":{"bands":{"low":[0.0,0.35],"low-mid":[0.0,0.6],"mid":[0.3,0.7],"mid-high":[0.4,1.0],"high":[0.65,1.0]},"inside":0.5,"outside":-1.5,"fade":0.35,"min_range":0.5}},"spots":[
        {"id":"lowmid","name":"Lowmid","country":"PT","region":"Test","tz":"Europe/Lisbon","facing":300,"from":300,"lat":39.0,"lon":-9.4,"mlat":39.0,"mlon":-9.5,"good":[240,0],"profile":"groundswell","exposure":1.0,"bias":0.0,"tide_pref":"low-mid","tide_flow":"rising","t0":1797325200,"score":[5.0,7.5,8.0,4.0,3.5,7.6,6.2,5.5,2.0,2.0,2.0,8.0,0.0,6.0],"sf":[0.78,0.91,1.05,1.04,0.82,0.96,0.95,1.1,0.86,0.87,1.0,1.15,0.78,0.91],"wh":[0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0],"wt":[9,10,11,9,10,11,9,10,11,9,10,11,9,10],"wd":[300,295,290,300,295,290,300,295,290,300,295,290,300,295],"ws":[4,4,4,9,9,4,4,4,16,4,4,4,22,7],"wg":[8,8,8,13,13,8,8,8,20,8,8,8,26,11],"wdir":[120,120,120,300,300,120,120,120,30,120,120,120,300,210],"kind":"gggnngggcgggnc","day":"11111111111111","windows":[],"wc":[1,1,2,3,3,1,1,0,61,95,99,1,96,1],"tc":[14,14,14,14,14,14,14,14,14,14,14,14,14,14],"tide":[-1.0,-0.4,-0.4,0.2,0.22,0.4,0.56,0.9,1.0,-0.6,0.8,null,-0.1,0.04],"tl":[0.0,0.3,0.3,0.6,0.61,0.7,0.78,0.95,1.0,0.2,0.9,null,0.45,0.52],"tf":"rrfrfrfrfrf-rf","sst":[16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0]},
        {"id":"high","name":"High","country":"PT","region":"Test","tz":"Europe/Lisbon","facing":300,"from":300,"lat":39.0,"lon":-9.4,"mlat":39.0,"mlon":-9.5,"good":[240,0],"profile":"groundswell","exposure":1.0,"bias":0.0,"tide_pref":"high","tide_flow":"falling","t0":1797325200,"score":[4.5,5.5,6.5,3.3,3.3,8.0,7.5,7.0,4.0,2.0,2.0,8.0,0.0,5.4],"sf":[0.78,0.91,1.05,1.04,0.82,0.96,0.95,1.1,0.86,0.87,1.0,1.15,0.78,0.91],"wh":[0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0],"wt":[9,10,11,9,10,11,9,10,11,9,10,11,9,10],"wd":[300,295,290,300,295,290,300,295,290,300,295,290,300,295],"ws":[4,4,4,9,9,4,4,4,16,4,4,4,22,7],"wg":[8,8,8,13,13,8,8,8,20,8,8,8,26,11],"wdir":[120,120,120,300,300,120,120,120,30,120,120,120,300,210],"kind":"gggnngggcgggnc","day":"11111111111111","windows":[],"wc":[1,1,2,3,3,1,1,0,61,95,99,1,96,1],"tc":[14,14,14,14,14,14,14,14,14,14,14,14,14,14],"tide":[-1.0,-0.4,-0.4,0.2,0.22,0.4,0.56,0.9,1.0,-0.6,0.8,null,-0.1,0.04],"tl":[0.0,0.3,0.3,0.6,0.61,0.7,0.78,0.95,1.0,0.2,0.9,null,0.45,0.52],"tf":"rrfrfrfrfrf-rf","sst":[16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0]},
        {"id":"mid","name":"Mid","country":"PT","region":"Test","tz":"Europe/Lisbon","facing":300,"from":300,"lat":39.0,"lon":-9.4,"mlat":39.0,"mlon":-9.5,"good":[240,0],"profile":"groundswell","exposure":1.0,"bias":0.0,"tide_pref":"mid","t0":1797325200,"score":[4.7,7.5,8.5,4.0,4.0,8.5,6.7,5.9,2.2,2.0,2.0,8.0,0.0,6.5],"sf":[0.78,0.91,1.05,1.04,0.82,0.96,0.95,1.1,0.86,0.87,1.0,1.15,0.78,0.91],"wh":[0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0],"wt":[9,10,11,9,10,11,9,10,11,9,10,11,9,10],"wd":[300,295,290,300,295,290,300,295,290,300,295,290,300,295],"ws":[4,4,4,9,9,4,4,4,16,4,4,4,22,7],"wg":[8,8,8,13,13,8,8,8,20,8,8,8,26,11],"wdir":[120,120,120,300,300,120,120,120,30,120,120,120,300,210],"kind":"gggnngggcgggnc","day":"11111111111111","windows":[],"wc":[1,1,2,3,3,1,1,0,61,95,99,1,96,1],"tc":[14,14,14,14,14,14,14,14,14,14,14,14,14,14],"tide":[-1.0,-0.4,-0.4,0.2,0.22,0.4,0.56,0.9,1.0,-0.6,0.8,null,-0.1,0.04],"tl":[0.0,0.3,0.3,0.6,0.61,0.7,0.78,0.95,1.0,0.2,0.9,null,0.45,0.52],"tf":"rrfrfrfrfrf-rf","sst":[16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0]},
        {"id":"plain","name":"Plain","country":"PT","region":"Test","tz":"Europe/Lisbon","facing":300,"from":300,"lat":39.0,"lon":-9.4,"mlat":39.0,"mlon":-9.5,"good":[240,0],"profile":"groundswell","exposure":1.0,"bias":0.0,"t0":1797325200,"score":[5.0,7.0,8.0,3.5,3.5,8.0,7.0,7.0,3.5,2.0,2.0,8.0,0.0,6.0],"sf":[0.78,0.91,1.05,1.04,0.82,0.96,0.95,1.1,0.86,0.87,1.0,1.15,0.78,0.91],"wh":[0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0,1.1,1.2,0.9,1.0],"wt":[9,10,11,9,10,11,9,10,11,9,10,11,9,10],"wd":[300,295,290,300,295,290,300,295,290,300,295,290,300,295],"ws":[4,4,4,9,9,4,4,4,16,4,4,4,22,7],"wg":[8,8,8,13,13,8,8,8,20,8,8,8,26,11],"wdir":[120,120,120,300,300,120,120,120,30,120,120,120,300,210],"kind":"gggnngggcgggnc","day":"11111111111111","windows":[],"wc":[1,1,2,3,3,1,1,0,61,95,99,1,96,1],"tc":[14,14,14,14,14,14,14,14,14,14,14,14,14,14],"tide":[-1.0,-0.4,-0.4,0.2,0.22,0.4,0.56,0.9,1.0,-0.6,0.8,null,-0.1,0.04],"tl":[0.0,0.3,0.3,0.6,0.61,0.7,0.78,0.95,1.0,0.2,0.9,null,0.45,0.52],"tf":"rrfrfrfrfrf-rf","sst":[16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0,16.0]}]};
        """#

    static let ski = #"""
        window.SKI={"generated":1797314400,"min_score":5.0,"forecast_days":14,"min_window_hours":2,"past_days":0,"defaults":[],"feed_base":"https://example.org/","countries":{"TR":"Türkiye","AT":"Austria","CH":"Switzerland","FR":"France","IT":"Italy","DE":"Germany","RO":"Romania","BG":"Bulgaria"},"cal_scores":[5.0],"home_up_to":5.0,"cal_alarm":"06:00","lifts":[9,16],
        "rules":{"base":[[10,0.0],[30,0.5],[60,1.0],[120,1.5],[null,2.0]],"fresh":[[2,0.0],[5,0.5],[10,1.5],[20,2.5],[35,3.5],[null,4.0]],"wind":[[15,1.5],[30,0.75],[45,-1.0],[null,-2.5]],"sky":{"clear":2.0,"partly":1.0,"overcast":0.0,"snow":0.0,"fog":-1.5},"thin":10,"powder":10,"gust_hold":70,"gust_stop":90,"fog_vis":1000,"thunder":[95,96,99],"thunder_cap":2.0},"spots":[
        {"id":"peak","name":"Peak","country":"AT","region":"Test","tz":"Europe/Vienna","bias":0.0,"lat":47.0,"lon":10.0,"base":1300,"top":2800,"elev":2300,"avalanche":"https://avalanche.report/bulletin/latest","t0":1797321600,"t":[0,1,2,3,4,5,6,7,24,25,26,27,28,29,30,31],"score":[6.0,2.0,4.5,2.0,4.8,2.0,8.5,5.0,5.2,2.0,4.5,2.0,5.5,2.0,7.8,5.0],"sf":[0.0,0.0,0.0,0.0,0.4,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.4,0.0,0.0,0.0],"rn":[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0],"fr":[0,12,3,25,6,0,14,1,0,12,3,25,6,0,14,1],"sd":[80,81,82,83,84,85,86,87,88,89,90,91,92,93,94,95],"tc":[-6.0,-5.0,-4.0,-6.0,-5.0,-4.0,-6.0,-5.0,-4.0,-6.0,-5.0,-4.0,-6.0,-5.0,-4.0,-6.0],"ta":[-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11,-11],"ws":[8,11,14,17,20,8,11,14,17,20,8,11,14,17,20,8],"wg":[25,25,25,25,25,25,25,25,25,25,25,25,25,25,25,25],"wdir":[250,250,250,250,250,250,250,250,250,250,250,250,250,250,250,250],"wc":[1,95,3,96,73,99,0,2,1,95,3,96,73,99,0,2],"cc":[10,95,80,100,100,90,5,50,10,95,80,100,100,90,5,50],"vis":[20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0,20.0],"fl":[1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500,1500],"kind":"cpopsophcpopsoph","day":"1111111111111111","windows":[]}
        ]};
        """#

    static func dataset(_ world: World) throws -> Dataset {
        try Payload.decode(world, script: Data((world == .ski ? ski : surf).utf8))
    }
}

@Suite("Tide and thunderstorm")
struct TideAndThunder {
    /// The new fields are read, and a file from before them (the fixtures) reads as it did.
    @Test func readsTheNewFields() throws {
        let surf = try Synthetic.dataset(.surf), ski = try Synthetic.dataset(.ski)
        #expect(surf.calendarAlarm == "06:00" && ski.calendarAlarm == "06:00")
        let spot = try #require(surf.byID["lowmid"]?.surf)
        #expect(spot.tidePref == "low-mid" && spot.tideFlow == "rising")
        #expect(spot.tideBand.map { [$0.low, $0.high] } == [0, 0.6])
        #expect(spot.rules?.thunder == [95, 96, 99] && spot.rules?.thunderCap == 2)
        #expect(spot.rules?.tide?.inside == 0.5 && spot.rules?.tide?.outside == -1.5 && spot.rules?.tide?.fade == 0.35)
        #expect(spot.hours[0].tideLevel == 0 && spot.hours[0].tideRising == true)
        #expect(spot.hours[2].tideLevel == 0.3 && spot.hours[2].tideRising == false)
        #expect(spot.hours[11].tideLevel == nil && spot.hours[11].tideRising == nil)      // "-": the tide plays no part
        // a coast where the wrong tide costs less than the table says (`tide_out`)
        let mild = Synthetic.surf.replacingOccurrences(of: "\"tide_pref\":\"mid\",", with: "\"tide_pref\":\"mid\",\"tide_out\":-0.5,")
        let own = try Payload.decode(.surf, script: Data(mild.utf8))
        #expect(own.byID["mid"]?.surf?.rules?.tide?.outside == -0.5 && own.byID["lowmid"]?.surf?.rules?.tide?.outside == -1.5)
        let plain = try #require(surf.byID["plain"]?.surf)
        #expect(plain.tidePref == nil && plain.tideBand == nil)
        let peak = try #require(ski.byID["peak"]?.ski)
        #expect(peak.avalanche?.absoluteString == "https://avalanche.report/bulletin/latest")
        #expect(peak.rules?.thunder == [95, 96, 99] && peak.rules?.thunderCap == 2)

        let old = try Fixtures.dataset(.surf), oldSki = try Fixtures.dataset(.ski)
        #expect(old.calendarAlarm == nil && oldSki.calendarAlarm == nil)
        #expect(old.places.allSatisfy { $0.surf?.rules == nil && $0.surf?.tideBand == nil })
        #expect(oldSki.places.allSatisfy { $0.ski?.avalanche == nil && $0.ski?.rules?.thunder.isEmpty != false })
    }

    /// A spot whose tide list is short is left out like one with any other short list.
    @Test func leavesOutASpotWithAShortTideList() throws {
        let all = try Synthetic.dataset(.surf).places.count
        #expect(all == 4)
        var levels = Synthetic.surf
        levels.replaceSubrange(try #require(levels.range(of: #""tl":[0.0,0.3,"#)), with: #""tl":[0.3,"#)
        #expect(try Payload.decode(.surf, script: Data(levels.utf8)).places.count == all - 1)
        var flows = Synthetic.surf
        flows.replaceSubrange(try #require(flows.range(of: #""tf":"rrf"#)), with: #""tf":"rf"#)
        #expect(try Payload.decode(.surf, script: Data(flows.utf8)).places.count == all - 1)
    }

    /// The sum with the tide in it is the forecast's own score, hour for hour, and the tide is told where the
    /// forecast counted it: after the wind, before anything stops the score.
    @Test func theTideIsPartOfTheSum() throws {
        let data = try Synthetic.dataset(.surf)
        var told = 0, tides = 0, storms = 0
        for place in data.places {
            guard case .surf(let info) = place.kind else { continue }
            for index in place.hours.indices where place.hours[index].isDay {
                let story = try #require(ScoreStory.surf(info, hour: info.hours[index], core: place.hours[index]))
                told += 1
                #expect(story.agrees, "\(place.id) hour \(index): told \(story.total), the forecast \(story.score)")
                let names = story.steps.map(\.name)
                if let at = names.firstIndex(of: "Tide") {
                    tides += 1
                    #expect(names[at - 1] == "Wind" && story.steps[(at + 1)...].allSatisfy { $0.name == "Home water" || $0.cap != nil })
                }
                #expect(names.contains("Tide") == (info.tidePref != nil && info.hours[index].tideLevel != nil))
                if let storm = story.steps.first(where: { $0.name == "Thunderstorm" }) {
                    storms += 1
                    #expect(storm.cap == 2 && story.steps.last == storm && [95, 96, 99].contains(info.hours[index].weather))
                }
            }
        }
        #expect(told == 56 && tides == 39 && storms > 4)

        // low to mid on a rising tide: in the band and rising, in the band and falling, a little outside, far outside
        let spot = try #require(data.byID["lowmid"]), info = try #require(spot.surf)
        func tide(_ index: Int) throws -> ScoreStory.Step {
            let story = try #require(ScoreStory.surf(info, hour: info.hours[index], core: spot.hours[index]))
            return try #require(story.steps.first { $0.name == "Tide" })
        }
        #expect(try tide(0).points == 0.5 && tide(0).value == "low water")
        #expect(try tide(1).why == "This spot works best from low to mid tide. And the water is coming in, the way it likes.")
        #expect(try tide(2).points == 0 && tide(2).value == "mid tide, falling")
        #expect(try tide(2).why == "This spot works best from low to mid tide. It is at its best with the water coming in; this hour it is going out.")
        #expect(try tide(4).points == 0)          // 0.01 past the edge: −1.5 × 0.01 / 0.35 rounds to nothing
        #expect(try tide(5).points == -0.4 && tide(5).value == "mid tide, rising")
        #expect(try tide(6).points == -0.8 && tide(6).value == "high water, falling")
        #expect(try tide(7).points == -1.5 && tide(7).why == "Outside the tide this spot likes: low to mid.")
        // the same hours at a spot that names no tide: nothing about it
        let plain = try #require(data.byID["plain"]), sea = try #require(plain.surf)
        #expect(try #require(ScoreStory.surf(sea, hour: sea.hours[0], core: plain.hours[0])).steps.contains { $0.name == "Tide" } == false)
    }

    /// Lightning stops the score on the mountain too, after every other rule.
    @Test func aThunderstormStopsTheSkiScore() throws {
        let peak = try #require(Synthetic.dataset(.ski).byID["peak"]), info = try #require(peak.ski)
        var storms = 0
        for index in peak.hours.indices where peak.hours[index].isDay {
            let story = try #require(ScoreStory.ski(info, hour: info.hours[index], core: peak.hours[index]))
            #expect(story.agrees, "hour \(index): told \(story.total), the forecast \(story.score)")
            let storm = story.steps.first { $0.name == "Thunderstorm" }
            #expect((storm != nil) == [95, 96, 99].contains(info.hours[index].weather))
            if let storm {
                storms += 1
                #expect(storm.cap == 2 && story.steps.last == storm && story.score == 2)
            }
        }
        #expect(storms == 6)
    }

    /// In English a window is summed up in the bot's own words, as on the page.
    @Test func aWindowKeepsTheBotsWordsInEnglish() throws {
        for world in World.allCases {
            for place in try Fixtures.dataset(world).places {
                for window in place.windows {
                    let said = Overview.conditions(place, window)
                    #expect(said.all == window.cond && window.cond.hasPrefix(said.first))
                }
            }
        }
    }
}

@MainActor
@Suite("The reader's own gear")
struct OwnGear {
    private func board(_ kind: String, _ name: String) -> OwnedGear {
        OwnedGear(world: .surf, group: "Board", kind: kind, name: name)
    }

    /// The rules list what can be owned, without the item that stands for taking nothing.
    @Test func listsTheKindsOfBoard() throws {
        let kinds = try Fixtures.engine().kinds(.surf, group: "Board").map(\.name)
        #expect(kinds.contains("Fish") && kinds.contains("Longboard"))
        #expect(!kinds.contains("Leave the board at home"))
        #expect(try Fixtures.engine().kinds(.ski, group: "Skis").count >= 3)
    }

    /// On a day with a pick, the reader's board of that kind is the one to take, and the fit is the ranking's own.
    @Test func namesTheBoardThatSuits() throws {
        let engine = try Fixtures.engine()
        let day: [String: Double] = ["size": 1.4, "period": 6, "wind": 15, "onshore": 14, "cross": 5, "offshore": 0, "water": 9, "air": 6, "sun": 0]
        let ranking = try #require(engine.ranking(.surf, group: "Board", day))
        let pick = try #require(ranking.rows.first { $0.on })
        let last = try #require(ranking.rows.last)
        let fits = Inventory.fits([board(last.name, "The wrong one"), board(pick.name, "The right one")], in: ranking)
        #expect(fits.first?.gear.name == "The right one" && fits.first?.good == true && fits.first?.picked == true)
        #expect(fits.count == 2)
        #expect(fits.last?.score == (last.score ?? 0))
        // a wetsuit is not ranked among the boards
        #expect(Inventory.fits([OwnedGear(world: .surf, group: "Wetsuit", kind: "4/3 wetsuit", name: "Mine")], in: ranking).isEmpty)
    }

    /// When the advice is to leave the board at home, nothing of the reader's is worth taking.
    @Test func offersNothingOnADayToStayOut() throws {
        let engine = try Fixtures.engine()
        let ranking = try #require(engine.ranking(.surf, group: "Board", Gear().blownOut))
        #expect(ranking.rows.first?.name == "Leave the board at home")
        let all = engine.kinds(.surf, group: "Board").map { board($0.name, $0.name) }
        #expect(Inventory.fits(all, in: ranking).allSatisfy { !$0.good })
    }

    @Test func survivesBeingSaved() throws {
        let mine = [board("Fish", "Twin fish 5'8"), OwnedGear(world: .ski, group: "Skis", kind: "Powder skis", name: "Fat ones")]
        #expect(try JSONDecoder().decode([OwnedGear].self, from: JSONEncoder().encode(mine)) == mine)
    }
}

// MARK: - the reader's sessions

@MainActor
@Suite("The reader's sessions")
struct Sessions {
    private func session(_ forecast: Double, _ mine: Double, hoursAgo: Double = 1, at place: String = "scheveningen", world: World = .surf, note: String = "") -> Session {
        let now = Date(timeIntervalSince1970: 1_797_002_505)
        return Session(world: world, place: place, name: place.capitalized, zone: "Europe/Amsterdam", hour: now.addingTimeInterval(-hoursAgo * 3_600),
                       forecast: forecast, mine: mine, note: note, logged: now, shown: "1.2 m at the beach, 1.5 m at sea, 7 s from NW; wind 12 kn SW (cross-shore)")
    }

    /// A session can be logged for the scored hours that have begun, the forecast's past days among them, and
    /// opens on the hour of the map when that is one of them.
    @Test func offersTheHoursThatHaveBegun() throws {
        let now = Date(timeIntervalSince1970: try Page.load().surf.now)
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        let days = SessionLog.hours(place, now: now)
        let begun = days.flatMap(\.hours)
        #expect(!begun.isEmpty && begun == begun.sorted())
        #expect(begun.allSatisfy { place.hours[$0].isDay && place.hours[$0].time <= now })
        #expect(days.count > 1, "the past days of the forecast are not offered")
        #expect(days.allSatisfy { $0.day.id <= place.clock.dayNumber(now) })
        #expect(days.allSatisfy { one in one.hours.allSatisfy(one.day.light.contains) })
        // whatever scored hour has begun is in one of them
        #expect(begun.count == place.hours.indices.filter { place.hours[$0].isDay && place.hours[$0].time <= now }.count)

        let last = try #require(begun.last), early = try #require(begun.first)
        #expect(SessionLog.startHour(place, map: early, now: now) == early)
        // an hour still to come, and an hour in the dark: the last scored hour before it
        #expect(SessionLog.startHour(place, map: place.hours.count - 1, now: now) == last)
        let dark = try #require(place.hours.indices.first { $0 > early && !place.hours[$0].isDay })
        #expect(SessionLog.startHour(place, map: dark, now: now) == begun.last { $0 < dark })
        // before the forecast's first hour nothing has begun
        let before = place.hours[0].time.addingTimeInterval(-3_600)
        #expect(SessionLog.hours(place, now: before).isEmpty && SessionLog.startHour(place, map: 0, now: before) == nil)
    }

    /// A session carries the forecast's score for its hour and the numbers the app showed, on either side.
    @Test(arguments: World.allCases)
    func keepsWhatTheForecastSaid(_ world: World) throws {
        let now = Date(timeIntervalSince1970: try Page.load().side(world).now)
        let place = try #require(try Fixtures.dataset(world).places.first { !SessionLog.hours($0, now: now).isEmpty })
        let hour = try #require(SessionLog.startHour(place, map: place.hours.count - 1, now: now))
        let kept = SessionLog.session(at: place, hour: hour, mine: 7.3, note: "  Clean\nand fun  ", now: now)
        #expect(kept.world == world && kept.place == place.id && kept.name == place.name)
        #expect(kept.hour == place.hours[hour].time && kept.forecast == place.hours[hour].score && kept.logged == now)
        #expect(kept.mine == 7.5 && kept.note == "Clean and fun")
        #expect(kept.clock == place.clock)
        #expect(kept.shown == SessionLog.shown(place, hour: hour))
        #expect(kept.shown.contains(world == .ski ? " cm new in 24 h, " : " m at the beach, "))
    }

    @Test func scoresGoInHalves() {
        #expect(SessionLog.halves(7.3) == 7.5 && SessionLog.halves(7.2) == 7 && SessionLog.halves(6.75) == 7)
        #expect(SessionLog.halves(-2) == 0 && SessionLog.halves(11) == 10)
        #expect(SessionLog.line(String(repeating: "x", count: 300)).count == 140)
        // a word for every score, and the best ones are the only ones called great
        let words = stride(from: 0.0, through: 10, by: 0.5).map(SessionLog.word)
        #expect(words.allSatisfy { !$0.isEmpty } && Set(words).count == 7)
        #expect(SessionLog.word(7.5) == "A good one" && SessionLog.word(8) == "A great one" && SessionLog.word(4.5) == "Almost worth it")
    }

    /// The line that sums the log up: how far the forecast ran above or below the reader, on average.
    @Test func sumsUpHowTheForecastDid() throws {
        #expect(SessionLog.difference([]) == nil && SessionLog.summary([]) == nil)
        let lower = [session(6.5, 8), session(5, 6.5, hoursAgo: 2), session(7, 7, hoursAgo: 3)]
        #expect(try #require(SessionLog.difference(lower)) == -1)
        #expect(SessionLog.summary(lower) == "On 3 sessions the forecast ran 1 lower than you.")
        let higher = [session(6.5, 5), session(8, 5.5, hoursAgo: 2)]
        #expect(SessionLog.summary(higher) == "On 2 sessions the forecast ran 2 higher than you.")
        #expect(SessionLog.summary([session(6.5, 5)]) == "On your one session the forecast ran 1.5 higher than you.")
        #expect(SessionLog.summary([session(3.2, 5)]) == "On your one session the forecast ran 1.8 lower than you.")
        // less than a quarter of a point apart is agreement, not "0.2 higher"
        #expect(SessionLog.summary([session(6.7, 6.5)]) == "On your one session the forecast and you agreed.")
        #expect(SessionLog.summary([session(6.5, 8), session(8, 6.5, hoursAgo: 2)]) == "On 2 sessions the forecast and you agreed.")
        #expect(SessionLog.newestFirst(lower.reversed()).map(\.id) == lower.map(\.id))
    }

    /// The store keeps the log in the defaults it is given, across starts; a test's own, so the app's are left alone.
    @Test func theStoreKeepsTheLog() throws {
        let name = "sessions-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ForecastStore(defaults: defaults)
        #expect(store.sessions.isEmpty)
        let first = session(6.5, 8, note: "Clean"), second = session(4, 2, hoursAgo: 26), skiing = session(7, 7.5, hoursAgo: 3, at: "uludag", world: .ski)
        store.log(first)
        store.log(second)
        store.log(skiing)
        // one hour at one place is one session: logged again, it takes the earlier one's place
        let again = session(6.5, 9)
        store.log(again)
        #expect(store.sessions.map(\.id) == [again.id, second.id, skiing.id])
        var changed = second
        changed.mine = 3
        changed.note = "Better than it looked"
        store.change(changed)
        #expect(store.sessions[1] == changed)

        let restarted = ForecastStore(defaults: defaults)
        #expect(restarted.sessions == store.sessions)
        restarted.unlog(again.id)
        #expect(ForecastStore(defaults: defaults).sessions.map(\.id) == [second.id, skiing.id])

        // the day of a session at its place shows it; another place's day does not
        let place = try #require(try Fixtures.dataset(.surf).byID["scheveningen"])
        let day = ForecastDay(id: place.clock.dayNumber(second.hour), all: 0..<1, light: [0])
        #expect(restarted.sessions(at: place, on: day).map(\.id) == [second.id])
        #expect(restarted.sessions(at: place, on: ForecastDay(id: day.id + 5, all: 0..<1, light: [0])).isEmpty)

        // `-sessions none`: whatever is not a saved log starts an empty one
        defaults.set("none", forKey: "sessions")
        #expect(ForecastStore(defaults: defaults).sessions.isEmpty)
    }

    /// What goes to the makers: one session in words, or all of them as a table, in English whatever the
    /// app speaks, and short enough for the link it travels in.
    @Test func writesTheReports() throws {
        let one = session(6.5, 9, note: "Clean | glassy")
        let single = SessionLog.report(one)
        #expect(single.title == "Session at Scheveningen: forecast 6.5, I say 9")
        #expect(single.body.contains("**Scheveningen** (`scheveningen`), 2026-12-11 15:21 local. The forecast gave it **6.5**, I give it **9**."))
        #expect(single.body.contains("Shown: 1.2 m at the beach") && single.body.contains("My note: Clean | glassy"))
        #expect(single.github != nil && single.mail != nil)

        let log = [session(4.5, 2, hoursAgo: 30), one, session(7, 7.5, hoursAgo: 3, at: "uludag", world: .ski)]
        let all = SessionLog.report(all: log)
        #expect(all.sent == 3 && all.report.title == "My sessions beside the forecast: 3 sessions")
        let rows = all.report.body.split(separator: "\n").filter { $0.hasPrefix("| 2026-") }
        #expect(rows.count == 3)
        // the newest first, and a note cannot break the table
        #expect(rows.first?.hasPrefix("| 2026-12-11 15:21 | Scheveningen (`scheveningen`) | 6.5 | 9 | ") == true)
        #expect(rows.first?.hasSuffix("| Clean / glassy |") == true)
        #expect(rows.last?.hasPrefix("| 2026-12-10 10:21 | ") == true)
        #expect(all.report.body.contains("Surf: over 2 sessions the forecast and I agreed."))
        #expect(all.report.body.contains("Ski: over 1 session the forecast ran 0.5 lower than me."))

        // a long log: the newest that fit, and a word on the rest
        let long = (0..<80).map { session(5, 6, hoursAgo: Double($0) * 24, note: "A note of some length about the day") }
        let cut = SessionLog.report(all: long)
        #expect(cut.sent > 5 && cut.sent < 80)
        #expect(cut.report.body.contains("\(80 - cut.sent) earlier sessions did not fit in this link."))
        #expect(try #require(cut.report.github).absoluteString.count < 8_000)
        #expect(SessionLog.report(all: long, room: 1).sent == 1)
    }
}

// MARK: - the morning note

@MainActor
@Suite("The morning note")
struct MorningNote {
    /// A store of a test's own with the fixture forecast in it: the surf side starts with the owner's two spots
    /// starred, the ski side with none.
    private func store(_ defaults: UserDefaults) throws -> ForecastStore {
        let store = ForecastStore(defaults: defaults)
        store.adopt(try Fixtures.dataset(.surf))
        store.adopt(try Fixtures.dataset(.ski))
        return store
    }

    /// Noon of the day so many days after the fixtures were taken.
    private func day(_ offset: Int) throws -> Date {
        Date(timeIntervalSince1970: try Page.load().surf.now).addingTimeInterval(Double(offset) * 86_400)
    }

    @Test func saysWhatTheDayIs() throws {
        let name = "morning-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = try store(defaults)
        #expect(store.favourites[.surf] == ["scheveningen", "wijk-aan-zee"])

        // a day with a window: the place and its hours in the title, the score and the other window under it
        let window = try #require(Morning.note(store, .surf, on: try day(10)))
        #expect(window.title == "Scheveningen, 09:00–17:00")
        #expect(window.body == "The best of your spots today: 8/10. One more of them has a window today.")
        // the window with the higher score leads, whichever place it is at
        #expect(try #require(Morning.note(store, .surf, on: try day(12))).title == "Wijk aan Zee, 09:00–17:00")

        // a day without one: the best hour, and where
        let quiet = try #require(Morning.note(store, .surf, on: try day(0)))
        #expect(quiet.title == "A quiet day at your spots")
        #expect(quiet.body == "The best today is Wijk aan Zee, around 13:00: 4.5/10.")
        // one good hour is not a window, and is not called a quiet day either
        let hour = try #require(Morning.note(store, .surf, on: try day(11)))
        #expect(hour.title == "A good hour at your spots")
        #expect(hour.body == "The best today is Wijk aan Zee, around 09:00: 7.5/10.")

        // a day the forecast does not reach has no note
        #expect(Morning.note(store, .surf, on: try day(40)) == nil)

        // no starred places: nothing to say, on the mountain as at the sea
        #expect(store.favourites[.ski] == [])
        #expect(Morning.note(store, .ski, on: try day(1)) == nil)
        store.toggleFavourite(PlaceRef(world: .ski, id: "st-anton"))
        let lifts = try #require(Morning.note(store, .ski, on: try day(1)))
        #expect(lifts.title == "St. Anton am Arlberg, 09:00–16:00")
        #expect(lifts.body == "The best of your resorts today: 8.5/10.")
        #expect(try #require(Morning.note(store, .ski, on: try day(0))).title == "A quiet day at your resorts")
        store.toggleFavourite(PlaceRef(world: .surf, id: "scheveningen"))
        store.toggleFavourite(PlaceRef(world: .surf, id: "wijk-aan-zee"))
        #expect(Morning.note(store, .surf, on: try day(10)) == nil)
    }
}

// MARK: - the charts on a day's own scale

@Suite("The charts' scale")
struct ChartScale {
    /// On a scale of its own a day shows everything it has, is never tighter than the chart's floor and never
    /// looser than the scale of the whole forecast. A chart with marks of its own keeps that one.
    @Test(arguments: World.allCases)
    func aDayFitsItsOwnScale(_ world: World) throws {
        let data = try Fixtures.dataset(world)
        var tighter = 0
        for place in data.places {
            let model = ChartModel(place: place, data: data)
            for day in place.days {
                for panel in model.panels {
                    let own = panel.top(over: day.all)
                    guard let fit = panel.fit else {
                        #expect(own == panel.top, "\(place.id) \(panel.key)")
                        continue
                    }
                    #expect(own <= panel.top && own >= fit.floor, "\(place.id) \(panel.key)")
                    #expect(day.all.allSatisfy { fit.value($0) <= own }, "\(place.id) \(panel.key)")
                    if own < panel.top { tighter += 1 }
                }
            }
            #expect(model.panels.first { $0.kind == .score }?.fit == nil)
            #expect(model.panels.first { $0.kind == .tide }?.fit == nil)
            #expect(model.panels.first { $0.kind == .snow }?.fit == nil)
        }
        #expect(tighter > 0, "no day of the fixtures is smaller than the biggest of its forecast")
    }

    /// Half-way through the ease the picture is half-way, so the curves rise at one speed; a mark that only
    /// one of the two scales has is half there, and at the end every mark in full lies under the top.
    @Test(arguments: World.allCases)
    func theEaseMovesThePictureEvenly(_ world: World) throws {
        let data = try Fixtures.dataset(world)
        var checked = 0
        for place in data.places {
            let model = ChartModel(place: place, data: data)
            for day in place.days {
                for panel in model.panels where panel.top(over: day.all) < panel.top {
                    let from = panel.axis(over: day.all, stretch: 0), half = panel.axis(over: day.all, stretch: 0.5)
                    let to = panel.axis(over: day.all, stretch: 1)
                    #expect(from.top == panel.top && from.marks.map(\.value) == panel.ticks)
                    #expect(abs(to.top - panel.top(over: day.all)) < 1e-9)
                    #expect(abs(1 / half.top - (1 / from.top + 1 / to.top) / 2) < 1e-9)
                    #expect(half.marks.allSatisfy { $0.strength == 1 || $0.strength == 0.5 })
                    let shown = to.marks.filter { $0.strength == 1 }
                    #expect(!shown.isEmpty && shown.allSatisfy { $0.value < to.top }, "\(place.id) \(panel.key) \(to.top)")
                    #expect(to.marks.allSatisfy { $0.strength == 1 || $0.strength == 0 })
                    checked += 1
                }
            }
        }
        #expect(checked > 0)
    }

    /// Every move of the days is bracketed: they leave a day once, however many steps the move has, and rest
    /// once. Put on another day without a move, or pulled past the last day, they have not left.
    @MainActor @Test func theTrackSaysWhenTheDaysLeaveAndRest() {
        let track = DayTrack(count: 5, index: 1)
        var told: [String] = []
        track.left = { told.append("left") }
        track.rested = { told.append("rested \($0)") }
        track.dragBegan()
        #expect(told.isEmpty)
        _ = track.drag(to: 0.2)
        _ = track.drag(to: 0.4)
        #expect(told == ["left"])
        track.go(to: 2, animated: false)
        #expect(told == ["left", "rested 2"])
        track.go(to: 3, animated: false)
        #expect(told == ["left", "rested 2", "left", "rested 3"])
        track.reset(count: 5, index: 4)
        track.dragBegan()
        _ = track.drag(to: 0.5)
        #expect(told.count == 4)
    }

    /// A day gets its own scale half a second after the days have come to rest on it, and not at all when
    /// they set off again before that.
    @MainActor @Test func aDayGetsItsScaleHalfASecondAfterTheDaysRest() async throws {
        let fit = ChartFit(day: 0)
        #expect(fit.day == 0)
        fit.leave()
        #expect(fit.day == nil)
        fit.rest(on: 2)
        try await Task.sleep(for: .milliseconds(250))
        #expect(fit.day == nil)
        try await Task.sleep(for: .milliseconds(550))
        #expect(fit.day == 2 && fit.last == 2)
        fit.leave()
        fit.rest(on: 3)
        fit.leave()
        try await Task.sleep(for: .milliseconds(800))
        #expect(fit.day == nil && fit.last == 2)
    }
}

// MARK: - the map, its notes and the small map

@Suite("The map and its notes")
struct MapAndNotes {
    /// The notes show the same lines in every hour of a place, in one order: every line an hour has is one
    /// of them, and each of them is there in some hour.
    @Test(arguments: World.allCases)
    func theNotesKeepTheirLines(_ world: World) throws {
        for place in try Fixtures.dataset(world).places {
            let labels = HourFacts.labels(place)
            #expect(labels.last == "Score", "\(place.id)")
            var seen: Set<String> = []
            for hour in place.hours.indices {
                let got = HourFacts.report(place, hour: hour).facts.map(\.label)
                #expect(got == labels.filter { got.contains($0) }, "\(place.id) hour \(hour): \(got)")
                seen.formUnion(got)
            }
            #expect(seen == Set(labels), "\(place.id)")
            #expect(HourFacts.report(place, hour: 0).title == HourFacts.title(world))
        }
    }

    /// The small map is pinned when no more of the big one is left than it covers itself, with the forecast
    /// on screen. It gives way when the big one is back or the forecast has gone, and between the two it
    /// stays as it is. A link to the forecast lands where it is pinned, with the forecast right under it.
    @MainActor @Test func theSmallMapIsPinnedWhenTheBigOneHasGone() {
        let pin = MapPin()
        #expect(pin.zone(top: 900, bottom: 1_500) == -1)
        pin.map = CGRect(x: 0, y: 700, width: 400, height: 304)             // ends at 1004
        pin.forecast = CGRect(x: 0, y: 1_030, width: 400, height: 900)      // ends at 1930
        func zone(_ top: CGFloat) -> Int { pin.zone(top: top, bottom: top + 600) }
        #expect(zone(0) == -1)
        #expect(zone(700) == -1)
        #expect(zone(1_004 - MapStrip.room - 21) == -1)
        #expect(zone(1_004 - MapStrip.room) == 0)
        #expect(zone(1_004 - MapStrip.room + 20) == 1)
        #expect(zone(1_030 - MapStrip.room) == 1)
        #expect(zone(1_500) == 1)
        #expect(zone(1_930 - MapStrip.room - 80) == 0)
        #expect(zone(1_930 - MapStrip.room - 59) == -1)

        #expect(!pin.shown)
        pin.follow(0)
        #expect(!pin.shown)
        pin.follow(1)
        #expect(pin.shown)
        pin.follow(0)
        #expect(pin.shown)
        pin.follow(-1)
        #expect(!pin.shown)
    }
}

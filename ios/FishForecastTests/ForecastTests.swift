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
/// capture again: serve `docs/`, and for the fixture places read off the page the list line and score for each
/// "When", the map notes, and for every day the card's two texts, the "What to take" tiles and the camera frame;
/// save them with `Date.now()`, those places cut from the data files, and `docs/design/*.js` of that moment.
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
        let more: String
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

    /// The list, ranked for today, for the weekend and for the whole forecast.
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
                let say = DaySummary.make(place, day: day, now: now, minScore: data.minScore) { engine.suit($0) }
                #expect(say.head == want.head, "\(label)")
                #expect(say.more == want.more, "\(label)")
                #expect((say.gearPoor ? "If you go anyway" : engine.title(world)) == want.gearTitle, "\(label)")
                #expect(say.gearWhen == want.gearWhen, "\(label)")
                #expect(engine.tiles(world, say.gear).map { "\($0.label)|\($0.name)" } == want.tiles, "\(label)")
            }
        }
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
        let old = try #require(surf.byID["areia-branca"]?.surf)        // carried over by the bot: no "sf" in the file
        let hour = try #require(old.hours.first { $0.height > 0.5 })
        #expect(hour.surf == old.surf(height: hour.height, direction: hour.swellDir, period: hour.period))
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

import Foundation
import Testing
@testable import FishForecast

/// The widget's pure parts (`FishForecastWidgetCore`, compiled into this bundle too): reading `today.json`,
/// finding today on a place's own clock, choosing the place, and the drawings planned for the days ahead.
struct WidgetTests {
    private final class Marker {}

    /// `docs/today.json` as the bot wrote it on 15 December 2026.
    private func fixture() throws -> TodayFile {
        let url = try #require(Bundle(for: Marker.self).url(forResource: "today", withExtension: "json"), "today.json is not in the test bundle")
        return try JSONDecoder().decode(TodayFile.self, from: Data(contentsOf: url))
    }

    private func moment(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text))
    }

    private func day(_ d: String, _ best: Double?, window: Double? = nil) -> TodayDay {
        TodayDay(d: d, best: best, at: best == nil ? nil : 1_797_400_000, win: window.map { [1_797_400_000, 1_797_410_800, $0] })
    }

    private func place(_ id: String, world: String = "surf", tz: String = "Europe/Amsterdam", _ days: [TodayDay]) -> TodayPlace {
        TodayPlace(id: id, name: id.capitalized, world: world, tz: tz, days: days)
    }

    @Test func readsTheBotsFile() throws {
        let file = try fixture()
        #expect(file.minScore == 5)
        #expect(file.generated == 1_797_361_200)
        #expect(file.defaults["surf"] == ["scheveningen", "wijk-aan-zee"])
        #expect(file.defaults["ski"] == [])
        #expect(file.places.count == 49)
        let uludag = try #require(file.places.first { $0.id == "uludag" })
        #expect(uludag.world == "ski" && uludag.tz == "Europe/Istanbul" && uludag.days.count == 8)
        #expect(uludag.days[0].window == nil)
        #expect(uludag.days[0].say == "72 cm of snow, cloudy, -7°C")
        let window = try #require(uludag.days[2].window)
        #expect(window.start == 1_797_487_200 && window.end == 1_797_505_200 && window.best == 5)
        #expect(uludag.hhmm(window.start) == "09:00" && uludag.hhmm(window.end) == "14:00")
        let pick = TodayPick(place: uludag, index: 2, minScore: file.minScore)
        #expect(pick.window == "09:00–14:00" && pick.windowShort == "09–14" && pick.bestHour == "09:00")
        #expect(TodayPick(place: uludag, index: 0, minScore: 5).window == nil)
    }

    @Test func readsWhatIsMissing() throws {
        let text = #"{"places":[{"id":"a","name":"A","world":"surf","days":[{"d":"2026-12-16","best":null,"at":null}]}]}"#
        let file = try JSONDecoder().decode(TodayFile.self, from: Data(text.utf8))
        #expect(file.minScore == 5 && file.defaults.isEmpty)
        #expect(file.places[0].tz == "GMT" && file.places[0].days[0].score == nil)
        #expect(file.pick(world: "surf", chosen: [], at: try moment("2026-12-16T12:00:00Z")) == nil)
    }

    @Test func todayIsThePlacesOwnDay() throws {
        let days = [day("2026-12-15", 3), day("2026-12-16", 4), day("2026-12-17", 5)]
        let istanbul = place("a", tz: "Europe/Istanbul", days), lisbon = place("b", tz: "Europe/Lisbon", days)
        // 22:30 in Lisbon on the 15th is 01:30 in Istanbul on the 16th
        let night = try moment("2026-12-15T22:30:00Z")
        #expect(istanbul.dayKey(night) == "2026-12-16" && istanbul.index(on: night) == 1)
        #expect(lisbon.dayKey(night) == "2026-12-15" && lisbon.index(on: night) == 0)
        // an old copy: today is further on, or gone
        #expect(lisbon.index(on: try moment("2026-12-17T10:00:00Z")) == 2)
        #expect(lisbon.index(on: try moment("2026-12-18T10:00:00Z")) == nil)
        #expect(days[0].weekday == 1 && days[1].weekday == 2)          // a Tuesday and a Wednesday
        #expect(day("2026-12-20", 1).weekday == 6)
    }

    @Test func aWindowBeatsAGoodHourThenTheHigherScore() throws {
        let noon = try moment("2026-12-16T11:00:00Z")
        let lone = place("lone", [day("2026-12-16", 7.5)])
        let window = place("window", [day("2026-12-16", 6, window: 5.5)])
        let better = place("better", [day("2026-12-16", 6.5, window: 6.5)])
        let twin = place("twin", [day("2026-12-16", 6.5, window: 6.5)])
        let none = place("none", [day("2026-12-16", nil)])
        func file(_ places: [TodayPlace], own: [String] = []) -> TodayFile {
            TodayFile(generated: 0, minScore: 5, defaults: ["surf": own], places: places)
        }
        #expect(file([lone, window]).pick(world: "surf", chosen: [], at: noon)?.place.id == "window")
        #expect(file([lone, window]).pick(world: "surf", chosen: [], at: noon)?.score == 5.5)         // a day with a window shows the window's score
        #expect(file([window, better, lone]).pick(world: "surf", chosen: [], at: noon)?.place.id == "better")
        #expect(file([better, twin]).pick(world: "surf", chosen: [], at: noon)?.place.id == "better")  // of equals the first
        #expect(file([none, lone]).pick(world: "surf", chosen: [], at: noon)?.place.id == "lone")
        #expect(file([none]).pick(world: "surf", chosen: [], at: noon) == nil)
        // the chosen places; without any the owner's; without those the whole side
        let all = file([lone, window, better], own: ["lone"])
        #expect(all.pick(world: "surf", chosen: ["lone", "window"], at: noon)?.place.id == "window")
        #expect(all.pick(world: "surf", chosen: [], at: noon)?.place.id == "lone")
        #expect(all.pick(world: "surf", chosen: ["not-there"], at: noon)?.place.id == "lone")
        #expect(file([lone, window, better]).pick(world: "surf", chosen: [], at: noon)?.place.id == "better")
        #expect(all.pick(world: "ski", chosen: [], at: noon) == nil)
    }

    @Test func theBotsFilePicksAsTheMorningNoteWould() throws {
        let file = try fixture(), evening = try moment("2026-12-15T19:30:00Z")
        let surf = try #require(file.pick(world: "surf", chosen: [], at: evening))
        #expect(["scheveningen", "wijk-aan-zee"].contains(surf.place.id))
        #expect(surf.index == 0 && surf.today.d == "2026-12-15")
        #expect(surf.next.map(\.d) == ["2026-12-16", "2026-12-17", "2026-12-18"])
        #expect(surf.link()?.absoluteString == "fishforecast://spot/\(surf.place.id)?day=0")
        #expect(surf.link(day: 2)?.absoluteString == "fishforecast://spot/\(surf.place.id)?day=2")
        // no ski place is the owner's: the best of the whole side, and never one of the sea
        let ski = try #require(file.pick(world: "ski", chosen: [], at: evening))
        #expect(ski.place.world == "ski")
        let rivals = file.places.filter { $0.world == "ski" }.compactMap { place in place.index(on: evening).map { place.days[$0] } }
        let anyWindow = rivals.contains { $0.window != nil }
        #expect((ski.today.window != nil) == anyWindow)
        #expect(ski.score == rivals.filter { ($0.window != nil) == anyWindow }.compactMap(\.score).max())
        // one chosen place is shown whatever its day
        #expect(file.pick(world: "surf", chosen: ["cadzand"], at: evening)?.place.id == "cadzand")
    }

    @Test func theWidgetTurnsToTomorrowByItself() throws {
        let days = (15...22).map { day("2026-12-\($0)", Double($0 - 10)) }
        let file = TodayFile(generated: 0, minScore: 5, defaults: [:],
                             places: [place("nl", tz: "Europe/Amsterdam", days), place("tr", tz: "Europe/Istanbul", days.map { day($0.d, 1) })])
        let now = try moment("2026-12-15T19:30:00Z")
        // midnight comes to Istanbul at 21:00 UTC and to Amsterdam at 23:00 UTC
        let turns = file.turns(world: "surf", chosen: [], from: now)
        #expect(turns == [now] + (try ["2026-12-15T21:00:00Z", "2026-12-15T23:00:00Z", "2026-12-16T21:00:00Z", "2026-12-16T23:00:00Z",
                                       "2026-12-17T21:00:00Z", "2026-12-17T23:00:00Z"].map(moment)))
        let frames = file.frames(world: "surf", chosen: ["nl"], from: now)
        #expect(frames.map(\.date) == [now] + (try ["2026-12-15T23:00:00Z", "2026-12-16T23:00:00Z", "2026-12-17T23:00:00Z"].map(moment)))
        #expect(frames.map { $0.pick?.today.d } == ["2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18"])
        #expect(frames.map { $0.pick?.score } == [5, 6, 7, 8])
        // a copy that is running out: nothing is planned past its last day, and one that has run out says so once
        let late = try moment("2026-12-22T12:00:00Z")
        #expect(file.frames(world: "surf", chosen: ["nl"], from: late).map { $0.pick?.today.d } == ["2026-12-22"])
        let gone = file.frames(world: "surf", chosen: ["nl"], from: try moment("2026-12-24T12:00:00Z"))
        #expect(gone.count == 1 && gone[0].pick == nil)
    }

    @Test func theWordsAreTheAppsOwn() throws {
        #expect(Set(WidgetWords.all.keys) == Set(Lang.all.map(\.code)))
        let english = try #require(WidgetWords.all["en"])
        #expect(english.around("13:00") == "around 13:00")
        for (code, words) in WidgetWords.all where code != "en" {
            let url = try #require(Bundle.main.url(forResource: code, withExtension: "json"))
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            #expect(words.code == code)
            #expect(words.today == table["Today"] && words.tomorrow == table["Tomorrow"] && words.around == table["around %@"], "\(code)")
            #expect(words.weekdays == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map { table[$0] ?? "" }, "\(code)")
            #expect(words.around.contains("%@") && !words.quiet.isEmpty && !words.waiting.isEmpty)
        }
        #expect(WidgetWords.of(["de-DE", "en-US"]).code == "de")
        #expect(WidgetWords.of(["it-IT", "pt-PT"]).code == "pt")
        #expect(WidgetWords.of(["ja-JP"]).code == "en")
        let german = WidgetWords.of(["de"]), tuesday = day("2026-12-15", 1)
        #expect(german.name(of: day("2026-12-16", 1), after: tuesday) == "Morgen")
        #expect(german.name(of: day("2026-12-17", 1), after: tuesday) == "Do")
    }
}

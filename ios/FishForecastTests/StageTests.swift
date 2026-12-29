import Foundation
import Testing
@testable import FishForecast

/// The stage beside "What to take", as far as it goes without a web view: what the page's scripts say of a
/// thing, what the app makes of it around the picture, what the picture is asked to show, and which files
/// the web view is handed. `stage-gear.js` and `stage-gear-view.js` are `docs/design/gear.js` and
/// `gear-view.js` of 28 December 2026, the first that know the stage.
@MainActor
@Suite("The stage beside what to take")
struct Stage {
    private final class Marker {}

    private static func text(_ name: String, _ kind: String = "js") throws -> String {
        let url = try #require(Bundle(for: Marker.self).url(forResource: name, withExtension: kind), "\(name).\(kind) is not in the test bundle")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func engine() throws -> GearEngine {
        try #require(GearEngine(gear: Self.text("stage-gear"), view: Self.text("stage-gear-view"), jokes: nil))
    }

    /// Scheveningen on the afternoon the page was looked at: head-high wind swell with 12 kn onto the beach.
    let messy: [String: Double] = ["size": 1.5, "period": 6, "wind": 12, "onshore": 12, "cross": 3, "offshore": 0, "water": 8, "air": 6, "sun": 0.2]
    /// 1.2 m of wind chop with 25 kn straight onto the beach: the advice is to leave the board at home.
    let blownOut: [String: Double] = ["size": 1.2, "period": 5, "wind": 26, "onshore": 25, "cross": 5, "offshore": 0, "water": 9, "air": 6, "sun": 0]
    let powder: [String: Double] = ["fresh": 32, "depth": 140, "temp": -8, "feels": -15, "gust": 25, "rain": 0, "bright": 40]

    @Test func boardsSkisAndSnowboardsHaveOneAndTheRestDoNot() throws {
        let engine = try engine()
        #expect(engine.stages)
        let boards = try #require(engine.ranking(.surf, group: "Board", messy))
        #expect(boards.rows.allSatisfy { engine.staged(.surf, group: "Board", name: $0.name) })
        for group in ["Wetsuit", "Wax", "Also"] {
            let rows = engine.ranking(.surf, group: group, messy)?.rows ?? []
            #expect(rows.allSatisfy { !engine.staged(.surf, group: group, name: $0.name) && engine.stage(.surf, group: group, name: $0.name, messy) == nil }, "\(group)")
        }
        for group in ["Skis", "Snowboard"] {
            let rows = try #require(engine.ranking(.ski, group: group, powder)).rows
            #expect(!rows.isEmpty && rows.allSatisfy { engine.stage(.ski, group: group, name: $0.name, powder) != nil }, "\(group)")
        }
        #expect(engine.ranking(.ski, group: "Goggles", powder)?.rows.contains { engine.staged(.ski, group: "Goggles", name: $0.name) } != true)
    }

    /// Scripts from before the stage: the ranking is there and nothing else is asked of them.
    @Test func olderScriptsHaveNone() throws {
        let old = try #require(GearEngine(gear: Self.text("gear"), view: Self.text("gear-view"), jokes: nil))
        #expect(old.ranks && !old.stages)
        #expect(!old.staged(.surf, group: "Board", name: "Longboard"))
        #expect(old.stage(.surf, group: "Board", name: "Longboard", messy) == nil)
    }

    @Test func aThingOnThisDayAndAtItsBest() throws {
        let engine = try engine()
        let stage = try #require(engine.stage(.surf, group: "Board", name: "Longboard", messy))
        #expect(stage.best?["size"] == 0.6 && stage.facts["size"] == 1.5)
        #expect(stage.gauges.map(\.key) == ["push", "size", "onshore"])
        #expect(stage.gauges.allSatisfy { $0.fit.count >= 2 && $0.fit.allSatisfy { $0.count == 2 } })

        let best = StageShow(stage, day: false), day = StageShow(stage, day: true)
        #expect(best.title == "Longboard" && best.hasBest && !best.day && day.day)
        #expect(best.sentence == stage.text && best.sentence.hasPrefix("Shines in small, clean, gentle waves"))
        #expect(day.sentence == stage.why && day.sentence != best.sentence)
        #expect(best.bands.map(\.label) == ["Push", "Waves at the beach", "Wind from the sea"])
        #expect(best.bands.map(\.say) == ["weak", "0.6 m, waist high", "0 kn"])
        #expect(day.bands[1].say == "1.5 m, head high")
        #expect(best.bands.allSatisfy { !$0.low && (0...1).contains($0.at) })      // the day it was made for suits it
        #expect(day.bands[1].at > best.bands[1].at)
        #expect(StageShow.sentences(stage).count == 2)
    }

    /// A row opens on the day it has something to say about: the pick on this one, another at its best.
    @Test func theDayARowOpensOn() throws {
        let engine = try engine()
        let rows = try #require(engine.ranking(.surf, group: "Board", messy)).rows
        let pick = try #require(engine.stage(.surf, group: "Board", name: rows[0].name, messy))
        let other = try #require(engine.stage(.surf, group: "Board", name: rows[2].name, messy))
        #expect(StageShow.opensOnDay(pick, pick: rows[0].name))
        #expect(!StageShow.opensOnDay(other, pick: rows[0].name))
    }

    @Test func stayAshoreHasOneDayAndNoBands() throws {
        let engine = try engine()
        let rows = try #require(engine.ranking(.surf, group: "Board", blownOut)).rows
        #expect(rows[0].name == "Leave the board at home")
        let stage = try #require(engine.stage(.surf, group: "Board", name: rows[0].name, blownOut))
        #expect(stage.best == nil && stage.trouble == "empty" && stage.gauges.isEmpty)
        #expect(StageShow.opensOnDay(stage, pick: "anything"))
        let show = StageShow(stage, day: false)             // asked for its best, which it has not
        #expect(show.title == "Stay ashore" && !show.hasBest && show.day && show.bands.isEmpty)
        #expect(show.sentence == stage.text && !show.sentence.isEmpty)
        let order = StageOrder(stage, world: .surf, day: show.day, still: false)
        #expect(order.trouble == "empty" && order.cause.isEmpty && order.facts["size"] == 1.2)
        // the others can still be looked at, and on this day something goes wrong with them
        let gun = try #require(engine.stage(.surf, group: "Board", name: "Longboard", blownOut))
        #expect(gun.best != nil && gun.trouble != nil && !gun.cause.isEmpty)
    }

    /// What `RIDE.open` gets: the page's `showRide`.
    @Test func whatThePictureIsAskedToShow() throws {
        let engine = try engine()
        let stage = try #require(engine.stage(.surf, group: "Board", name: "Longboard", blownOut))
        let day = StageOrder(stage, world: .surf, day: true, still: false)
        #expect(day.sport == "surf" && day.name == "Longboard" && day.facts == stage.facts)
        #expect(day.trouble == stage.trouble && day.cause == stage.cause && day.still == nil)
        let best = StageOrder(stage, world: .surf, day: false, still: false)
        #expect(best.trouble == nil && best.cause.isEmpty)
        #expect(best.facts["size"] == stage.best?["size"] && best.facts["felt"] == stage.facts["felt"])
        // under Reduce Motion one picture: sooner when the ride ends in a fall
        #expect(StageOrder(stage, world: .surf, day: false, still: true).still == 4.4)
        #expect(StageOrder(stage, world: .surf, day: true, still: true).still == (stage.trouble == "wild" ? 3.6 : 4.4))

        #expect(best.call.hasPrefix("STAGE.open({") && best.call.hasSuffix("})"))
        let sent = try #require(JSONSerialization.jsonObject(with: Data(best.call.dropFirst(11).dropLast(1).utf8)) as? [String: Any])
        #expect(sent["sport"] as? String == "surf" && sent["name"] as? String == "Longboard" && sent["trouble"] is NSNull)
        #expect((sent["facts"] as? [String: Double])?["size"] == stage.best?["size"] && sent["still"] == nil)
        // the reader rides it: said to the page, with the numbers it was made for, and never under Reduce Motion
        #expect(sent["play"] == nil && (sent["best"] as? [String: Double])?["size"] == stage.best?["size"])
        #expect(StageOrder(stage, world: .surf, day: false, still: false, play: true).call.contains("\"play\":true"))
        #expect(!StageOrder(stage, world: .surf, day: false, still: true, play: true).play)
        // another hour's numbers do not throw a rider back to the start; the other day, and the end of the ride, do
        let ridden = StageOrder(stage, world: .surf, day: false, still: false, play: true)
        #expect(ridden.goesOn(from: ridden) && !ridden.goesOn(from: nil) && !best.goesOn(from: ridden))
        #expect(!StageOrder(stage, world: .surf, day: true, still: false, play: true).goesOn(from: ridden))
        // what the fish says between two rides goes along, in the reader's language
        #expect((sent["words"] as? [String: String])?["rewind"] == "Rewinding")
        let skis = try #require(engine.ranking(.ski, group: "Skis", powder)).rows[0].name
        let ski = try #require(engine.stage(.ski, group: "Skis", name: skis, powder))
        #expect(StageOrder(ski, world: .ski, day: true, still: false).sport == "ski")
    }

    /// The card is as high for every row: every row's sentences and bands are known before one is shown.
    @Test func everyRowHasItsWordsAndBands() throws {
        let engine = try engine()
        for (world, group, facts) in [(World.surf, "Board", messy), (.surf, "Board", blownOut), (.ski, "Skis", powder), (.ski, "Snowboard", powder)] {
            for row in try #require(engine.ranking(world, group: group, facts)).rows {
                let stage = try #require(engine.stage(world, group: group, name: row.name, facts), "\(group) \(row.name)")
                for day in [true, false] {
                    let show = StageShow(stage, day: day)
                    #expect(!show.title.isEmpty && !show.sentence.isEmpty, "\(row.name)")
                    #expect(StageShow.sentences(stage).contains(show.sentence), "\(row.name)")
                    #expect(show.bands.count == stage.gauges.count && (stage.best == nil ? show.bands.isEmpty : (1...6).contains(show.bands.count)), "\(row.name): \(show.bands.count) bands")
                    #expect(show.bands.allSatisfy { band in
                        (0...1).contains(band.at) && !band.say.isEmpty && band.fit.count >= 2
                            && band.fit.map { $0[0] } == band.fit.map { $0[0] }.sorted() && band.fit.allSatisfy { (0...1).contains($0[1]) }
                    }, "\(row.name)")
                }
            }
        }
    }

    // MARK: the files

    @Test func theWebViewGetsItsOwnFilesAndNothingElse() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var files: [String: URL] = [:]
        for path in StageFiles.all {
            let copy = folder.appendingPathComponent(path.replacingOccurrences(of: "/", with: "-"))
            try Data(path.utf8).write(to: copy)
            files[path] = copy
        }
        #expect(StageFiles.all.count == 12)
        func ask(_ address: String) -> (body: Data, kind: String)? { StageFiles.answer(to: URL(string: address)!, from: files) }

        let page = try #require(ask("fishstage://app/index.html"))
        #expect(page.kind.hasPrefix("text/html") && String(decoding: page.body, as: UTF8.self).contains("default-src 'none'"))
        #expect(ask("fishstage://app/index.html?trace") != nil)
        #expect(ask("fishstage://app/stage.js")?.kind.hasPrefix("text/javascript") == true)
        #expect(ask("fishstage://app/design/ride.js")?.body == Data("design/ride.js".utf8))
        #expect(ask("fishstage://app/design/rider/suit.bin.gz")?.kind == "application/octet-stream")
        #expect(ask("fishstage://app/design/rider/head-n.webp")?.kind == "image/webp")
        for refused in ["https://example.com/design/ride.js", "fishstage://elsewhere/design/ride.js", "fishstage://app/design/gear.js",
                        "fishstage://app/design/../design/ride.js", "fishstage://app/design/ride.js?x=1", "fishstage://app/", "fishstage://app/index.html?other",
                        "file:///etc/passwd", "fishstage://app/design/rider/LICENSE.txt", "fishstage://app/design/rider/unheard.bin.gz",
                        "fishstage://app/design/rider/..%2Fride.js"] {
            #expect(ask(refused) == nil, "\(refused)")
        }
        #expect(StageFiles.isPage(StageFiles.page) && !StageFiles.isPage(URL(string: "https://fishforecast.app/index.html")!))
        // a rider file this build does not know has a path the app may fetch, and nothing else has
        #expect(StageFiles.path(of: URL(string: "fishstage://app/design/rider/unheard.bin.gz")!) == "design/rider/unheard.bin.gz")
        #expect(StageFiles.path(of: URL(string: "fishstage://app/design/boards.js")!) == nil)
        #expect(StageFiles.path(of: URL(string: "fishstage://app/design/rider/..%2Fride.js")!) == nil)
        // a file that is missing is not answered
        #expect(StageFiles.answer(to: URL(string: "fishstage://app/design/ride.js")!, from: [:]) == nil)

        // the page allows the app's own scheme and no other source, and loads the page's two programs
        let html = StageFiles.html
        #expect(html.contains("script-src fishstage:;") && html.contains("connect-src fishstage:;") && !html.contains("://"))
        #expect(html.contains("design/figure.js") && html.contains("design/ride.js") && html.contains("user-scalable=no"))
    }

    @Test func aDownloadIsCheckedBeforeItIsKept() {
        let filler = Data(repeating: 0x20, count: 80)
        #expect(StageFiles.reads(Data("window.RIDE = (() => {".utf8) + filler, "design/ride.js"))
        #expect(StageFiles.reads(Data("window.FIGURE = (() => {".utf8) + filler, "design/figure.js"))
        #expect(!StageFiles.reads(Data("<html>Not found</html>".utf8) + filler, "design/ride.js"))
        #expect(!StageFiles.reads(Data("window.RIDE".utf8), "design/ride.js"))
        #expect(StageFiles.reads(Data([0x1F, 0x8B]) + filler, "design/rider/suit.bin.gz"))
        #expect(!StageFiles.reads(filler, "design/rider/suit.bin.gz"))
        #expect(StageFiles.reads(Data("RIFF0000WEBPVP8 ".utf8) + filler, "design/rider/suit.webp"))
        #expect(!StageFiles.reads(Data("RIFF0000WAVEfmt ".utf8) + filler, "design/rider/suit.webp"))
    }

    // MARK: the words in another language

    /// Every file the page's rider script can ask for is on the list: head, wetsuit and coat with their pictures,
    /// and the clothes for the snow.
    @Test func theListIsWhatTheScriptsAskFor() {
        #expect(Set(StageFiles.body) == ["coat", "head", "suit"].reduce(into: ["design/rider/snow.bin.gz"]) { $0.formUnion(["design/rider/\($1).bin.gz", "design/rider/\($1).webp", "design/rider/\($1)-n.webp"]) })
        #expect(StageFiles.body.allSatisfy(StageFiles.isRider))
    }

    /// The texts of the scripts in Turkish, from the app's own table: the reasons under the tiles and the
    /// rows (added to `gear.js` on 27 December 2026), with their numbers, also as one sentence of several.
    @Test func theReasonsAreTranslatedWithTheirNumbers() throws {
        let url = try #require(Bundle.main.url(forResource: "tr", withExtension: "json"))
        let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        func turkish(_ text: String) -> String { Lang.lines(text) { table[$0] } }

        #expect(turkish("Clean and not too big: a day for long, easy rides.") == "Temiz ve çok büyük değil: uzun, rahat sürüşlerin günü.")
        #expect(turkish("12 kn from the sea makes the waves crumble: its width keeps you moving.") == "Denizden esen 12 kn dalgaları dağıtıyor: genişliği seni yürütür.")
        // glued together, as a tile has them: the second sentence carries a number
        let glued = turkish("Clean and not too big: a day for long, easy rides. 12 kn from the sea makes the waves crumble: its width keeps you moving.")
        #expect(glued == "Temiz ve çok büyük değil: uzun, rahat sürüşlerin günü. Denizden esen 12 kn dalgaları dağıtıyor: genişliği seni yürütür.")
        let high = try #require(table["waves head high"]), apart = try #require(table["%@ s apart"])
        #expect(turkish("waves head high · 12 s apart") == "\(high) · \(Lang.fill(apart, ["12"]))")

        // everything the scripts say on four days, at the sea and on the mountain: nothing stays English
        let engine = try engine()
        var left: [String] = []
        func check(_ text: String?) {
            guard let text, !text.isEmpty else { return }
            let said = turkish(text)
            // a sentence that came through untouched has no entry; units and numbers alone ("12 kn") have none to need
            for part in said.components(separatedBy: " · ") where text.contains(part) && part.contains(where: \.isLetter) && part.split(separator: " ").count > 2 {
                left.append(part)
            }
        }
        let calm: [String: Double] = ["size": 0.5, "period": 9, "wind": 4, "onshore": 0, "cross": 1, "offshore": 4, "water": 17, "air": 21, "sun": 0.9]
        let thin: [String: Double] = ["fresh": 0, "depth": 18, "temp": 4, "feels": 1, "gust": 70, "rain": 2, "bright": 80]
        for (world, facts) in [(World.surf, messy), (.surf, blownOut), (.surf, calm), (.ski, powder), (.ski, thin)] {
            for tile in engine.tiles(world, facts) {
                check(tile.text)
                let ranking = try #require(engine.ranking(world, group: tile.group, facts))
                check(ranking.facts)
                for row in ranking.rows {
                    check(row.text)
                    guard let stage = engine.stage(world, group: tile.group, name: row.name, facts) else { continue }
                    check(stage.text)
                    check(stage.why)
                    for gauge in stage.gauges {
                        #expect(table[gauge.label] != nil, "\(gauge.label)")
                        for mark in [gauge.day, gauge.best] where !mark.say.contains(where: \.isNumber) { #expect(table[mark.say] != nil, "\(mark.say)") }
                    }
                }
            }
        }
        #expect(left.isEmpty, "not translated: \(Set(left).sorted())")
    }

    @Test func aBandsWordsInAnotherLanguage() {
        // English stays as the scripts wrote it
        #expect(StageWords.say("1.5 m, head high") == "1.5 m, head high" && StageWords.say("fair") == "fair")
        #expect(StageWords.label("waves at the beach") == "Waves at the beach")
    }
}

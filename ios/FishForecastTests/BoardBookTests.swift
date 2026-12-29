import Foundation
import SwiftUI
import Testing
@testable import FishForecast

/// The book of the boards against the page: every point of its drawings, the verdicts, and its words in the other
/// languages. `board-samples.json` is what `docs/design/boards.js` drew and said, written with the scripts beside it
/// (`boards.js`, `stage-gear.js`, `stage-gear-view.js`) by `ios/Tools/board_samples.mjs`.
@MainActor
@Suite("The book of the boards", .serialized)
struct BoardBook {
    private final class Marker {}

    private struct Samples: Decodable {
        struct Board: Decodable {
            let plan, side, above, beside, middle: [Double]
            let leads, numbers: [[Double]]
            let heat, feet: [[[Double]]]
            let ramp: [[[[Double]]]]
            let measures: [String]
            let question: String
            let sliders: [Slider]
        }
        struct Slider: Decodable {
            let key: String
            let low, high, step, value: Double
            let say: String
        }
        struct Verdict: Decodable {
            let one, two: String
            let day: [String: Double]
            let html: String
        }
        let day: [String: Double]
        let boards: [String: Board]
        let verdicts: [Verdict]
    }

    private static func file(_ name: String, _ kind: String) throws -> Data {
        try Data(contentsOf: #require(Bundle(for: Marker.self).url(forResource: name, withExtension: kind), "\(name).\(kind) is not in the test bundle"))
    }
    private static func text(_ name: String) throws -> String { String(decoding: try file(name, "js"), as: UTF8.self) }
    private func samples() throws -> Samples { try JSONDecoder().decode(Samples.self, from: Self.file("board-samples", "json")) }
    private func engine(boards: String? = nil) throws -> GearEngine {
        try #require(GearEngine(gear: Self.text("stage-gear"), view: Self.text("stage-gear-view"), jokes: nil, boards: boards ?? Self.text("boards")))
    }

    private func flat(_ points: [CGPoint]) -> [Double] { points.flatMap { [$0.x, $0.y] } }
    /// The page writes a tenth of a unit; the app does not round.
    private func alike(_ mine: [Double], _ page: [Double], _ what: String) {
        #expect(mine.count == page.count, "\(what): \(mine.count) numbers, the page has \(page.count)")
        for (a, b) in zip(mine, page) where abs(a - b) > 0.0501 { Issue.record("\(what): \(a) is not \(b)"); return }
    }

    /// Outline, side, fins, marks, numbers, warm spots and feet of all eight, point for point.
    @Test func theDrawingIsThePagesOwn() throws {
        let engine = try engine(), samples = try samples()
        #expect(Set(engine.boards) == Set(samples.boards.keys) && engine.boards.count == 8)
        for (name, want) in samples.boards {
            let page = try #require(engine.board(name), "\(name)"), plan = BoardPlan(page.size)
            alike(flat(plan.outline), want.plan, "\(name) from above")
            alike(flat(plan.side), want.side, "\(name) from the side")
            alike(plan.finsAbove.flatMap { flat([$0[0], $0[1], $0[2], $0[3], $0[0]]) }, want.above, "\(name) fins from above")
            alike(plan.finsBeside.flatMap(flat), want.beside, "\(name) fins from the side")
            // "M24 84H336", then "M<x> 81v6" for every foot
            alike([24, BoardPlan.middle, 336] + plan.feet.flatMap { [$0, BoardPlan.middle - 3, 6] }, want.middle, "\(name) feet")
            let marks = page.parts.compactMap { plan.mark($0.at) }
            #expect(marks.count == page.parts.count)
            alike(marks.flatMap { flat([$0.number]) }, want.numbers.flatMap { $0 }, "\(name) numbers")
            alike(marks.flatMap { flat([$0.from, $0.to]) }, want.leads.flatMap { $0 }, "\(name) lines")
            #expect(page.doings.count == want.heat.count)
            for (index, doing) in page.doings.enumerated() {
                let spots = doing.presses.map(plan.warmth), feet = plan.feet(doing.presses).compactMap { $0 }
                alike(spots.flatMap { [$0.centre.x, $0.centre.y, $0.radii.width, $0.radii.height] }, want.heat[index].flatMap { $0 }, "\(name) \(doing.name)")
                alike(feet.flatMap { [$0.centre.x, $0.centre.y, $0.radii.width, $0.radii.height, $0.turn] }, want.feet[index].flatMap { $0 }, "\(name) \(doing.name) feet")
                for (spot, ramp) in zip(spots, want.ramp[index]) {
                    #expect(spot.colours == ramp.map { BoardPlan.Colour(UInt32($0[1])) } && BoardPlan.ramp.map(\.at) == ramp.map { $0[0] } && BoardPlan.ramp.map(\.share) == ramp.map { $0[2] })
                }
            }
            let size = page.size
            let measures = [size.l, size.w, size.t].enumerated().map { ($0 == 0 ? BoardPlan.feet($1) : BoardPlan.inch($1)) + " " + BoardPlan.centimetres($1) } + ["\(size.fins)"]
            #expect(measures == want.measures, "\(name)")
            #expect(BookWords.question(page) == want.question)
        }
    }

    /// The four sliders go as far as the page's and begin where its do.
    @Test func theSlidersAreThePagesOwn() throws {
        let engine = try engine(), samples = try samples(), start = BoardDay(samples.day)
        for board in samples.boards.values {
            #expect(board.sliders.map(\.key) == ["size", "period", "wind", "from"])
            for (slider, bar) in zip(board.sliders, [BoardDay.size, BoardDay.period, BoardDay.wind, BoardDay.from]) {
                #expect(bar.low == slider.low && bar.high == slider.high && bar.step == slider.step)
                #expect(start[keyPath: bar.key] == slider.value, "\(slider.key)")
                let say = switch slider.key { case "size": engine.sizeWords(start.size); case "period": "\(Num.int(start.period)) s"; case "wind": "\(Num.int(start.wind)) kn"; default: BoardDay.blows(start.from) }
                #expect(say == slider.say)
            }
        }
        #expect(BoardDay([:]) == BoardDay() && BoardDay(["size": 9, "period": 1, "wind": 0]).values == ["size": 3, "period": 4, "wind": 0, "from": 180])
    }

    /// The verdict comes as a piece of the page: taken apart, nothing of it is lost and no tag is left.
    @Test func theVerdictIsTakenApart() throws {
        let engine = try engine(), samples = try samples()
        var heads = Set<String>()
        for want in samples.verdicts {
            var day = BoardDay()
            (day.size, day.period, day.wind, day.from) = (want.day["size"]!, want.day["period"]!, want.day["wind"]!, want.day["from"]!)
            let verdict = try #require(engine.verdict(want.one, want.two, day), "\(want.html)")
            #expect(verdict == BoardVerdict(html: want.html))
            let words = ([verdict.head] + verdict.sides.flatMap { [$0.name, $0.grade] } + [verdict.why]).joined()
            #expect(words == want.html.replacing(/<[^>]*>/, with: "").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&amp;", with: "&"))
            #expect(!words.contains("<") && verdict.sides.count == 2 && verdict.sides.allSatisfy { (0.02...1).contains($0.share) })
            #expect(BookWords.head(verdict, names: engine.boards) == verdict.head)      // English stays as the scripts wrote it
            heads.insert(verdict.head)
        }
        #expect(heads.count > 6)
        for bad in ["", "Take the fish.", "<b>Take</b><p>x</p>", "<b>a<script>x</script></b><div></div><p></p>", "<b>a</b><div><span>x</span></div><div><span>y</span></div><p>z</p>"] {
            #expect(BoardVerdict(html: bad) == nil, "\(bad)")
        }
        #expect(BoardVerdict(html: "<b>a &amp;lt; b</b>" + String(repeating: "<div><span>x</span><i><u style=\"width:50%\"></u></i><em>y</em></div>", count: 2) + "<p></p>")?.head == "a &lt; b")
    }

    /// No file, one that does not read, or one of another make: no book, and "What to take" as it was.
    @Test func withoutTheFileThereIsNoBook() throws {
        let gear = try Self.text("stage-gear"), view = try Self.text("stage-gear-view")
        for boards in [nil, "", "window.BOARDBOOK = (", "window.BOARDBOOK = {has: () => true};", "window.BOARDBOOK = {BOOK: {Fish: {}}, WEIGHT: {}, LIKE: {}, ASK: {}};"] {
            let engine = try #require(GearEngine(gear: gear, view: view, jokes: nil, boards: boards))
            #expect(engine.board("Fish") == nil && engine.stages, "\(boards ?? "nil")")
            #expect(engine.verdict("Fish", "Groveller", BoardDay()) == nil)
        }
        #expect(try engine().board("Leave the board at home") == nil)
        // a source that is no web address is not a link
        let engine = try engine(boards: Self.text("boards").replacingOccurrences(of: "https://www.warmwinds.com/", with: "javascript:alert(1)//"))
        let fish = try #require(engine.board("Fish"))
        #expect(fish.from.count == 3 && fish.sources.count == 2)
    }

    /// The weight runs from one picture into the next: half-way it is half-way, and at the end it is the next one.
    @Test func theWeightRunsFromOneToTheNext() throws {
        let page = try #require(try engine().board("Fish")), plan = BoardPlan(page.size)
        let flows = page.doings.map { WeightFlow(plan, $0.presses) }
        #expect(flows.allSatisfy { $0.numbers.count == 44 && $0.spots.count == 2 })
        var step = flows[1] - flows[0]
        step.scale(by: 0.5)
        let half = (flows[0] + step).spots, a = flows[0].spots, b = flows[1].spots
        for i in 0..<2 {
            #expect(abs(half[i].centre.x - (a[i].centre.x + b[i].centre.x) / 2) < 1e-9)
            #expect(a[i].strength == 0 && b[i].strength == 1 && half[i].strength == 0.5)      // lying down there are no feet
        }
        #expect((flows[0] + .zero) == flows[0])
    }

    /// Everything the book says has a translation in all seven languages, and the verdict's sentences come out
    /// whole: no English left in them.
    @Test(arguments: ["tr", "nl", "de", "fr", "es", "pt", "ar"])
    func theBookInAnotherLanguage(_ code: String) throws {
        let url = try #require(Bundle.main.url(forResource: code, withExtension: "json"))
        let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url)), engine = try engine(), samples = try samples()
        for name in engine.boards {
            let page = try #require(engine.board(name))
            let texts = [name, BookWords.short(name), page.sum, page.use, page.says] + page.parts.flatMap { [$0.title, $0.why] } + page.past.flatMap { [$0.title, $0.text] }
                + page.doings.flatMap { [$0.name, $0.how] } + page.like + page.more.flatMap { [$0.title, $0.text] }
            for text in texts { #expect(table[text] != nil, "\(code): \(text)") }
        }
        Lang.use(code: code, table: table)
        defer { Lang.use("en") }
        var english = Set<String>()
        for want in samples.verdicts {
            let page = try #require(engine.board(want.one)), verdict = try #require(BoardVerdict(html: want.html))
            let head = BookWords.head(verdict, names: engine.boards), why = BookWords.why(verdict, page: page, names: engine.boards)
            #expect(!head.contains("%") && !why.contains("%") && head != verdict.head, "\(head)")
            #expect(verdict.why.isEmpty == why.isEmpty)
            if !why.isEmpty, why == verdict.why { english.insert(why) }
            for word in ["Best of all", "Neither", "Take the", "Made for", " waves "] where why.contains(word) || head.contains(word) { english.insert(why) }
            for side in verdict.sides { #expect(table[side.name] != nil && table[side.grade] != nil) }
        }
        #expect(english.isEmpty, "\(code): \(english)")
    }
}

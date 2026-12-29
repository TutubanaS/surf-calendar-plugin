import Foundation
import JavaScriptCore

/// The little drawing of an item: `art` in `docs/design/gear.js`.
struct GearArt: Decodable, Sendable, Equatable {
    /// A surfboard seen from above: length and width from 0 to 1, and the shape of its tail.
    struct Board: Sendable, Equatable {
        let length: Double
        let width: Double
        let tail: String
    }

    var board: Board?
    /// A pair of skis: their width from 0 to 1.
    var skis: Double?
    /// "twin", "directional" or "powder".
    var snowboard: String?
    var icon: String?

    private enum Keys: String, CodingKey { case board, skis, snowboard, icon }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        if var parts = try? box.nestedUnkeyedContainer(forKey: .board) {
            let length = try parts.decode(Double.self), width = try parts.decode(Double.self)
            board = Board(length: length, width: width, tail: (try? parts.decode(String.self)) ?? "round")
        }
        skis = try? box.decode(Double.self, forKey: .skis)
        snowboard = try? box.decode(String.self, forKey: .snowboard)
        icon = try? box.decode(String.self, forKey: .icon)
    }
}

/// The day's pick of one group: a tile of "What to take".
struct GearTile: Decodable, Sendable, Identifiable, Equatable {
    let group: String
    /// The group's name, with ", at a stretch" when the pick only half fits.
    let label: String
    let name: String
    let text: String
    let art: GearArt

    var id: String { group }
}

/// A kind of thing a group ranks: "Fish", with what the rules say about it and its drawing.
struct GearKind: Decodable, Sendable, Identifiable, Equatable {
    let name: String
    let text: String
    let art: GearArt

    var id: String { name }
}

/// A whole group from best to worst.
struct GearRanking: Decodable, Sendable, Equatable {
    struct Row: Decodable, Sendable, Identifiable, Equatable {
        /// "Today's pick", "Would also do", "A stretch", "Not today"…
        let grade: String
        let name: String
        /// The pick's own text; for the others, why they lost.
        let text: String
        let art: GearArt
        /// How well it fits the day, 0 to 1. Missing when there was nothing to judge it on.
        let score: Double?
        /// The day's pick.
        let on: Bool
        /// Not an option today.
        let off: Bool

        var id: String { name }
    }

    let label: String
    /// The numbers it was ranked on, in words: "waves chest high · 12 s apart · solid push".
    let facts: String
    let rows: [Row]
}

/// One thing on the stage beside a ranking, as `GEARVIEW.stage()` gives it: its numbers on this day and on the
/// day it was made for, what goes wrong with it on this one, a sentence for either, and a band per number.
struct GearStage: Decodable, Sendable, Equatable {
    /// Where a number stands on its band (0 to 1), in words, and how well it suits the thing (0 to 1).
    struct Mark: Decodable, Sendable, Equatable {
        let at: Double
        let say: String
        let m: Double
    }

    struct Gauge: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let label: String
        /// The band from end to end: places along it with how well the number there suits the thing.
        let fit: [[Double]]
        let best: Mark
        let day: Mark

        var id: String { key }
    }

    let name: String
    /// The numbers of the day it was made for. Missing for the advice to take nothing: that has no such day.
    let best: [String: Double]?
    let facts: [String: Double]
    /// "weak", "wild", "empty", or nothing when it would do.
    let trouble: String?
    let cause: [String]
    /// What is said of it at its best.
    let text: String
    /// What is said of it on this day.
    let why: String?
    let gauges: [Gauge]

    private enum Keys: String, CodingKey { case name, best, facts, trouble, cause, text, why, gauges }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        name = try box.decode(String.self, forKey: .name)
        // a number the scripts could not work out arrives as null and is left out
        best = (try? box.decode([String: Double?].self, forKey: .best))?.compactMapValues { $0 }
        facts = try box.decode([String: Double?].self, forKey: .facts).compactMapValues { $0 }
        trouble = try? box.decode(String.self, forKey: .trouble)
        cause = (try? box.decode([String].self, forKey: .cause)) ?? []
        text = try box.decode(String.self, forKey: .text)
        why = try? box.decode(String.self, forKey: .why)
        gauges = (try? box.decode([Gauge].self, forKey: .gauges)) ?? []
    }
}

/// One line for the camera frame on a day that is not today: `docs/design/jokes.js`.
struct CameraJoke: Sendable, Equatable {
    let title: String
    let surf: String
    let ski: String

    func text(_ world: World) -> String { world == .ski ? ski : surf }
}

/// Runs the page's own "what to take" code, `docs/design/gear.js` and `gear-view.js`, as it is in the
/// repository: the rules are edited there and nothing in the app has to change with them. The scripts
/// only compute; they get no access to anything in the app.
@MainActor
final class GearEngine {
    private let context: JSContext
    private let bridge: JSValue
    /// Whether the scripts can give whole rankings (older copies of `gear-view.js` only picked).
    let ranks: Bool
    /// Whether they know the stage beside a ranking (`GEARVIEW.staged` and `stage`, from December 2026).
    let stages: Bool
    /// The book of the boards (`docs/design/boards.js`), read when a page of it is first asked for.
    private var unread: String?
    let later: [CameraJoke]
    let earlier: [CameraJoke]

    /// The few lines the page keeps for when `jokes.js` is missing.
    static var spareLater: [CameraJoke] {
        [CameraJoke(title: tr("Footage is only available for today"),
                    surf: tr("We cannot see the future, as you can imagine."), ski: tr("We cannot see the future, as you can imagine."))]
    }
    static var spareEarlier: [CameraJoke] {
        [CameraJoke(title: tr("The past stays in the past"), surf: tr("Nobody kept the tape."), ski: tr("Nobody kept the tape."))]
    }

    private static let shim = """
    var FF = {
      ready: function () { return typeof GEARVIEW === 'object' && typeof GEARVIEW.pick === 'function' && typeof GEAR === 'object'; },
      ranks: function () { return typeof GEARVIEW.tiles === 'function' && typeof GEARVIEW.options === 'function'; },
      suit: function (facts) {
        var p = GEARVIEW.pick('surf', facts).find(function (p) { return p.label === 'Wetsuit'; });
        return p && p.item.say ? p.item.say : null;
      },
      suitName: function (facts) {
        var p = GEARVIEW.pick('surf', facts).find(function (p) { return p.label === 'Wetsuit'; });
        return p && p.item.name ? p.item.name : null;
      },
      tiles: function (sport, facts) { return JSON.stringify(GEARVIEW.tiles(sport, facts)); },
      options: function (sport, label, facts) { return JSON.stringify(GEARVIEW.options(sport, label, facts)); },
      stages: function () { return typeof GEARVIEW.staged === 'function' && typeof GEARVIEW.stage === 'function'; },
      staged: function (sport, label, name) { return !!GEARVIEW.staged(sport, label, name); },
      stage: function (sport, label, name, facts) { return JSON.stringify(GEARVIEW.stage(sport, label, name, facts)); },
      title: function (sport) { return (GEAR[sport] || {}).title || 'What to take'; },
      kinds: function (sport, label) {
        var group = ((GEAR[sport] || {}).groups || []).find(function (g) { return g.label === label; });
        var items = group ? group.items.filter(function (i) { return i.fit; }) : [];
        return JSON.stringify(items.map(function (i) { return {name: i.name, text: i.text || '', art: i.art || {}}; }));
      },
      sizeWord: function (v) { return GEARVIEW.words('size', v); },
      boards: function () { return JSON.stringify(typeof BOARDBOOK === 'object' && BOARDBOOK.BOOK && BOARDBOOK.WEIGHT && BOARDBOOK.LIKE && BOARDBOOK.ASK ? Object.keys(BOARDBOOK.BOOK) : []); },
      board: function (name) {
        var B = BOARDBOOK, b = B.BOOK[name], a = B.ASK[name], r = B.BOOK[a.with], S = B.SOURCES || {};
        var size = function (b) { return {l: b.l, w: b.w, t: b.t, tail: b.tail, nose: b.nose, rock: b.rock, fins: b.fins}; };
        var pair = function (p) { return {title: p[0], text: p[1]}; };
        return JSON.stringify({name: name, size: size(b), sum: b.sum, use: b.use, parts: b.parts.map(function (p) { return {at: p[0], title: p[1], why: p[2]}; }),
          past: b.past.map(pair), from: (b.from || []).filter(function (k) { return S[k]; }).map(function (k) { return pair(S[k]); }),
          doings: B.WEIGHT[name].map(function (w) { return {name: w[0], how: w[1], press: w[2]}; }), like: B.LIKE[name],
          rival: {name: a.with, size: size(r), like: B.LIKE[a.with]}, says: a.says, more: a.more.map(pair)});
      },
      verdict: function (one, two, v) { return String(BOARDBOOK.verdict(one, two, v)); },
      reasons: function (name) {
        var g = GEARVIEW.groups('surf').find(function (g) { return g.label === 'Board'; }), i = g && g.items.find(function (i) { return i.name === name; }), out = [];
        Object.keys((i && i.why) || {}).forEach(function (k) { [].concat(i.why[k]).forEach(function (s) { if (typeof s === 'string') out.push(s); }); });
        return JSON.stringify(out);
      },
      jokes: function () { return JSON.stringify(window.CAM_JOKES || null); }
    };
    """

    /// Nil when the scripts do not load: the app then goes without the ranking, as the page does.
    init?(gear: String, view: String, jokes: String?, boards: String? = nil) {
        guard let context = JSContext() else { return nil }
        context.exceptionHandler = { _, _ in }              // a script that throws leaves its part out; nothing to recover
        context.evaluateScript("var window = this;")
        context.evaluateScript(gear)
        context.evaluateScript(view)
        if let jokes { context.evaluateScript(jokes) }
        context.evaluateScript(Self.shim)
        guard let bridge = context.objectForKeyedSubscript("FF"), !bridge.isUndefined,
              bridge.invokeMethod("ready", withArguments: [])?.toBool() == true else { return nil }
        self.context = context
        self.bridge = bridge
        unread = boards
        ranks = bridge.invokeMethod("ranks", withArguments: [])?.toBool() == true
        stages = ranks && bridge.invokeMethod("stages", withArguments: [])?.toBool() == true

        var later = Self.spareLater, earlier = Self.spareEarlier
        if let text = bridge.invokeMethod("jokes", withArguments: [])?.toString(),
           let lists = try? JSONDecoder().decode([String: [[JokeText]]].self, from: Data(text.utf8)) {
            func jokes(_ key: String) -> [CameraJoke] {
                (lists[key] ?? []).compactMap { pair in
                    guard pair.count == 2, let title = pair[0].lines.first, let surf = pair[1].lines.first else { return nil }
                    return CameraJoke(title: title, surf: surf, ski: pair[1].lines.last ?? surf)
                }
            }
            if !jokes("later").isEmpty { later = jokes("later") }
            if !jokes("earlier").isEmpty { earlier = jokes("earlier") }
        }
        self.later = later
        self.earlier = earlier
    }

    /// A joke's text is one line, or a pair: one for surf and one for ski.
    private struct JokeText: Decodable {
        let lines: [String]

        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let pair = try? value.decode([String].self) {
                lines = pair
            } else {
                lines = [try value.decode(String.self)]
            }
        }
    }

    private func sport(_ world: World) -> String { world == .ski ? "ski" : "surf" }

    private func decode<T: Decodable>(_ type: T.Type, _ value: JSValue?) -> T? {
        guard let value, value.isString, let text = value.toString() else { return nil }
        return try? JSONDecoder().decode(type, from: Data(text.utf8))
    }

    // The scripts only compute: the same numbers always give the same answer. Each answer is kept, because a
    // place's screen asks for the wetsuit of every hour of the forecast, and a day that is looked at twice
    // asks for its picks twice. A new copy of the scripts is a new engine, with nothing kept.
    private var suits: [String: String?] = [:]
    private var picks: [String: [GearTile]] = [:]
    private var rankings: [String: GearRanking?] = [:]
    private var staged: [String: Bool] = [:]
    private var staging: [String: GearStage?] = [:]

    private func memo(_ name: String, _ facts: [String: Double]) -> String {
        var key = name
        for fact in facts.sorted(by: { $0.key < $1.key }) { key += "|\(fact.key)=\(fact.value)" }
        return key
    }

    /// The wetsuit for a set of numbers (water, air, wind, sun), in the words the day's sentence uses.
    func suit(_ facts: [String: Double]) -> String? {
        let key = memo("", facts)
        if let known = suits[key] { return known }
        var answer: String?
        if let value = bridge.invokeMethod("suit", withArguments: [facts]), value.isString { answer = value.toString() }
        if suits.count > 4_000 { suits.removeAll(keepingCapacity: true) }
        suits[key] = answer
        return answer
    }

    /// The same wetsuit by the short name its tile has ("6/5 hooded"), for the day card's line.
    func suitName(_ facts: [String: Double]) -> String? {
        let key = memo("name", facts)
        if let known = suits[key] { return known }
        var answer: String?
        if let value = bridge.invokeMethod("suitName", withArguments: [facts]), value.isString { answer = value.toString() }
        if suits.count > 4_000 { suits.removeAll(keepingCapacity: true) }
        suits[key] = answer
        return answer
    }

    /// The kinds of thing a group ranks, as `gear.js` lists them: what a reader can say they own. The item
    /// that stands for taking nothing ("Leave the board at home") is not a kind.
    func kinds(_ world: World, group: String) -> [GearKind] {
        decode([GearKind].self, bridge.invokeMethod("kinds", withArguments: [sport(world), group])) ?? []
    }

    func title(_ world: World) -> String {
        bridge.invokeMethod("title", withArguments: [sport(world)])?.toString() ?? tr("What to take")
    }

    /// The best of every group for a day's numbers.
    func tiles(_ world: World, _ facts: [String: Double]) -> [GearTile] {
        guard ranks else { return [] }
        let key = memo(sport(world), facts)
        if let known = picks[key] { return known }
        let answer = decode([GearTile].self, bridge.invokeMethod("tiles", withArguments: [sport(world), facts])) ?? []
        if picks.count > 500 { picks.removeAll(keepingCapacity: true) }
        picks[key] = answer
        return answer
    }

    /// One group from best to worst.
    func ranking(_ world: World, group: String, _ facts: [String: Double]) -> GearRanking? {
        guard ranks else { return nil }
        let key = memo("\(sport(world))|\(group)", facts)
        if let known = rankings[key] { return known }
        let answer = decode(GearRanking.self, bridge.invokeMethod("options", withArguments: [sport(world), group, facts]))
        if rankings.count > 500 { rankings.removeAll(keepingCapacity: true) }
        rankings[key] = answer
        return answer
    }

    /// Whether a row of a ranking has a stage: a thing with a day it was made for, or the advice to take
    /// nothing in a group that has such things.
    func staged(_ world: World, group: String, name: String) -> Bool {
        guard stages else { return false }
        let key = "\(sport(world))|\(group)|\(name)"
        if let known = staged[key] { return known }
        let answer = bridge.invokeMethod("staged", withArguments: [sport(world), group, name])?.toBool() == true
        staged[key] = answer
        return answer
    }

    /// That row on the stage, for a day's numbers.
    func stage(_ world: World, group: String, name: String, _ facts: [String: Double]) -> GearStage? {
        guard staged(world, group: group, name: name) else { return nil }
        let key = memo("\(sport(world))|\(group)|\(name)", facts)
        if let known = staging[key] { return known }
        let answer = decode(GearStage.self, bridge.invokeMethod("stage", withArguments: [sport(world), group, name, facts]))
        if staging.count > 500 { staging.removeAll(keepingCapacity: true) }
        staging[key] = answer
        return answer
    }

    // MARK: the book of the boards

    /// The boards that have a page, by their names in `gear.js`. None without the file, or with one of another make.
    private(set) lazy var boards: [String] = {
        guard let script = unread else { return [] }
        unread = nil
        return Trace.time("board book") {
            context.evaluateScript(script)
            return decode([String].self, bridge.invokeMethod("boards", withArguments: [])) ?? []
        }
    }()
    private var pages: [String: BoardPage?] = [:]
    private var reasons: [String: [String]] = [:]

    /// A board's page, when it has one that can be shown whole.
    func board(_ name: String) -> BoardPage? {
        guard boards.contains(name) else { return nil }
        if let known = pages[name] { return known }
        let page = decode(BoardPage.self, bridge.invokeMethod("board", withArguments: [name])).flatMap { $0.whole ? $0 : nil }
        pages[name] = page
        return page
    }

    /// Which of the two boards to take on a day, by the same sum as the ranking.
    func verdict(_ one: String, _ two: String, _ day: BoardDay) -> BoardVerdict? {
        guard !boards.isEmpty, let answer = bridge.invokeMethod("verdict", withArguments: [one, two, day.values]), answer.isString else { return nil }
        return answer.toString().flatMap { BoardVerdict(html: $0) }
    }

    /// Everything `gear.js` can hold against a board: the verdict keeps room for the longest.
    func reasons(against name: String) -> [String] {
        if let known = reasons[name] { return known }
        let answer = decode([String].self, bridge.invokeMethod("reasons", withArguments: [name])) ?? []
        reasons[name] = answer
        return answer
    }

    /// "1.2 m, chest high"
    func sizeWords(_ metres: Double) -> String {
        let word = bridge.invokeMethod("sizeWord", withArguments: [metres]), number = String(format: "%.1f", metres)
        guard let word, word.isString, let text = word.toString() else { return "\(number) m" }
        let said = tr(word: text)
        return tr("\(number) m, \(said)")
    }
}

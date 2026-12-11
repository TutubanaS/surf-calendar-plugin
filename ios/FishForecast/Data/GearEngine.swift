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
    let later: [CameraJoke]
    let earlier: [CameraJoke]

    /// The few lines the page keeps for when `jokes.js` is missing.
    static let spareLater = [CameraJoke(title: "Footage is only available for today",
                                        surf: "We cannot see the future, as you can imagine.", ski: "We cannot see the future, as you can imagine.")]
    static let spareEarlier = [CameraJoke(title: "The past stays in the past", surf: "Nobody kept the tape.", ski: "Nobody kept the tape.")]

    private static let shim = """
    var FF = {
      ready: function () { return typeof GEARVIEW === 'object' && typeof GEARVIEW.pick === 'function' && typeof GEAR === 'object'; },
      ranks: function () { return typeof GEARVIEW.tiles === 'function' && typeof GEARVIEW.options === 'function'; },
      suit: function (facts) {
        var p = GEARVIEW.pick('surf', facts).find(function (p) { return p.label === 'Wetsuit'; });
        return p && p.item.say ? p.item.say : null;
      },
      tiles: function (sport, facts) { return JSON.stringify(GEARVIEW.tiles(sport, facts)); },
      options: function (sport, label, facts) { return JSON.stringify(GEARVIEW.options(sport, label, facts)); },
      title: function (sport) { return (GEAR[sport] || {}).title || 'What to take'; },
      jokes: function () { return JSON.stringify(window.CAM_JOKES || null); }
    };
    """

    /// Nil when the scripts do not load: the app then goes without the ranking, as the page does.
    init?(gear: String, view: String, jokes: String?) {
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
        ranks = bridge.invokeMethod("ranks", withArguments: [])?.toBool() == true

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

    /// The wetsuit for a set of numbers (water, air, wind, sun), in the words the day's sentence uses.
    func suit(_ facts: [String: Double]) -> String? {
        guard let value = bridge.invokeMethod("suit", withArguments: [facts]), value.isString else { return nil }
        return value.toString()
    }

    func title(_ world: World) -> String {
        bridge.invokeMethod("title", withArguments: [sport(world)])?.toString() ?? "What to take"
    }

    /// The best of every group for a day's numbers.
    func tiles(_ world: World, _ facts: [String: Double]) -> [GearTile] {
        guard ranks else { return [] }
        return decode([GearTile].self, bridge.invokeMethod("tiles", withArguments: [sport(world), facts])) ?? []
    }

    /// One group from best to worst.
    func ranking(_ world: World, group: String, _ facts: [String: Double]) -> GearRanking? {
        guard ranks else { return nil }
        return decode(GearRanking.self, bridge.invokeMethod("options", withArguments: [sport(world), group, facts]))
    }
}

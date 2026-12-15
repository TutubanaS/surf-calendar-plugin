import Foundation

/// Something the reader owns and takes along: a board, a wetsuit, a pair of skis or a snowboard.
/// `kind` is the name of an item in `docs/design/gear.js` ("Fish"), which is what the ranking knows it by;
/// `name` is what the reader calls their own ("Twin fish 5'8").
struct OwnedGear: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    let world: World
    /// The group of `gear.js` it belongs to: "Board", "Wetsuit", "Skis", "Snowboard".
    let group: String
    var kind: String
    var name: String
}

/// A list of places the reader made themselves, on one side: a name and the places in it.
struct PlaceList: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    let world: World
    var name: String
    var places: [String] = []
}

/// How one owned thing fits a day, by the ranking of its group.
struct OwnFit: Identifiable, Equatable, Sendable {
    let gear: OwnedGear
    /// How well its kind fits the day, 0 to 1.
    let score: Double
    /// Its kind is the day's pick.
    let picked: Bool
    /// Worth taking: the day's pick, or a fit of one half or more. Under one half the ranking itself calls
    /// an item a stretch, and on a day when the advice is to stay out nothing is worth taking.
    let good: Bool
    /// Made for the day: the pick, or as good as it. This is what marks a day in the list of places;
    /// "would do" is not a reason to go.
    var ideal: Bool { good && (picked || score >= 0.8) }

    var id: UUID { gear.id }
}

enum Inventory {
    /// What a reader can own on each side: the things you buy once and choose between on the day.
    static func groups(_ world: World) -> [String] {
        world == .ski ? ["Skis", "Snowboard"] : ["Board", "Wetsuit"]
    }

    /// The groups you ride. A day that suits one of yours is worth a mark in the list of places;
    /// a wetsuit that fits is not a reason to go.
    static func rides(_ world: World) -> [String] {
        world == .ski ? ["Skis", "Snowboard"] : ["Board"]
    }

    /// "Boards", "Wetsuits", "Skis", "Snowboards".
    static func title(_ group: String) -> String {
        switch group {
        case "Board": tr("Boards")
        case "Wetsuit": tr("Wetsuits")
        case "Skis": tr("Skis")
        case "Snowboard": tr("Snowboards")
        default: tr(word: group.hasSuffix("s") ? group : group + "s")
        }
    }

    /// "a board", "a wetsuit", "a pair of skis", "a snowboard".
    static func one(_ group: String) -> String {
        switch group {
        case "Board": tr("a board")
        case "Wetsuit": tr("a wetsuit")
        case "Skis": tr("a pair of skis")
        case "Snowboard": tr("a snowboard")
        default: "a \(group.lowercased())"
        }
    }

    /// The reader's things of one group against that group's ranking for a day, the best fit first.
    /// Things whose kind the ranking does not know (a kind dropped from `gear.js`) count as no fit.
    static func fits(_ owned: [OwnedGear], in ranking: GearRanking?) -> [OwnFit] {
        guard let ranking else { return [] }
        let rows = Dictionary(ranking.rows.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        return owned.filter { $0.group == ranking.label }.map { gear in
            let row = rows[gear.kind]
            let score = row?.score ?? 0
            let out = row?.off ?? true
            return OwnFit(gear: gear, score: score, picked: row?.on ?? false, good: !out && (row?.on == true || score >= 0.5))
        }
        .sorted { ($0.picked ? 1 : 0, $0.score) > ($1.picked ? 1 : 0, $1.score) }
    }
}

import Foundation

/// One line of the notes beside the map: what one thing is doing in the picked hour.
struct Fact: Sendable, Identifiable, Equatable {
    enum Tone: Sendable, Equatable {
        case wind(WindKind)
        case swell
        case energy
        case water
        case tide
        case snow
        case sky
        case skiWind(SkiWindLevel)
        case cold
        case freezing
        case score(Double)
        case noScore
    }

    /// What the line means for the day: the colour of its dot. Good is green, so-so amber, bad red;
    /// plain is a number that is neither (the water, the tide).
    enum Verdict: Sendable, Equatable {
        case good, fair, bad, plain
    }

    let tone: Tone
    let label: String
    let text: String
    /// The explanation after the numbers.
    let note: String
    var verdict: Verdict = .plain

    var id: String { label }
}

enum SkiWindLevel: String, Sendable {
    case light, breezy, strong

    init(kmh: Int) {
        self = kmh < 15 ? .light : kmh < 30 ? .breezy : .strong
    }
}

/// What the map shows for the picked hour: the arrows' numbers and the notes under them.
struct HourReport: Sendable, Equatable {
    let title: String
    /// "Fri 11, 16:00, after dark"
    let when: String
    let facts: [Fact]
}

/// The room one line of the notes needs at a place: its label, and the longest things it says in any hour.
struct FactRoom: Sendable, Identifiable, Equatable {
    let label: String
    let longest: [Fact]

    var id: String { label }
}

enum HourFacts {
    /// The lines in the order they are shown, on each side.
    private static let order = ["Wind", "Swell", "Energy", "Water", "Tide", "Score"]
    private static let skiOrder = ["Snow", "Sky", "Wind", "Cold", "0 °C", "Score"]

    /// Every line the notes can show at a place, each with the longest texts it gets in any hour of the
    /// forecast. The notes are laid out with room for these, so they keep one height from hour to hour.
    static func room(_ place: Place, suit: (([String: Double]) -> String?)? = nil) -> [FactRoom] {
        // per line, the four longest texts, longest first: the longest wraps to the most lines, and the
        // runners-up are there for a wrap that falls badly
        var longest: [String: [(fact: Fact, length: Int)]] = [:]
        for index in place.hours.indices {
            for fact in report(place, hour: index, suit: suit).facts {
                var kept = longest[fact.label] ?? []
                let length = fact.text.count + fact.note.count
                if kept.count == 4, length <= kept[3].length { continue }
                if kept.contains(where: { $0.fact == fact }) { continue }
                let at = kept.firstIndex { $0.length < length } ?? kept.count     // after the ones as long: first come stays first
                kept.insert((fact, length), at: at)
                if kept.count > 4 { kept.removeLast() }
                longest[fact.label] = kept
            }
        }
        let order = place.world == .ski ? skiOrder : order
        return longest.keys
            .sorted { (order.firstIndex(of: $0) ?? order.count, $0) < (order.firstIndex(of: $1) ?? order.count, $1) }
            .map { label in FactRoom(label: label, longest: (longest[label] ?? []).map(\.fact)) }
    }

    static let windWords: [WindKind: String] = [
        .offshore: "It blows from the land out to sea. That is the good one: it holds the waves up and keeps their faces clean.",
        .onshore: "It blows from the sea onto the beach. That is the bad one: it pushes the waves over and makes them bumpy.",
        .cross: "It blows along the beach. So-so: light is fine, strong makes it messy.",
        .glassy: "There is almost no wind, so the water is smooth. Good.",
    ]

    static func report(_ place: Place, hour index: Int, suit: (([String: Double]) -> String?)? = nil) -> HourReport {
        let core = place.hours[index], clock = place.clock
        let when = "\(clock.dayLabel(core.time)), \(clock.hhmm(core.time))"
        switch place.kind {
        case .surf(let info):
            return HourReport(title: "Wind and swell", when: when + (core.isDay ? "" : ", after dark"),
                              facts: surf(info, info.hours[index], core, suit: suit))
        case .ski(let info):
            return HourReport(title: "On the mountain", when: when + (core.isDay ? "" : ", lifts closed"),
                              facts: ski(info, info.hours[index], core))
        }
    }

    private static func surf(_ info: SurfInfo, _ h: SurfHour, _ core: HourCore, suit: (([String: Double]) -> String?)?) -> [Fact] {
        let out = info.good.distance(to: h.swellDir)
        let lets = info.reach(h.swellDir)
        let swell: String
        if let blocked = info.blocked, blocked.contains(h.swellDir) {
            swell = "This beach is sheltered from that direction, so little of it gets in."
        } else if info.reachTable != nil {
            swell = lets >= 0.85 ? "This beach is open to that direction."
                : lets >= 0.5 ? "That is off to the side for this beach, so only part of it gets in."
                : "The coast shelters this beach from that direction, so little of it gets in."
        } else if Geo.angDiff(h.swellDir, info.swellFrom) > 100 {
            swell = "Those waves are travelling away from this beach: nothing arrives."
        } else if out == 0 {
            swell = "That is inside the directions this beach works on (\(Geo.compass(info.good.start)) round to \(Geo.compass(info.good.end)))."
        } else if out < 60 {
            swell = "That is a bit off to the side for this beach, so only part of it gets in."
        } else {
            swell = "It runs past this beach instead of into it."
        }

        let reaches: Fact.Verdict
        if let blocked = info.blocked, blocked.contains(h.swellDir) { reaches = .bad }
        else if info.reachTable != nil { reaches = lets >= 0.85 ? .good : lets >= 0.5 ? .fair : .bad }
        else if Geo.angDiff(h.swellDir, info.swellFrom) > 100 { reaches = .bad }
        else { reaches = out == 0 ? .good : out < 60 ? .fair : .bad }

        var facts = [
            Fact(tone: .wind(h.kind), label: "Wind",
                 text: "\(h.wind) kn from the \(Geo.compass(h.windDir)), \(h.kind.word), gusts \(h.gust) kn.",
                 note: windWords[h.kind] ?? "", verdict: h.kind == .onshore ? .bad : h.kind == .cross ? .fair : .good),
            Fact(tone: .swell, label: "Swell",
                 text: "\(Num.one(h.height)) m at sea, \(Num.int(h.period)) s apart, from the \(Geo.compass(h.swellDir)): about \(Num.one(h.surf)) m at the beach.",
                 note: swell, verdict: reaches),
            Fact(tone: .energy, label: "Energy",
                 text: "\(Num.int(h.energy)) kW per metre of wave: \(DaySummary.pushWord(h.energy)).", note: "",
                 verdict: h.energy < 2 ? .bad : h.energy < 6 ? .fair : .good),
        ]
        if let sea = h.sea {
            var numbers: [String: Double] = ["water": sea, "wind": Double(h.wind)]
            if let air = h.air { numbers["air"] = air }
            facts.append(Fact(tone: .water, label: "Water",
                              text: "\(Num.int(sea)) °C, roughly \(DaySummary.suitWords(numbers, suit)).", note: ""))
        }
        if info.tidal, let tide = h.tide {
            let turn = h.rising.map { $0 ? " and rising" : " and falling" } ?? ""
            facts.append(Fact(tone: .tide, label: "Tide", text: "\(tide > 0 ? "+" : "")\(Num.one(tide)) m\(turn).", note: ""))
        }
        facts.append(core.isDay
            ? Fact(tone: .score(core.score), label: "Score", text: "\(Num.short(core.score)) out of 10 for this hour.", note: "")
            : Fact(tone: .noScore, label: "Score", text: "No score after dark.", note: ""))
        return facts
    }

    private static func ski(_ info: SkiInfo, _ h: SkiHour, _ core: HourCore) -> [Fact] {
        let level = SkiWindLevel(kmh: h.wind)
        let snowing = DaySummary.snowRate(h, core) >= 0.3
        let ground = h.depth.map { ", about \($0) cm on the ground" } ?? ""
        let sky: String
        if let cloud = h.cloud {
            sky = "\(cloud < 30 ? "Clear" : cloud < 70 ? "Sun and cloud" : "Grey") (\(cloud)% cloud)."
        } else {
            sky = h.kind.word.prefix(1).uppercased() + h.kind.word.dropFirst() + "."
        }
        let seeing = h.visibility.map { $0 < 1 ? "Fog: flat light." : $0 < 5 ? "Poor visibility." : "" } ?? ""
        let lifts = h.gust >= 90 ? "Most lifts stop in gusts like these."
            : h.gust >= 70 ? "The top lifts usually stop in gusts like these."
            : h.wind >= 30 ? "Cold on the chairlifts." : "No trouble for the lifts."

        var facts = [
            Fact(tone: .snow, label: "Snow",
                 text: (h.fresh >= 1 ? "\(h.fresh) cm new in 24 hours" : "Nothing new in 24 hours") + ground + "."
                    + (snowing ? " Snowing." : ""),
                 note: "", verdict: h.fresh >= 5 ? .good : h.fresh >= 1 ? .fair : .plain),
            Fact(tone: .sky, label: "Sky", text: sky, note: seeing,
                 verdict: !seeing.isEmpty ? .bad : h.cloud.map { $0 < 30 ? .good : $0 < 70 ? .fair : .bad } ?? .plain),
            Fact(tone: .skiWind(level), label: "Wind",
                 text: "\(h.wind) km/h from the \(Geo.compass(h.windDir)), gusts \(h.gust) km/h.", note: lifts,
                 verdict: h.gust >= 70 || level == .strong ? .bad : level == .breezy ? .fair : .good),
            Fact(tone: .cold, label: "Cold",
                 text: "\(Num.minus(h.temp)) °C at \(info.elevation) m, feels like \(Num.minus(h.feels)) °C.", note: "",
                 verdict: h.feels <= -18 ? .bad : h.feels <= -10 ? .fair : .good),
        ]
        if let level = h.freezing {
            let where_ = level > info.top ? "above the whole ski area: whatever falls is rain"
                : level - 300 > info.base
                    ? "inside the ski area: rain low down, snow above about \(Num.int(Double(level - 300) / 100) * 100) m"
                    : "below the lifts: snow all the way down"
            facts.append(Fact(tone: .freezing, label: "0 °C", text: "At \(level) m, \(where_).", note: "",
                              verdict: level > info.top ? .bad : level - 300 > info.base ? .fair : .good))
        }
        facts.append(core.isDay
            ? Fact(tone: .score(core.score), label: "Score", text: "\(Num.short(core.score)) out of 10 for this hour.", note: "")
            : Fact(tone: .noScore, label: "Score", text: "Lifts closed: no score.", note: ""))
        return facts
    }
}

import Foundation

/// How one hour came by its score, step by step: `score_hour()` and `score_ski()` of `surfwindows.py`,
/// retold. The score itself is still the bot's; this only shows the sum behind it, from the tables the data
/// files carry. Change it together with those two.
struct ScoreStory: Sendable, Equatable {
    struct Step: Sendable, Equatable, Identifiable {
        /// "Waves at the beach"
        let name: String
        /// "0.9 m"
        let value: String
        /// What it adds or takes; nil for a ceiling.
        let points: Double?
        /// A ceiling: a rule that stops the score here, whatever else is good.
        let cap: Double?
        /// For a ceiling: the sum it brought down.
        let from: Double?
        /// One line on why.
        let why: String

        var id: String { name }
    }

    let steps: [Step]
    /// The sum of the steps under their ceilings, 0 to 10.
    let total: Double
    /// The score the forecast gave. When the retelling comes out differently (numbers in the data file are
    /// rounded), this is the one that counts.
    let score: Double

    /// Whether the steps come to the forecast's score. Half a tenth is rounding: the mountain's wind table
    /// counts in quarters, and 5.25 is as much 5.2 as 5.3.
    var agrees: Bool { abs(total - score) < 0.051 }

    /// The sum as it is built up.
    private struct Sum {
        var steps: [Step] = []
        var total = 0.0
        /// Readings to take a hair to the other side of the limit they sit on (see `settled`).
        var lean: Set<String> = []
        /// The readings that sit on a limit.
        var edges: [String] = []

        /// A number of the data file as the score should take it, and whether to say "just under" before it. The file
        /// rounds: 2 cm of new snow may have been 1.6, which the forecast scored as "under 2". A reading that
        /// equals a limit is noted, and taken a hair under it when its name leans.
        mutating func read(_ name: String, _ x: Double, under limits: [Double]) -> (x: Double, leans: Bool) {
            guard limits.contains(where: { abs($0 - x) < 1e-6 }) else { return (x, false) }
            edges.append(name)
            return lean.contains(name) ? (x - 1e-4, true) : (x, false)
        }

        mutating func add(_ name: String, _ value: String, _ points: Double, _ why: String) {
            steps.append(Step(name: name, value: value, points: points, cap: nil, from: nil, why: why))
            total += points
        }

        /// Home water or the home mountain (`_home()` of `surfwindows.py`): help for a modest hour. One that
        /// comes to `limit` by itself gets nothing and is told so; a lifted one stops at `limit`.
        mutating func home(_ name: String, _ bias: Double, upTo limit: Double?, why: String) {
            guard bias != 0 else { return }
            guard bias > 0, let limit else { return add(name, "", bias, why) }
            if total >= limit {
                add(name, "", 0, tr("A good hour by itself: the points this place gets on a modest day (+\(Num.short(bias))) are left out."))
            } else {
                let given = min(bias, limit - total)
                add(name, "", given, given < bias ? why + " " + tr("They lift a score as far as \(Num.short(limit)), where the calendar starts.") : why)
            }
        }

        /// A rule that stops the score at `cap`. One the sum is already under changes nothing, and is left
        /// out: a line reading "2 at most" under a sum of 1 only raised questions.
        mutating func ceiling(_ cap: Double, _ name: String, _ why: String) {
            guard total > cap else { return }
            steps.append(Step(name: name, value: "", points: nil, cap: cap, from: min(10, total), why: why))
            total = cap
        }

        func story(score: Double) -> ScoreStory {
            ScoreStory(steps: steps, total: (max(0, min(10, total)) * 100).rounded() / 100, score: score)
        }
    }

    /// The limits of a step table.
    private static func limits(_ table: [[Double?]]) -> [Double] {
        table.compactMap { $0.first ?? nil }
    }

    /// Numbers in the data file are rounded and the forecast scored the finer ones, so a reading that sits
    /// exactly on a limit may have lain a hair under it. When the plain retelling does not come to the
    /// forecast's score, the readings on a limit are taken that way, the fewest that make the sum come out:
    /// the steps on screen then add up to the score beside them. Where nothing does, the plain one stands
    /// (and the sheet says the forecast worked with finer numbers).
    private static func settled(_ tell: (Set<String>) -> (story: ScoreStory, edges: [String])) -> ScoreStory {
        let plain = tell([])
        guard !plain.story.agrees, !plain.edges.isEmpty, plain.edges.count <= 6 else { return plain.story }
        let edges = plain.edges
        let sets = (1..<(1 << edges.count)).map { mask in Set(edges.indices.filter { mask & (1 << $0) != 0 }.map { edges[$0] }) }
        for lean in sets.sorted(by: { $0.count < $1.count }) {
            let told = tell(lean).story
            if told.agrees { return told }
        }
        return plain.story
    }

    /// To one decimal the way Python's `round(x, 1)` does it (a half goes to the even tenth), which is how the
    /// forecast rounds the tide's points.
    private static func tenth(_ x: Double) -> Double {
        Double(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), x)) ?? x
    }

    /// The tide in words.
    enum Tide {
        /// Where an hour stands: "low water, rising". At the turn itself the water runs neither way worth naming.
        static func stands(_ level: Double, rising: Bool) -> String {
            if level <= 0.05 { return tr("low water") }
            if level >= 0.95 { return tr("high water") }
            if level < 0.25 { return rising ? tr("low water, rising") : tr("low water, falling") }
            if level > 0.75 { return rising ? tr("high water, rising") : tr("high water, falling") }
            return rising ? tr("mid tide, rising") : tr("mid tide, falling")
        }

        /// What a spot likes, by the name of its band in the data file.
        static func likes(_ pref: String) -> String {
            switch pref {
            case "low": tr("This spot works best around low water.")
            case "low-mid": tr("This spot works best from low to mid tide.")
            case "mid": tr("This spot works best around mid tide.")
            case "mid-high": tr("This spot works best from mid to high tide.")
            case "high": tr("This spot works best around high water.")
            default: tr("This spot works best at a tide of its own.")
            }
        }

        /// An hour away from it.
        static func outside(_ pref: String) -> String {
            switch pref {
            case "low": tr("Outside the tide this spot likes: around low water.")
            case "low-mid": tr("Outside the tide this spot likes: low to mid.")
            case "mid": tr("Outside the tide this spot likes: around mid tide.")
            case "mid-high": tr("Outside the tide this spot likes: mid to high.")
            case "high": tr("Outside the tide this spot likes: around high water.")
            default: tr("Outside the tide this spot likes.")
            }
        }
    }

    /// The points of the step `x` falls in, and the limit that step ends at (nil for the last one).
    private static func step(_ table: [[Double?]], _ x: Double) -> (points: Double, next: Double?, index: Int) {
        for (index, row) in table.enumerated() where row.count == 2 {
            if let limit = row[0] { if x < limit { return (row[1] ?? 0, limit, index) } } else { return (row[1] ?? 0, nil, index) }
        }
        return (0, nil, max(0, table.count - 1))
    }

    // MARK: surf

    /// Nil when the data file has no tables to tell it from, or the hour has no score.
    static func surf(_ info: SurfInfo, hour h: SurfHour, core: HourCore) -> ScoreStory? {
        let p = info.profile
        guard core.isDay, !p.sizeSteps.isEmpty, !p.periodSteps.isEmpty else { return nil }
        return settled { surf(info, h, score: core.score, lean: $0) }
    }

    private static func surf(_ info: SurfInfo, _ h: SurfHour, score: Double, lean: Set<String>) -> (story: ScoreStory, edges: [String]) {
        let p = info.profile
        var sum = Sum(lean: lean)
        let size = sum.read("size", h.surf, under: limits(p.sizeSteps) + [p.flat, p.chopHeight] + [p.mild, p.tooBig].compactMap { $0 })
        let surf = size.x
        sum.add(tr("Waves at the beach"), size.leans ? tr("just under \(Num.one(h.surf)) m") : "\(Num.one(h.surf)) m", step(p.sizeSteps, surf).points,
                surf < p.flat ? tr("Next to nothing arrives.") : surf < p.bestLow ? tr("Rideable; this coast is at its best from \(Num.one(p.bestLow)) m.") : tr("The size this coast is best at."))
        let between = sum.read("period", h.period, under: limits(p.periodSteps) + [p.chopPeriod])
        let period = between.x
        sum.add(tr("Time between waves"), between.leans ? tr("just under \(Num.int(h.period)) s") : "\(Num.int(h.period)) s", step(p.periodSteps, period).points,
                period < p.chopPeriod ? tr("Close together: wind chop with little push.") : period < p.swellPeriod ? tr("Some room between them.") : tr("Real swell, with push."))

        if let blocked = info.blocked, blocked.contains(h.swellDir) {
            sum.add(tr("Direction"), Geo.compass(h.swellDir), -2, tr("The beach is sheltered from there."))
        } else if info.good.contains(h.swellDir) {
            sum.add(tr("Direction"), Geo.compass(h.swellDir), 1, tr("Straight into the beach's window."))
        } else {
            sum.add(tr("Direction"), Geo.compass(h.swellDir), 0, tr("Off to the side of the beach's window."))
        }

        // the wind with its decimal: the limits are at whole knots, and 7.6 kn is not 8
        let rel = Geo.angDiff(h.windDir, Geo.mod360(info.facing + 180))
        let wind: Double, word: String, blows: (x: Double, leans: Bool)
        if rel <= 45 {
            blows = (h.windExact, false)
            wind = blows.x <= 20 ? 2.5 : 0.5
            word = tr("From the land: it holds the faces up.")
        } else if rel <= 110 {
            blows = sum.read("wind", h.windExact, under: [8, 14])
            let s = blows.x
            wind = s < 8 ? 1.5 : s < 14 ? 0 : -2
            word = s < 8 ? tr("Along the beach, and light.") : s < 14 ? tr("Along the beach: neither here nor there.") : tr("Along the beach, and strong: messy.")
        } else {
            blows = sum.read("wind", h.windExact, under: [6, 12, 18])
            let s = blows.x
            wind = s < 6 ? 1 : s < 12 ? -1 : s < 18 ? -2.5 : -4
            word = s < 6 ? tr("From the sea, but barely there.") : tr("From the sea: it pushes the waves over.")
        }
        sum.add(tr("Wind"), blows.leans ? tr("just under \(h.wind) kn \(Geo.compass(h.windDir))") : "\(h.wind) kn \(Geo.compass(h.windDir))", wind, word)
        // the tide, at a spot that names the one it works at: `tide_points()`. The level in the file is the very
        // number the forecast scored with, so it is taken as it stands
        if let level = h.tideLevel, let rising = h.tideRising, let band = info.tideBand, let table = info.rules?.tide {
            let away = max(band.low - level, level - band.high)
            let likes = Tide.likes(info.tidePref ?? "")
            if away > 0 {
                sum.add(tr("Tide"), Tide.stands(level, rising: rising), tenth(table.outside * min(1.0, away / table.fade)),
                        Tide.outside(info.tidePref ?? ""))
            } else if info.tideFlow == "rising" || info.tideFlow == "falling", rising != (info.tideFlow == "rising") {
                sum.add(tr("Tide"), Tide.stands(level, rising: rising), 0,
                        likes + " " + (rising ? tr("It is at its best with the water going out; this hour it is coming in.")
                                              : tr("It is at its best with the water coming in; this hour it is going out.")))
            } else {
                let flows = info.tideFlow == "rising" ? " " + tr("And the water is coming in, the way it likes.")
                    : info.tideFlow == "falling" ? " " + tr("And the water is going out, the way it likes.") : ""
                sum.add(tr("Tide"), Tide.stands(level, rising: rising), table.inside, likes + flows)
            }
        }

        sum.home(tr("Home water"), info.bias, upTo: info.homeUpTo,
                 why: info.biasWhy.flatMap { $0.isEmpty ? nil : $0 } ?? tr("This coast is rated against what it gets, not against another ocean."))

        if surf < p.flat { sum.ceiling(1, tr("Flat"), tr("Under \(Num.one(p.flat)) m nothing reaches the beach.")) }
        if period < p.chopPeriod, surf < p.chopHeight {
            sum.ceiling(2 + info.bias, tr("Short and small"), tr("Under \(Num.int(p.chopPeriod)) s and under \(Num.one(p.chopHeight)) m the waves have little push at the beach."))
        }
        if info.reachTable == nil, Geo.angDiff(h.swellDir, info.swellFrom) > 100 {
            sum.ceiling(1, tr("Going the other way"), tr("These waves travel away from the beach."))
        }
        if let mild = p.mild, surf < mild { sum.ceiling(5, tr("Mild"), tr("Small surf is a mellow session: fine for a paddle, short of a day to remember.")) }
        if let big = p.tooBig, surf >= big { sum.ceiling(3, tr("Too big"), tr("From \(Num.one(big)) m it is a day to watch from the beach.")) }
        if let rules = info.rules, rules.thunder.contains(h.weather) {
            sum.ceiling(rules.thunderCap, tr("Thunderstorm"), tr("Lightning in the forecast: an hour to watch from the shore."))
        }
        return (sum.story(score: score), sum.edges)
    }

    // MARK: ski

    /// The sky as `sky_of()` reads it. The hour's own kind says it, unless rain, a storm, a thin cover or
    /// powder took its place there: then it is read again from the numbers.
    static func sky(_ h: SkiHour, rules: SkiRules) -> String {
        sky(h, fogBelow: rules.fogBelow)
    }

    /// `fogBelow` is the visibility in metres under which it is fog (`fog_vis`).
    static func sky(_ h: SkiHour, fogBelow: Double) -> String {
        switch h.kind {
        case .clear: return "clear"
        case .partly: return "partly"
        case .overcast: return "overcast"
        case .snow: return "snow"
        case .fog: return "fog"
        case .rain, .storm, .thin, .powder: break
        }
        let snowCodes: Set<Int> = [71, 73, 75, 77, 85, 86]
        if h.snow >= 0.3 || (snowCodes.contains(h.weather) && h.rain < 0.2) { return "snow" }
        if h.weather == 45 || h.weather == 48 || (h.visibility.map { $0 * 1_000 < fogBelow } ?? false) { return "fog" }
        let byCode: [Int: Double] = [0: 0, 1: 20, 2: 50]
        let cloud: Double = h.cloud.map { Double($0) } ?? byCode[h.weather] ?? 90
        return cloud < 30 ? "clear" : cloud < 70 ? "partly" : "overcast"
    }

    /// Nil when the data file has no tables to tell it from, or the lifts are closed at that hour.
    static func ski(_ info: SkiInfo, hour h: SkiHour, core: HourCore) -> ScoreStory? {
        guard core.isDay, let rules = info.rules else { return nil }
        return settled { ski(info, rules, h, score: core.score, lean: $0) }
    }

    private static func ski(_ info: SkiInfo, _ r: SkiRules, _ h: SkiHour, score: Double, lean: Set<String>) -> (story: ScoreStory, edges: [String]) {
        var sum = Sum(lean: lean)

        if let depth = h.depth {
            let base = step(r.base, Double(depth))
            sum.add(tr("Snow on the ground"), "\(depth) cm", base.points,
                    Double(depth) < r.thin ? tr("A thin cover: the made runs carry the day.")
                        : base.next.map { tr("A fair cover; from \(Num.short($0)) cm it counts for more.") } ?? tr("A deep cover, the whole mountain over."))
        } else {
            sum.add(tr("Snow on the ground"), "", 1, tr("The forecast has no depth for this mountain and counts a fair cover."))
        }

        let new = sum.read("new snow", Double(h.fresh), under: limits(r.fresh))
        let fresh = step(r.fresh, new.x)
        sum.add(tr("New snow"), new.leans ? tr("just under \(h.fresh) cm in a day") : tr("\(h.fresh) cm in a day"), fresh.points,
                fresh.index == 0 ? tr("The pistes are as the groomers left them.")
                    : fresh.next.map {
                        new.x >= r.powder ? tr("Powder on top; from \(Num.short($0)) cm it counts for more.")
                            : tr("A fresh layer on top; from \(Num.short($0)) cm it counts for more.")
                    } ?? tr("Deep new snow: a day to remember."))

        let sky = sky(h, rules: r)
        let skyWords: [String: (String, String)] = [
            "clear": (tr("sunny"), tr("You see every bump in the snow.")),
            "partly": (tr("sun and cloud"), tr("Sun and cloud take turns.")),
            "overcast": (tr("grey"), tr("Flat light under a grey sky.")),
            "snow": (tr("snowing"), tr("Snow in the air: soft light, and more on the ground by the hour.")),
            "fog": (tr("fog"), tr("In the cloud: the bumps are hard to read.")),
        ]
        sum.add(tr("Sky"), skyWords[sky]?.0 ?? sky, r.sky[sky] ?? 0, skyWords[sky]?.1 ?? "")

        let blows = sum.read("wind", Double(h.wind), under: limits(r.wind))
        let wind = step(r.wind, blows.x)
        sum.add(tr("Wind"), blows.leans ? tr("just under \(h.wind) km/h") : "\(h.wind) km/h", wind.points,
                wind.index == 0 ? tr("Calm on the lifts.")
                    : wind.points > 0 ? tr("A breeze on the chairs.")
                    : wind.next == nil ? tr("Strong: cold on the chairs, and the snow blows off the pistes.")
                    : tr("Windy on the ridges and on the chairs."))

        // the cold, as `score_ski()` has it: these limits are in the code there, not in a table
        let air = sum.read("temperature", h.temp, under: [-12, -2, 3, 8]), t = air.x
        let feels = sum.read("feels", Double(h.feels), under: [-25])
        let cold: (Double, String)
        if feels.x < -25 {
            cold = (-1.5, tr("Bitter on the lift: it feels like \(Num.minus(h.feels)) °C."))
        } else if t >= -12, t < -2 {
            cold = (1, tr("Cold enough to keep the snow dry."))
        } else if t >= -2, t < 3 {
            cold = (0.5, tr("Around freezing: the snow is soft."))
        } else if t >= 8 {
            cold = (-1, tr("Warm: the snow turns to slush."))
        } else {
            cold = (0, t < -12 ? tr("Very cold: the snow stays dry, and so should you.") : tr("Mild: the snow gets heavy as the day goes on."))
        }
        sum.add(tr("Temperature"), air.leans ? tr("just under \(Num.minus(h.temp)) °C") : "\(Num.minus(h.temp)) °C", cold.0, cold.1)

        sum.home(tr("Home mountain"), info.bias, upTo: info.homeUpTo,
                 why: info.biasWhy.flatMap { $0.isEmpty ? nil : $0 } ?? tr("This mountain is rated against what it gets, not against the high Alps."))

        if let depth = h.depth, Double(depth) < r.thin {
            sum.ceiling(3.5, tr("Thin cover"), tr("Under \(Num.short(r.thin)) cm of snow the mountain is down to its made runs."))
        }
        let rain = sum.read("rain", h.rain, under: [0.2, 1]).x
        if rain >= 1 {
            sum.ceiling(1.5, tr("Rain"), tr("Rain on the snow (\(Num.one(h.rain)) mm in the hour): wet through, and the snow turns heavy."))
        } else if rain >= 0.2 {
            sum.ceiling(3, tr("Some rain"), tr("A little rain on the snow (\(Num.one(h.rain)) mm in the hour)."))
        }
        let gust = sum.read("gusts", Double(h.gust), under: [r.gustHold, r.gustStop]).x
        if gust >= r.gustStop {
            sum.ceiling(1, tr("Storm"), tr("In gusts of \(h.gust) km/h most lifts stand still."))
        } else if gust >= r.gustHold {
            sum.ceiling(3, tr("Gusts"), tr("In gusts of \(h.gust) km/h the upper lifts usually wait."))
        }
        if r.thunder.contains(h.weather) {
            sum.ceiling(r.thunderCap, tr("Thunderstorm"), tr("Lightning in the forecast: the lifts stop, and the hut is the place to be."))
        }
        return (sum.story(score: score), sum.edges)
    }
}

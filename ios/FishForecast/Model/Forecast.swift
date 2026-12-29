import Foundation

/// The two sides of the app. Each has its own data file, favourites and colours.
enum World: String, CaseIterable, Sendable, Codable, Hashable {
    case surf, ski

    /// The words the page uses for a place on each side.
    var one: String { self == .ski ? tr("resort") : tr("spot") }
    var many: String { self == .ski ? tr("resorts") : tr("spots") }
    var mine: String { self == .ski ? tr("My resorts") : tr("My spots") }
    var verb: String { self == .ski ? tr("ride") : tr("surf") }
}

/// A place by name: what navigation and favourites pass around.
struct PlaceRef: Hashable, Sendable, Codable {
    let world: World
    let id: String
}

/// What a tap on a list row opens: the place, and the day the row was about when the list
/// was ranked for today or for the weekend.
struct PlaceLink: Hashable, Sendable {
    let ref: PlaceRef
    var day: Int?

    init(_ ref: PlaceRef, day: Int? = nil) {
        self.ref = ref
        self.day = day
    }
}

/// A run of good hours, as the bot found it. These are what the calendar feeds contain.
struct ForecastWindow: Sendable, Hashable {
    let start: Date
    let end: Date
    let best: Double
    let cond: String
    let conf: String

    func contains(_ time: Date) -> Bool { time >= start && time < end }
}

/// What every forecast hour has, surf or ski.
struct HourCore: Sendable {
    let time: Date
    /// Where this hour's stretch ends: the far-out days carry one hour per three.
    let end: Date
    let score: Double
    /// Daylight for surf, lift hours for ski: the hours that get a score.
    let isDay: Bool
    /// 0...23 at the place.
    let localHour: Int

    var span: TimeInterval { end.timeIntervalSince(time) }
}

/// One local day of a place's forecast. Only days with scored hours exist.
struct ForecastDay: Sendable, Identifiable, Hashable {
    /// Days since 1970 at the place.
    let id: Int
    /// Every hour of the day, as indices into the place's hours.
    let all: Range<Int>
    /// The daylight or lift hours among them.
    let light: [Int]
}

enum WindKind: String, Sendable {
    case offshore, onshore, cross, glassy

    init(code: UInt8) {
        switch code {
        case UInt8(ascii: "o"): self = .offshore
        case UInt8(ascii: "n"): self = .onshore
        case UInt8(ascii: "g"): self = .glassy
        default: self = .cross
        }
    }

    /// The word used next to a number: "11 kn onshore".
    var word: String {
        switch self {
        case .offshore: key("offshore")
        case .onshore: key("onshore")
        case .cross: key("cross-shore")
        case .glassy: key("calm")
        }
    }
}

struct SurfHour: Sendable {
    /// What breaks at the beach, in metres: the wave trains after the coast, the exposure and the period.
    let surf: Double
    /// Wave height at sea in metres: the median of the wave models, with their lowest and highest.
    let height: Double
    let low: Double
    let high: Double
    /// Peak period in seconds.
    let period: Double
    /// Where the swell comes from.
    let swellDir: Double
    /// Wind in knots, rounded for display; `windExact` keeps the decimal.
    let wind: Int
    let windExact: Double
    let gust: Int
    /// Where the wind comes from.
    let windDir: Double
    let kind: WindKind
    /// WMO weather code, −1 when unknown.
    let weather: Int
    let air: Double?
    let tide: Double?
    let rising: Bool?
    let sea: Double?
    /// Where the hour stands in the tide, as the score takes it (`tl`, `tf` of `data.js`): 0 is low water, 1 high
    /// water, and whether the water is coming in. Nil where the tide plays no part: a sea that hardly moves, the
    /// ends of the forecast, a data file from before the tide counted.
    var tideLevel: Double? = nil
    var tideRising: Bool? = nil

    /// Wave power in kW per metre of wave crest: height squared times period.
    var energy: Double { 0.5 * height * height * period }
}

/// The thresholds of one kind of coast, from `PROFILES` in `surfwindows.py`.
struct SurfProfile: Sendable, Hashable {
    var flat: Double = 0.5
    var mild: Double? = 0.7
    var bestLow: Double = 1.5
    var bestHigh: Double = 2.5
    var tooBig: Double?
    var chopPeriod: Double = 6
    var chopHeight: Double = 1.2
    var swellPeriod: Double = 8
    /// The period the sizes are written for: 8 s on a wind-swell coast, 12 s on an ocean coast.
    /// Missing in a data file from before sizes were measured at the beach.
    var referencePeriod: Double?
    /// The steps the score is built from (`PROFILES` in `surfwindows.py`): rows of a limit and its points.
    var sizeSteps: [[Double?]] = []
    var periodSteps: [[Double?]] = []
}

struct SurfInfo: Sendable {
    let facing: Double
    /// The bearing the swell has to come from.
    let swellFrom: Double
    let good: Arc
    let blocked: Arc?
    /// How much of a swell gets in from every 10 degrees of the compass, worked out from the shape of the
    /// coast (`tools/coast.py`). Absent for a spot whose swell window was set by hand.
    let reachTable: [Double]?
    let profile: SurfProfile
    let exposure: Double
    /// Whether the sea level moves enough to be worth showing.
    let tidal: Bool
    /// Whether the data carries the range between the wave models.
    let hasBand: Bool
    let hours: [SurfHour]
    /// Home water (`bias` in `config.json`): points every score here got for the coast it is, and why.
    var bias: Double = 0
    /// Why, in every language the data file has it in.
    var biasWords: [String: String] = [:]
    var biasWhy: String? { biasWords[Lang.code] ?? biasWords["en"] ?? biasWords.values.first }
    /// The score those points lift up to and no further (`HOME_UP_TO`): an hour that gets there by itself gets
    /// none. Nil in a data file from before that rule, where they were added to every score.
    var homeUpTo: Double?
    /// The tide this spot works at, when it names one (`tide_pref`: a band of `SurfRules.Tide.bands`), and the way
    /// the water has to run as well (`tide_flow`: "rising" or "falling").
    var tidePref: String? = nil
    var tideFlow: String? = nil
    /// What gets in by period as well as direction, over the real sea floor (`rts`); nil for a spot that goes by its
    /// coastline or by its own swell window.
    var reachByPeriod: ReachTables? = nil
    /// Days ahead from which this coast's forecast is only an early look (`sure`); nil where a week is worth planning by.
    var sureDays: Int? = nil
    /// The last measurement of a buoy off this coast, where there is one near.
    var buoy: Buoy? = nil
    /// The rules that are not about the waves; nil in a data file from before they existed.
    var rules: SurfRules? = nil

    /// The stretch of the tide this spot likes, from 0 (low water) to 1 (high water), when it names one the
    /// data file knows.
    var tideBand: (low: Double, high: Double)? {
        guard let pref = tidePref, let band = rules?.tide?.bands[pref], band.count == 2 else { return nil }
        return (band[0], band[1])
    }

    /// Share of a swell that gets in, by the direction it comes from and, where the sea floor is known, its period:
    /// `reach()` of the page, `swell_reach()` of `surfwindows.py`.
    func reach(_ direction: Double, period: Double? = nil) -> Double {
        if let period, period > 0, let tables = reachByPeriod { return tables.share(direction, period: period) }
        guard let table = reachTable, !table.isEmpty else { return good.reach(direction) }
        return Self.read(table, direction)
    }

    /// A table of shares for evenly spread directions, read between its entries.
    static func read(_ table: [Double], _ direction: Double) -> Double {
        let n = table.count
        let position = Geo.mod360(direction) / (360 / Double(n))
        let i = Int(position.rounded(.down)), part = position - Double(i)
        return table[i % n] * (1 - part) + table[(i + 1) % n] * part
    }

    /// The size one wave train makes at the beach: `surf_of()` for a sea that is a single train.
    /// Used for a spot that came without sizes, as in a data file from before they existed.
    func surf(height: Double, direction: Double, period: Double) -> Double {
        let factor = profile.referencePeriod.map { (period / $0).squareRoot() } ?? 1
        return Num.round(height * exposure * reach(direction, period: period) * factor * 100) / 100
    }
}

/// What gets in at a spot over its real sea floor (`rts` in `data.js`, `reach_by_period()` in `surfwindows.py`):
/// for each of a few periods a row of shares by direction, in hundredths.
struct ReachTables: Sendable, Equatable {
    let periods: [Double]
    let rows: [[Double]]

    /// Nil for tables that do not belong together.
    init?(periods: [Double], rows: [[Double]]) {
        guard periods.count > 1, periods.count == rows.count, rows.allSatisfy({ !$0.isEmpty }), periods == periods.sorted() else { return nil }
        self.periods = periods
        self.rows = rows
    }

    func share(_ direction: Double, period: Double) -> Double {
        let t = min(max(period, periods[0]), periods[periods.count - 1])
        let k = min(periods.count - 2, periods.lastIndex { $0 <= t } ?? 0)
        let low = SurfInfo.read(rows[k], direction) / 100, high = SurfInfo.read(rows[k + 1], direction) / 100
        return low + (high - low) * (t - periods[k]) / (periods[k + 1] - periods[k])
    }
}

/// What a buoy off the coast measured last (`buoy` in `data.js`, from Rijkswaterstaat).
struct Buoy: Sendable, Equatable {
    let kilometres: Int
    /// Metres, and seconds when it gives a period.
    let height: Double
    let period: Double?
    let time: Date
}

/// The rules of the surf score that are not about the waves: `rules` in `data.js` (`THUNDER`, `THUNDER_CAP` and
/// `TIDE` in `surfwindows.py`).
struct SurfRules: Sendable, Equatable {
    /// The weather codes of a thunderstorm, and the score such an hour stops at.
    var thunder: Set<Int> = []
    var thunderCap = 2.0
    var tide: Tide?

    struct Tide: Sendable, Equatable {
        /// By name ("low", "low-mid", …): from which share of the tide to which a spot of that kind works.
        var bands: [String: [Double]]
        /// Points for an hour inside the band, and for one `fade` or more outside it (nearer, that share of them).
        var inside = 0.5
        var outside = -1.5
        var fade = 0.35
    }
}

enum SkiKind: String, Sendable {
    case rain, storm, thin, powder, snow, fog, clear, partly, overcast

    init(code: UInt8) {
        switch code {
        case UInt8(ascii: "r"): self = .rain
        case UInt8(ascii: "w"): self = .storm
        case UInt8(ascii: "t"): self = .thin
        case UInt8(ascii: "p"): self = .powder
        case UInt8(ascii: "s"): self = .snow
        case UInt8(ascii: "f"): self = .fog
        case UInt8(ascii: "c"): self = .clear
        case UInt8(ascii: "h"): self = .partly
        default: self = .overcast
        }
    }

    var word: String {
        switch self {
        case .clear: key("sunny")
        case .partly: key("sun and cloud")
        case .overcast: key("grey")
        case .snow: key("snowing")
        case .fog: key("fog")
        case .powder: key("powder")
        case .storm: key("storm")
        case .rain: key("rain")
        case .thin: key("thin snow")
        }
    }
}

struct SkiHour: Sendable {
    let kind: SkiKind
    /// Snow in cm and rain in mm that fall in this stretch.
    let snow: Double
    let rain: Double
    /// Snow of the last 24 hours, in cm.
    let fresh: Int
    let depth: Int?
    let temp: Double
    let feels: Int
    /// Wind and gusts in km/h.
    let wind: Int
    let gust: Int
    let windDir: Double
    let weather: Int
    let cloud: Int?
    /// Visibility in km.
    let visibility: Double?
    /// Height of the 0 °C line in metres.
    let freezing: Int?
}

struct SkiInfo: Sendable {
    let base: Int
    let top: Int
    /// The height the weather is for: two thirds of the way up the lifts.
    let elevation: Int
    let hours: [SkiHour]
    /// Home mountain (`ski_bias` in `config.json`): points every score here got for the range it is, and why.
    var bias: Double = 0
    /// Why, in every language the data file has it in.
    var biasWords: [String: String] = [:]
    var biasWhy: String? { biasWords[Lang.code] ?? biasWords["en"] ?? biasWords.values.first }
    /// The score those points lift up to and no further (`HOME_UP_TO`): an hour that gets there by itself gets
    /// none. Nil in a data file from before that rule, where they were added to every score.
    var homeUpTo: Double?
    /// The tables the scores were made with; nil when the data file came without them.
    var rules: SkiRules?
    /// The official avalanche bulletin of the resort's region, where there is one.
    var avalanche: URL? = nil
}

/// The tables of the ski score: `SKI` in `surfwindows.py`, `rules` in `ski.js`. Steps are "up to this much,
/// these points", the last without a limit.
struct SkiRules: Sendable, Equatable {
    /// Snow on the ground in cm, new snow of the last day in cm, mean wind in km/h.
    var base: [[Double?]]
    var fresh: [[Double?]]
    var wind: [[Double?]]
    /// Points by sky: clear, partly, overcast, snow, fog.
    var sky: [String: Double]
    /// Centimetres on the ground below which the mountain counts as all but bare.
    var thin = 10.0
    /// Centimetres of new snow that make a powder day.
    var powder = 10.0
    /// Gusts in km/h at which the upper lifts usually stop, and at which most do.
    var gustHold = 70.0
    var gustStop = 90.0
    /// Visibility in metres below which it is fog.
    var fogBelow = 1_000.0
    /// The weather codes of a thunderstorm, and the score such an hour stops at. Empty in a data file from
    /// before lightning counted.
    var thunder: Set<Int> = []
    var thunderCap = 2.0
}

/// A surf spot or a ski resort with its forecast. Immutable: a refresh builds new ones.
final class Place: Identifiable, Sendable {
    enum Kind: Sendable {
        case surf(SurfInfo)
        case ski(SkiInfo)
    }

    let world: World
    let id: String
    let name: String
    let country: String
    let countryName: String
    let region: String
    let clock: PlaceClock
    let latitude: Double?
    let longitude: Double?
    let notes: String?
    /// The camera's own page.
    let webcam: URL?
    /// A player its owner offers for embedding, when there is one.
    let cam: URL?
    let hours: [HourCore]
    let windows: [ForecastWindow]
    let days: [ForecastDay]
    /// Name, region and country, folded for searching.
    let searchKey: String
    let kind: Kind

    init(world: World, id: String, name: String, country: String, countryName: String, region: String,
         clock: PlaceClock, latitude: Double?, longitude: Double?, notes: String?, webcam: URL?, cam: URL? = nil,
         hours: [HourCore], windows: [ForecastWindow], kind: Kind) {
        self.world = world
        self.id = id
        self.name = name
        self.country = country
        self.countryName = countryName
        self.region = region
        self.clock = clock
        self.latitude = latitude
        self.longitude = longitude
        self.notes = notes
        self.webcam = webcam
        self.cam = cam
        self.hours = hours
        self.windows = windows
        self.days = Place.days(of: hours, clock: clock)
        self.searchKey = Place.fold("\(name) \(region) \(countryName)")
        self.kind = kind
    }

    var ref: PlaceRef { PlaceRef(world: world, id: id) }

    var surf: SurfInfo? {
        if case .surf(let info) = kind { info } else { nil }
    }

    var ski: SkiInfo? {
        if case .ski(let info) = kind { info } else { nil }
    }

    func inWindow(_ time: Date) -> Bool {
        windows.contains { $0.contains(time) }
    }

    func window(on day: ForecastDay) -> ForecastWindow? {
        windows.first { w in day.light.contains { w.contains(hours[$0].time) } }
    }

    /// The window to go for among these hours (on today the ones still ahead): the best one, the earlier of two
    /// alike, and of one that has begun what is left of it. `winOf()` of the page.
    func window(among hrs: [Int]) -> ForecastWindow? {
        let left = windows.compactMap { w -> ForecastWindow? in
            let own = hrs.filter { w.contains(hours[$0].time) }
            guard let first = own.first, let best = own.map({ hours[$0].score }).max() else { return nil }
            return ForecastWindow(start: max(w.start, hours[first].time), end: w.end, best: best, cond: w.cond, conf: w.conf)
        }
        return left.firstMax { $0.best }
    }

    func day(_ id: Int) -> ForecastDay? {
        days.first { $0.id == id }
    }

    func day(containing index: Int) -> ForecastDay? {
        days.first { $0.all.contains(index) }
    }

    /// The first day that still has scored hours ahead, else the first day.
    func currentDay(now: Date) -> ForecastDay? {
        days.first { day in day.light.contains { hours[$0].time.addingTimeInterval(3_600) > now } } ?? days.first
    }

    /// The best scored hour of a day.
    func bestHour(of day: ForecastDay) -> Int {
        day.light.firstMax { hours[$0].score } ?? day.all.lowerBound
    }

    /// The hour a day shows before one is picked: now on today, otherwise the day's best hour.
    func defaultHour(of day: ForecastDay, now: Date) -> Int {
        if day.id == clock.dayNumber(now), let ahead = day.all.first(where: { hours[$0].end > now }) {
            return ahead
        }
        return bestHour(of: day)
    }

    /// Lowercase and without accents, the way the page's search reads names.
    static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
    }

    private static func days(of hours: [HourCore], clock: PlaceClock) -> [ForecastDay] {
        var out: [ForecastDay] = []
        var start = 0
        var current: Int?
        var light: [Int] = []
        func close(_ end: Int) {
            if let day = current, !light.isEmpty {
                out.append(ForecastDay(id: day, all: start..<end, light: light))
            }
        }
        for (i, hour) in hours.enumerated() {
            let day = clock.dayNumber(hour.time)
            if day != current {
                close(i)
                current = day
                start = i
                light = []
            }
            if hour.isDay { light.append(i) }
        }
        close(hours.count)
        return out
    }
}

/// One data file: `docs/data.js` or `docs/ski.js`, decoded.
struct Dataset: Sendable {
    let world: World
    let generated: Date
    let minScore: Double
    let forecastDays: Int
    let minWindowHours: Int
    let pastDays: Int
    /// The owner's own spots: favourites start out as these.
    let defaults: [String]
    let feedBase: String
    /// The scores a calendar can start from: the first is every window, the others have their own stricter feeds.
    let calendarScores: [Double]
    /// Country codes in the order of the data, with their names.
    let countries: [Country]
    let places: [Place]
    let byID: [String: Place]
    /// When the events of the calendar feeds ring, on their day by the place's clock ("06:00"); nil when they
    /// carry no reminder, and in a data file from before they did.
    var calendarAlarm: String? = nil

    struct Country: Sendable, Hashable, Identifiable {
        let code: String
        let name: String
        let count: Int
        var id: String { code }
    }

    /// The place's calendar feed on the site. `docs/cal/<id>.ics` holds every window;
    /// `docs/cal/<score>/<id>.ics` only the stretches from that score up.
    func feedURL(for place: Place, from score: Double? = nil) -> URL? {
        let lowest = calendarScores.first ?? minScore
        let folder = score.map { $0 > lowest ? "\(Num.short($0))/" : "" } ?? ""
        return URL(string: feedBase + "cal/" + folder + place.id + ".ics")
    }
}

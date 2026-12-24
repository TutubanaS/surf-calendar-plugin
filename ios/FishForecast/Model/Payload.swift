import Foundation

/// Reads the bot's data files. They are scripts (`window.SURF={…};`) so the page also works
/// from disk; the app takes the JSON between the first `{` and the last `}`.
///
/// The fields are the ones `to_data()` and `to_ski_data()` in `surfwindows.py` write.
/// When those change, change this file with them.
enum Payload {
    enum Failure: Error, LocalizedError {
        case notAScript
        case empty

        var errorDescription: String? {
            switch self {
            case .notAScript: "The forecast file is not in the expected format."
            case .empty: "The forecast file has no places in it."
            }
        }
    }

    static func decode(_ world: World, script: Data) throws -> Dataset {
        guard let open = script.firstIndex(of: UInt8(ascii: "{")),
              let close = script.lastIndex(of: UInt8(ascii: "}")), open < close else {
            throw Failure.notAScript
        }
        let json = script[open...close]
        let dataset = switch world {
        case .surf: try JSONDecoder().decode(SurfFile.self, from: json).dataset()
        case .ski: try JSONDecoder().decode(SkiFile.self, from: json).dataset()
        }
        guard !dataset.places.isEmpty else { throw Failure.empty }
        return dataset
    }

    // MARK: shared pieces

    struct Win: Decodable {
        let s: Double
        let e: Double
        let best: Double
        let cond: String?
        let conf: String?

        var window: ForecastWindow {
            ForecastWindow(start: Date(timeIntervalSince1970: s), end: Date(timeIntervalSince1970: e),
                           best: best, cond: cond ?? "", conf: conf ?? "")
        }
    }

    /// The fields both files share at the top.
    struct Header {
        let generated: Double
        let minScore: Double
        let forecastDays: Int
        let minWindowHours: Int
        let pastDays: Int?
        let defaults: [String]?
        let feedBase: String?
        let calScores: [Double]?
        let countries: [String: String]
        var calAlarm: String? = nil
    }

    static func hours(t0: Double, offsets: [Int]?, score: [Double], day: String, clock: PlaceClock) -> [HourCore] {
        let n = score.count
        let flags = Array(day.utf8)
        var times: [Date] = []
        times.reserveCapacity(n)
        for i in 0..<n {
            let offset = offsets.map { $0[i] } ?? i
            times.append(Date(timeIntervalSince1970: t0 + Double(offset) * 3_600))
        }
        return (0..<n).map { i in
            let time = times[i]
            let end = i + 1 < n ? min(times[i + 1], time.addingTimeInterval(3 * 3_600)) : time.addingTimeInterval(3_600)
            return HourCore(time: time, end: end, score: score[i],
                            isDay: flags[i] == UInt8(ascii: "1"), localHour: clock.hour(time))
        }
    }

    static func dataset(_ world: World, header: Header, places: [Place]) -> Dataset {
        var seen: [String: Int] = [:]
        var order: [String] = []
        for place in places {
            if seen[place.country] == nil { order.append(place.country) }
            seen[place.country, default: 0] += 1
        }
        let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Dataset(
            world: world,
            generated: Date(timeIntervalSince1970: header.generated),
            minScore: header.minScore,
            forecastDays: header.forecastDays,
            minWindowHours: header.minWindowHours,
            pastDays: header.pastDays ?? 0,
            defaults: (header.defaults ?? []).filter { byID[$0] != nil },
            feedBase: header.feedBase ?? "",
            calendarScores: (header.calScores ?? []).isEmpty ? [header.minScore] : header.calScores ?? [],
            countries: order.map { Dataset.Country(code: $0, name: header.countries[$0] ?? $0, count: seen[$0] ?? 0) },
            places: places,
            byID: byID,
            calendarAlarm: header.calAlarm.flatMap { $0.isEmpty ? nil : $0 })
    }

    static func arc(_ pair: [Double]?) -> Arc? {
        guard let pair, pair.count == 2 else { return nil }
        return Arc(start: pair[0], end: pair[1])
    }
}

// MARK: - surf

private struct SurfFile: Decodable {
    let generated: Double
    let min_score: Double
    let forecast_days: Int
    let min_window_hours: Int
    let past_days: Int?
    let defaults: [String]?
    let feed_base: String?
    let cal_scores: [Double]?
    let home_up_to: Double?
    let countries: [String: String]
    let profiles: [String: Profile]?
    let rules: Rules?
    let cal_alarm: String?
    let spots: [Spot]

    /// The rules that are not about the waves, as `to_data()` writes them.
    struct Rules: Decodable {
        let thunder: [Int]?
        let thunder_cap: Double?
        let tide: Tide?

        struct Tide: Decodable {
            let bands: [String: [Double]]?
            let inside: Double?
            let outside: Double?
            let fade: Double?
        }

        var rules: SurfRules {
            var out = SurfRules(thunder: Set(thunder ?? []))
            if let thunder_cap { out.thunderCap = thunder_cap }
            if let tide, let bands = tide.bands?.filter({ $0.value.count == 2 }), !bands.isEmpty {
                var table = SurfRules.Tide(bands: bands)
                if let inside = tide.inside { table.inside = inside }
                if let outside = tide.outside { table.outside = outside }
                if let fade = tide.fade, fade > 0 { table.fade = fade }
                out.tide = table
            }
            return out
        }
    }

    struct Profile: Decodable {
        let flat: Double
        let mild: Double?
        let best: [Double]
        let too_big: Double?
        let chop_t: Double
        let chop_h: Double
        let swell_t: Double
        let ref_t: Double?
        /// The steps of the score: up to which size or period, how many points. The last has no limit.
        let size: [[Double?]]?
        let period: [[Double?]]?

        var profile: SurfProfile {
            SurfProfile(flat: flat, mild: mild, bestLow: best.first ?? 1.5, bestHigh: best.last ?? 2.5,
                        tooBig: too_big, chopPeriod: chop_t, chopHeight: chop_h, swellPeriod: swell_t, referencePeriod: ref_t,
                        sizeSteps: size ?? [], periodSteps: period ?? [])
        }
    }

    struct Spot: Decodable {
        let id: String
        let name: String
        let country: String?
        let region: String?
        let tz: String?
        let facing: Double
        let from: Double?
        let lat: Double?
        let lon: Double?
        let good: [Double]?
        let blocked: [Double]?
        let rt: [Double]?
        let profile: String?
        let exposure: Double?
        /// Home water: the points this spot's scores got for its coast, and a sentence on why.
        let bias: Double?
        let bias_why: Words?
        let webcam: String?
        let cam: String?
        let notes: String?
        /// The tide the spot works at and the way the water has to run, when it says.
        let tide_pref: String?
        let tide_flow: String?
        /// What the wrong tide costs on this coast, where that is not the table's.
        let tide_out: Double?
        /// What gets in by period and direction over the sea floor, in hundredths: a row `r` for each period `t`.
        let rts: Reach?
        let sure: Int?
        let buoy: Measured?

        struct Reach: Decodable {
            let t: [Double]
            let r: [[Double]]
        }

        /// The last value of a buoy near the spot: how far off in kilometres, metres, seconds, and when.
        struct Measured: Decodable {
            let km: Int
            let h: Double
            let t: Double?
            let at: Double
        }

        let t0: Double
        let t: [Int]?
        let score: [Double]
        let sf: [Double]?
        let wh: [Double]
        let wt: [Double]
        let wd: [Double]
        let ws: [Double]
        let wg: [Double]
        let wdir: [Double]
        let kind: String
        let day: String
        let windows: [Payload.Win]?
        let lo: [Double]?
        let hi: [Double]?
        let wc: [Int]?
        let tc: [Double?]?
        let tide: [Double?]?
        let sst: [Double?]?
        /// Where each hour stands in the tide (0 low water, 1 high water) and which way it runs ("r", "f", "-").
        let tl: [Double?]?
        let tf: String?

        /// Every per-hour list has to be as long as the scores; a spot where one is not is left out.
        var isConsistent: Bool {
            let n = score.count
            let lists = [wh.count, wt.count, wd.count, ws.count, wg.count, wdir.count, kind.utf8.count, day.utf8.count]
            let optional = [t?.count, sf?.count, lo?.count, hi?.count, wc?.count, tc?.count, tide?.count, sst?.count, tl?.count, tf?.utf8.count]
            return n > 0 && lists.allSatisfy { $0 == n } && optional.allSatisfy { $0 == nil || $0 == n }
        }
    }

    func dataset() -> Dataset {
        let fallback = profiles?["windswell"]?.profile ?? SurfProfile()
        let places = spots.filter(\.isConsistent).map { spot -> Place in
            let clock = PlaceClock(identifier: spot.tz ?? "Europe/Amsterdam")
            let hours = Payload.hours(t0: spot.t0, offsets: spot.t, score: spot.score, day: spot.day, clock: clock)
            let n = hours.count
            let kinds = Array(spot.kind.utf8)
            let flows = spot.tf.map { Array($0.utf8) }
            let tides: [Double?] = spot.tide ?? Array(repeating: nil, count: n)
            let levels = tides.compactMap { $0 }
            let from = spot.from ?? spot.facing
            let exposure = (spot.exposure ?? 1) > 0 ? (spot.exposure ?? 1) : 1
            // the coast first, with no hours yet: an older entry has no sizes at the beach and gets them from it
            let coast = SurfInfo(
                facing: spot.facing, swellFrom: from,
                good: Payload.arc(spot.good) ?? Arc(start: Geo.mod360(from - 60), end: Geo.mod360(from + 60)),
                blocked: Payload.arc(spot.blocked),
                reachTable: (spot.rt ?? []).isEmpty ? nil : spot.rt,
                profile: profiles?[spot.profile ?? "windswell"]?.profile ?? fallback,
                exposure: exposure,
                tidal: levels.count > 12 && (levels.max() ?? 0) - (levels.min() ?? 0) >= 0.3,
                hasBand: spot.lo != nil,
                hours: [])
            let surfHours = (0..<n).map { i -> SurfHour in
                let tide = tides[i]
                var rising: Bool?
                if let tide {
                    if i + 1 < n, let next = tides[i + 1] {
                        rising = next > tide
                    } else if i > 0, let before = tides[i - 1] {
                        rising = tide > before
                    }
                }
                // the tide as the score took it: a level only counts with the way the water runs beside it
                let flow = flows?[i], level = flow == UInt8(ascii: "r") || flow == UInt8(ascii: "f") ? (spot.tl?[i] ?? nil) : nil
                return SurfHour(surf: spot.sf?[i] ?? coast.surf(height: spot.wh[i], direction: spot.wd[i], period: spot.wt[i]),
                                height: spot.wh[i], low: spot.lo?[i] ?? spot.wh[i], high: spot.hi?[i] ?? spot.wh[i],
                                period: spot.wt[i], swellDir: spot.wd[i],
                                wind: Num.int(spot.ws[i]), windExact: spot.ws[i], gust: Num.int(spot.wg[i]),
                                windDir: spot.wdir[i], kind: WindKind(code: kinds[i]),
                                weather: spot.wc?[i] ?? -1, air: spot.tc?[i] ?? nil,
                                tide: tide, rising: rising, sea: spot.sst?[i] ?? nil,
                                tideLevel: level, tideRising: level == nil ? nil : flow == UInt8(ascii: "r"))
            }
            var own = rules?.rules
            if let out = spot.tide_out { own?.tide?.outside = out }
            let info = SurfInfo(facing: coast.facing, swellFrom: coast.swellFrom, good: coast.good, blocked: coast.blocked,
                                reachTable: coast.reachTable, profile: coast.profile, exposure: coast.exposure,
                                tidal: coast.tidal, hasBand: coast.hasBand, hours: surfHours,
                                bias: spot.bias ?? 0, biasWords: spot.bias_why?.all ?? [:], homeUpTo: home_up_to,
                                tidePref: spot.tide_pref, tideFlow: spot.tide_flow,
                                reachByPeriod: spot.rts.flatMap { ReachTables(periods: $0.t, rows: $0.r) }, sureDays: spot.sure,
                                buoy: spot.buoy.map { Buoy(kilometres: $0.km, height: $0.h, period: $0.t, time: Date(timeIntervalSince1970: $0.at)) },
                                rules: own)
            let country = spot.country ?? ""
            return Place(world: .surf, id: spot.id, name: spot.name, country: country,
                         countryName: countries[country] ?? country, region: spot.region ?? "", clock: clock,
                         latitude: spot.lat, longitude: spot.lon, notes: spot.notes,
                         webcam: spot.webcam.flatMap(URL.init(string:)), cam: spot.cam.flatMap(URL.init(string:)),
                         hours: hours, windows: (spot.windows ?? []).map(\.window), kind: .surf(info))
        }
        let header = Payload.Header(generated: generated, minScore: min_score, forecastDays: forecast_days,
                                    minWindowHours: min_window_hours, pastDays: past_days, defaults: defaults,
                                    feedBase: feed_base, calScores: cal_scores, countries: countries, calAlarm: cal_alarm)
        return Payload.dataset(.surf, header: header, places: places)
    }
}

// MARK: - ski

private struct SkiFile: Decodable {
    let generated: Double
    let min_score: Double
    let forecast_days: Int
    let min_window_hours: Int
    let past_days: Int?
    let defaults: [String]?
    let feed_base: String?
    let cal_scores: [Double]?
    let home_up_to: Double?
    let countries: [String: String]
    let rules: Rules?
    let cal_alarm: String?
    let spots: [Resort]

    /// The tables of the ski score, as `to_ski_data()` writes `SKI`.
    struct Rules: Decodable {
        let base: [[Double?]]?
        let fresh: [[Double?]]?
        let wind: [[Double?]]?
        let sky: [String: Double]?
        let thin: Double?
        let powder: Double?
        let gust_hold: Double?
        let gust_stop: Double?
        let fog_vis: Double?
        let thunder: [Int]?
        let thunder_cap: Double?

        /// Nil without the three step tables and the sky: there is no sum to tell then.
        var rules: SkiRules? {
            guard let base, let fresh, let wind, let sky, !base.isEmpty, !fresh.isEmpty, !wind.isEmpty, !sky.isEmpty else { return nil }
            var out = SkiRules(base: base, fresh: fresh, wind: wind, sky: sky)
            if let thin { out.thin = thin }
            if let powder { out.powder = powder }
            if let gust_hold { out.gustHold = gust_hold }
            if let gust_stop { out.gustStop = gust_stop }
            if let fog_vis { out.fogBelow = fog_vis }
            if let thunder { out.thunder = Set(thunder) }
            if let thunder_cap { out.thunderCap = thunder_cap }
            return out
        }
    }

    struct Resort: Decodable {
        let id: String
        let name: String
        let country: String?
        let region: String?
        let tz: String?
        let lat: Double?
        let lon: Double?
        let base: Double
        let top: Double
        let elev: Double
        let bias: Double?
        let bias_why: Words?
        let notes: String?
        let webcam: String?
        let cam: String?
        let avalanche: String?
        let t0: Double
        let t: [Int]?
        let score: [Double]
        let sf: [Double]
        let rn: [Double]
        let fr: [Double]
        let sd: [Double?]?
        let tc: [Double]
        let ta: [Double]
        let ws: [Double]
        let wg: [Double]
        let wdir: [Double]
        let wc: [Int?]?
        let cc: [Double?]?
        let vis: [Double?]?
        let fl: [Double?]?
        let kind: String
        let day: String
        let windows: [Payload.Win]?

        var isConsistent: Bool {
            let n = score.count
            let lists = [sf.count, rn.count, fr.count, tc.count, ta.count, ws.count, wg.count, wdir.count,
                         kind.utf8.count, day.utf8.count]
            let optional = [t?.count, sd?.count, wc?.count, cc?.count, vis?.count, fl?.count]
            return n > 0 && lists.allSatisfy { $0 == n } && optional.allSatisfy { $0 == nil || $0 == n }
        }
    }

    func dataset() -> Dataset {
        let rules = rules?.rules
        let places = spots.filter(\.isConsistent).map { resort -> Place in
            let clock = PlaceClock(identifier: resort.tz ?? "Europe/Vienna")
            let hours = Payload.hours(t0: resort.t0, offsets: resort.t, score: resort.score, day: resort.day, clock: clock)
            let kinds = Array(resort.kind.utf8)
            let skiHours = (0..<hours.count).map { i in
                SkiHour(kind: SkiKind(code: kinds[i]), snow: resort.sf[i], rain: resort.rn[i],
                        fresh: Num.int(resort.fr[i]), depth: (resort.sd?[i] ?? nil).map(Num.int),
                        temp: resort.tc[i], feels: Num.int(resort.ta[i]),
                        wind: Num.int(resort.ws[i]), gust: Num.int(resort.wg[i]), windDir: resort.wdir[i],
                        weather: (resort.wc?[i] ?? nil) ?? -1, cloud: (resort.cc?[i] ?? nil).map(Num.int),
                        visibility: resort.vis?[i] ?? nil, freezing: (resort.fl?[i] ?? nil).map(Num.int))
            }
            let info = SkiInfo(base: Num.int(resort.base), top: Num.int(resort.top),
                               elevation: Num.int(resort.elev), hours: skiHours, bias: resort.bias ?? 0, biasWords: resort.bias_why?.all ?? [:], homeUpTo: home_up_to,
                               rules: rules, avalanche: resort.avalanche.flatMap(URL.init(string:)))
            let country = resort.country ?? ""
            return Place(world: .ski, id: resort.id, name: resort.name, country: country,
                         countryName: countries[country] ?? country, region: resort.region ?? "", clock: clock,
                         latitude: resort.lat, longitude: resort.lon, notes: resort.notes,
                         webcam: resort.webcam.flatMap(URL.init(string:)), cam: resort.cam.flatMap(URL.init(string:)),
                         hours: hours, windows: (resort.windows ?? []).map(\.window), kind: .ski(info))
        }
        let header = Payload.Header(generated: generated, minScore: min_score, forecastDays: forecast_days,
                                    minWindowHours: min_window_hours, pastDays: past_days, defaults: defaults,
                                    feedBase: feed_base, calScores: cal_scores, countries: countries, calAlarm: cal_alarm)
        return Payload.dataset(.ski, header: header, places: places)
    }
}

/// A sentence the data file carries in several languages (`{"en": …, "tr": …}`), or in one, as plain text.
/// The reader gets it in the first of their languages the file has, else in English.
struct Words: Decodable {
    /// By language code; a plain text counts as English.
    let all: [String: String]

    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let plain = try? box.decode(String.self) {
            all = plain.isEmpty ? [:] : ["en": plain]
        } else {
            all = (try? box.decode([String: String].self)) ?? [:]
        }
    }
}

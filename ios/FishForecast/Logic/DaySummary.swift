import Foundation

/// A day in plain words, with what the day card needs to draw it.
///
/// This is `daySummary()` and `skiDaySummary()` of `docs/index.html`, the headline and line for line. The wording
/// describes the scoring rules of `surfwindows.py`, so when those change, reread this file with the page.
struct DaySay: Sendable, Equatable {
    let head: String
    /// The findings under the headline, the one to decide on first: when to go, the waves or the snow, the wind,
    /// the tide where the spot names one, what to wear.
    let lines: [DayLine]
    let scene: Scene
    /// The numbers "What to take" is ranked on, for the hours you would be out (`docs/design/gear.js` names them).
    let gear: [String: Double]
    /// Those hours in words: "09:00 to 12:00", "around 10:00", "lift hours".
    let gearWhen: String
    /// The day is not worth it by the forecast: the advice is for the stubborn.
    let gearPoor: Bool

    enum Scene: Sendable, Equatable {
        case surf(SurfScene)
        case ski(SkiScene)
    }

    var isSki: Bool {
        if case .ski = scene { true } else { false }
    }
}

/// One short line of the day card: a mark in the colour of its verdict, a few words, and the number at the end.
/// `dayLine()` of the page.
struct DayLine: Sendable, Equatable {
    /// How the line is judged. `best` is for a score of 8 or more, `plain` for a fact that is not judged
    /// (the water's temperature); the names are the page's.
    enum Verdict: String, Sendable { case good, fair, bad, best, plain }

    let verdict: Verdict
    let text: String
    /// "1.1 m", "16 kn", "5.5/10"; empty where the words say it all.
    let number: String

    init(_ verdict: Verdict, _ text: String, _ number: String = "") {
        self.verdict = verdict
        self.text = text
        self.number = number
    }

    /// The line as VoiceOver reads it: the words, a breath, the number.
    var spoken: String { number.isEmpty ? text : "\(text), \(number)" }
}

/// The sea of the day card: wave size and spacing, chop, and the sky above it.
struct SurfScene: Sendable, Equatable {
    /// Wave height that reaches the break, in metres.
    var reaching: Double
    var flat: Double
    var period: Double
    var sky: String
    /// 0 clean, 1 choppy, 2 blown out.
    var chop: Int
}

/// The mountain of the day card.
struct SkiScene: Sendable, Equatable {
    var sky: String
    var depth: Double?
    var fresh: Double
    var windy: Bool
    var rain: Bool
    var snowing: Bool
}

enum DaySummary {
    /// `suit` names the wetsuit for a set of numbers the way `docs/design/gear.js` ranks it, by the short name
    /// its tile has ("6/5 hooded"); without it the line falls back on the water temperature alone, as the page
    /// does when that file is missing.
    static func make(_ place: Place, day: ForecastDay, now: Date, minScore: Double,
                     suit: (([String: Double]) -> String?)? = nil) -> DaySay {
        switch place.kind {
        case .surf(let info): surf(place, info, day: day, now: now, minScore: minScore, suit: suit)
        case .ski(let info): ski(place, info, day: day, now: now, minScore: minScore)
        }
    }

    /// The wind as the beach feels it: what blows from the sea, along the beach and from the land.
    /// `windParts()` of `docs/design/gear-view.js`.
    static func windParts(speed: Double, from: Double, facing: Double) -> (onshore: Double, cross: Double, offshore: Double) {
        let rel = Geo.mod360(Geo.mod360(from - facing) + 540) - 180
        let along = cos(rel * .pi / 180)
        func tenth(_ x: Double) -> Double { Num.round(x * 10) / 10 }
        return (tenth(max(0, speed * along)), tenth(abs(speed * sin(rel * .pi / 180))), tenth(max(0, -speed * along)))
    }

    /// The wetsuit in words, by the ranking when there is one.
    static func suitWords(_ facts: [String: Double], _ suit: (([String: Double]) -> String?)?) -> String {
        tr(word: suit?(facts) ?? wetsuit(facts["water"] ?? 0))
    }

    // MARK: shared

    /// "Today is", "Tomorrow looks", "Saturday was"…
    private static func subject(_ place: Place, day: ForecastDay, now: Date, done: Bool, gone: Bool) -> String {
        let clock = place.clock, today = clock.dayNumber(now)
        let weekday = tr(word: PlaceClock.weekdaysLong[PlaceClock.weekday(day.id)])
        if done { return tr("Today was") }
        if day.id == today { return tr("Today is") }
        if day.id == clock.dayNumber(now.addingTimeInterval(-86_400)) { return tr("Yesterday was") }
        if gone { return tr("\(weekday) was") }
        if day.id == clock.dayNumber(now.addingTimeInterval(86_400)) { return tr("Tomorrow looks") }
        return tr("\(weekday) looks")
    }

    /// The sky of a day in the reader's language. Inside the code it stays English: the day card reads its
    /// sun, clouds and rain off those words.
    static func said(sky: String) -> String {
        for tail in [key(" with a few showers"), key(" with some snow"), key(" with some rain")] where sky.hasSuffix(tail) {
            let base = tr(word: String(sky.dropLast(tail.count)))
            switch tail {
            case " with a few showers": return tr("\(base) with a few showers")
            case " with some snow": return tr("\(base) with some snow")
            default: return tr("\(base) with some rain")
            }
        }
        return tr(word: sky)
    }

    /// `subject`, `tail` and `word` come translated; the sky in English.
    private static func headline(subject: String, sky: String, tail: String, word: String) -> String {
        let skyWords = said(sky: sky)
        if sky.isEmpty { return tr("\(subject) \(word).") }
        return sky.contains(" with ") ? tr("\(subject) \(skyWords), \(tail).") : tr("\(subject) \(skyWords) \(tail).")
    }

    /// The first line: when to go, or when it was best. A window among the best gets the colour of the best.
    private static func whenLine(_ clock: PlaceClock, window: ForecastWindow?, allDay: Bool, was: Bool, at: String, best: Double,
                                 minScore: Double) -> DayLine {
        if let window {
            let from = clock.hhmm(window.start), to = clock.hhmm(window.end)
            let words = allDay && !was ? tr("Good from first lift to last") : was ? tr("Good hours were \(from)–\(to)") : tr("Go \(from)–\(to)")
            return DayLine(window.best >= 8 ? .best : .good, words, "\(Num.short(window.best))/10")
        }
        let words = was ? tr("Best was around \(at)") : best >= minScore ? tr("A short chance around \(at)") : tr("Best around \(at)")
        return DayLine(best >= minScore ? .good : best >= 3 ? .fair : .bad, words, "\(Num.short(best))/10")
    }

    /// Today's good hours, when they are over and the line above is about the ones still ahead.
    private static func pastLine(_ clock: PlaceClock, _ window: ForecastWindow) -> DayLine {
        DayLine(.plain, tr("Good hours were \(clock.hhmm(window.start))–\(clock.hhmm(window.end))"), "\(Num.short(window.best))/10")
    }

    /// Lightning caps an hour's score (`rules.thunder`), so the day says when: the hours with a thunderstorm among
    /// the ones that count. `stormLine()` of the page.
    private static func stormLine(_ place: Place, _ hrs: [Int], codes: Set<Int>, weather: (Int) -> Int, was: Bool, words: String) -> DayLine? {
        let storm = hrs.filter { codes.contains(weather($0)) }
        guard let first = storm.first, let last = storm.last else { return nil }
        let clock = place.clock
        return DayLine(.bad, was ? tr("Thunderstorm") : words, "\(clock.hhmm(place.hours[first].time))–\(clock.hhmm(place.hours[last].end))")
    }

    /// The tide while you would be out, at a spot that names the tide it works at: the score counts it, so the
    /// card says how it stands. Judged like the score, on the level the bot sent, around the best of those hours.
    /// `tideLine()` of the page.
    private static func tideLine(_ info: SurfInfo, _ core: [HourCore], _ out: [Int]) -> DayLine? {
        guard let band = info.tideBand, let table = info.rules?.tide, let pref = info.tidePref,
              let best = out.firstMax(by: { core[$0].score }), let top = out.firstIndex(of: best) else { return nil }
        let near = (out.count > 3 ? Array(out[max(0, top - 1)..<min(out.count, top + 2)]) : out).filter { info.hours[$0].tideLevel != nil }
        guard !near.isEmpty else { return nil }
        let level = near.compactMap { info.hours[$0].tideLevel }.median
        let up = near.filter { info.hours[$0].tideRising == true }.count, down = near.count - up
        let state: String
        switch (level < 0.33 ? 0 : level > 0.67 ? 2 : 1, up > down ? 1 : down > up ? -1 : 0) {
        case (0, 1): state = tr("Low tide rising")
        case (0, -1): state = tr("Low tide falling")
        case (0, _): state = tr("Low tide")
        case (2, 1): state = tr("High tide rising")
        case (2, -1): state = tr("High tide falling")
        case (2, _): state = tr("High tide")
        case (_, 1): state = tr("Mid tide rising")
        case (_, -1): state = tr("Mid tide falling")
        default: state = tr("Mid tide")
        }
        let away = max(band.low - level, level - band.high)
        if away > 0 {
            let words: String
            switch pref {
            case "low": words = tr("\(state); best at low tide")
            case "low-mid": words = tr("\(state); best from low to mid")
            case "mid": words = tr("\(state); best at mid tide")
            case "mid-high": words = tr("\(state); best from mid to high")
            default: words = tr("\(state); best at high tide")
            }
            return DayLine(away >= table.fade && table.outside <= -1 ? .bad : .fair, words)
        }
        let flow = up > down ? "rising" : down > up ? "falling" : ""
        if let wanted = info.tideFlow, wanted != flow {
            return DayLine(.fair, wanted == "rising" ? tr("\(state); best when rising") : tr("\(state); best when falling"))
        }
        return DayLine(.good, tr("\(state), as this spot likes it"))
    }

    // MARK: surf

    static func skyWord(_ code: Int) -> String {
        switch code {
        case 0: key("clear")
        case 1: key("mostly clear")
        case 2: key("partly cloudy")
        case 3: key("overcast")
        case 45, 48: key("fog")
        case 51...57: key("drizzle")
        case 61...67: key("rain")
        case 71...77: key("snow")
        case 80...82: key("showers")
        case 85, 86: key("snow showers")
        case 95...: key("thunderstorm")
        default: ""
        }
    }

    private static func skyOfDay(_ codes: [Int]) -> String {
        let codes = codes.filter { $0 >= 0 }
        guard !codes.isEmpty else { return "" }
        let n = Double(codes.count)
        func count(_ test: (Int) -> Bool) -> Int { codes.filter(test).count }
        let wet = count { (51...67).contains($0) || (80...82).contains($0) }
        if count({ $0 >= 95 }) > 0 { return key("stormy") }
        if count({ (71...77).contains($0) || $0 == 85 || $0 == 86 }) >= 2 { return key("snowy") }
        if Double(wet) >= n / 2 { return key("rainy") }
        if Double(count { $0 == 45 || $0 == 48 }) >= n / 2 { return key("foggy") }
        let cloud = codes.reduce(0.0) { $0 + ($1 <= 1 ? 0 : $1 == 2 ? 0.5 : 1) } / n
        let base = cloud < 0.3 ? key("sunny") : cloud < 0.7 ? key("partly cloudy") : key("cloudy")
        return wet > 0 ? base + " with a few showers" : base
    }

    static func wetsuit(_ sea: Double) -> String {
        sea >= 23 ? key("boardshorts") : sea >= 20 ? key("a shorty or 2 mm") : sea >= 17 ? key("a 3/2 wetsuit")
            : sea >= 14 ? key("a 4/3 wetsuit") : sea >= 11 ? key("a 5/4 with boots") : key("a 5/4 or 6/5 with boots, gloves and hood")
    }

    static func pushWord(_ energy: Double) -> String {
        energy < 2 ? key("almost no push") : energy < 6 ? key("weak") : energy < 15 ? key("a decent push")
            : energy < 40 ? key("plenty of push") : key("a lot of power")
    }

    private static func surf(_ place: Place, _ info: SurfInfo, day: ForecastDay, now: Date, minScore: Double,
                             suit: (([String: Double]) -> String?)?) -> DaySay {
        let clock = place.clock, profile = info.profile, exposure = info.exposure
        let core = place.hours, sea = info.hours
        let isToday = day.id == clock.dayNumber(now)
        let ahead = day.light.filter { core[$0].time.addingTimeInterval(3_600) > now }
        let done = isToday && ahead.isEmpty
        let hrs = isToday && !ahead.isEmpty ? ahead : day.light
        let best = hrs.firstMax { core[$0].score } ?? day.all.lowerBound
        let bestScore = core[best].score
        let window = place.window(among: hrs)
        let past = window == nil && isToday ? place.window(among: Array(day.light)) : nil     // the good hours of today, when they are over
        // Everything the card says about the sea is about the hours you would be out: the day's window, else the best
        // hour and the ones beside it. (It used to be the middle of the whole day, and a wind that turned at three was
        // told as the one of the morning.)
        let bestAt = hrs.firstIndex(of: best) ?? 0
        let inWindow = window.map { w in hrs.filter { w.contains(core[$0].time) } } ?? []
        let out = inWindow.isEmpty ? Array(hrs[max(0, bestAt - 1)..<min(hrs.count, bestAt + 2)]) : inWindow
        func mid(_ value: (Int) -> Double) -> Double { out.map(value).median }
        let wh = mid { sea[$0].height }
        let wt = mid { sea[$0].period }
        let ws = Num.int(mid { Double(sea[$0].wind) })
        let got = mid { sea[$0].surf }                                                // what actually breaks at the beach
        // an ocean coast's sizes are metres of a 12 s swell: in the same waves as a wind-swell coast they read a fifth smaller
        let scale = ((profile.referencePeriod ?? 8) / 8).squareRoot()
        let open = mid { exposure * info.reach(sea[$0].swellDir, period: sea[$0].period) }           // how much of the swell the coast lets in

        // the commonest wind of those hours; on a tie the one seen first
        var order: [WindKind] = [], tally: [WindKind: Int] = [:]
        for i in out {
            if tally[sea[i].kind] == nil { order.append(sea[i].kind) }
            tally[sea[i].kind, default: 0] += 1
        }
        let kind = order.firstMax { Double(tally[$0] ?? 0) } ?? .cross
        func most(_ test: (Int) -> Bool) -> Bool { out.filter(test).count * 2 > out.count }

        let tail: String, word: String
        if bestScore >= 8 { tail = tr("with very good surf"); word = key("very good") }
        else if bestScore >= 6.5 { tail = tr("with good surf"); word = key("good") }
        else if bestScore >= minScore && got < profile.bestLow * 0.5 { tail = tr("with mild, small surf"); word = key("mild") }
        else if bestScore >= minScore { tail = tr("with surfable waves"); word = key("surfable") }
        else if wh < profile.flat { tail = tr("and flat"); word = key("flat") }
        else if info.reachTable == nil, most({ Geo.angDiff(sea[$0].swellDir, info.swellFrom) > 100 }) {
            tail = tr("and flat"); word = key("flat")
        }
        else if got < profile.flat && open < 0.6 { tail = tr("and nearly flat"); word = key("nearly flat") }
        else if got < profile.flat {
            tail = tr("and nearly flat"); word = key("nearly flat")
        }
        else if let tooBig = profile.tooBig, got >= tooBig { tail = tr("and too big"); word = key("too big") }
        else if kind == .onshore && ws >= 18 { tail = tr("and blown out"); word = key("blown out") }
        else if kind == .onshore && ws >= 10 { tail = tr("and choppy"); word = key("choppy") }
        else if wt < profile.chopPeriod { tail = tr("with weak wind chop"); word = key("weak") }
        else if kind == .cross && ws >= 14 { tail = tr("and messy"); word = key("messy") }
        else if let blocked = info.blocked, most({ blocked.contains(sea[$0].swellDir) }) {
            tail = tr("and mostly blocked"); word = key("blocked")
        }
        else if got < profile.bestLow * 0.5 { tail = tr("with mild, small surf"); word = key("mild") }
        else if got < profile.bestLow { tail = tr("with small waves"); word = key("small") }
        else { tail = tr("with so-so waves"); word = key("so-so") }

        let sky = skyOfDay(day.light.map { sea[$0].weather })
        let gone = !isToday && core[day.all.upperBound - 1].time < now      // a day behind us: say what it was like
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: tr(word: word))

        let airs = day.light.compactMap { sea[$0].air }, seas = day.all.compactMap { sea[$0].sea }
        let airTop = airs.max()
        let water = seas.isEmpty ? nil : Optional(Num.int(seas.median))

        // What to take is judged on the same hours. The wind is split into what blows from the sea, along the beach and from the land.
        let at = clock.hhmm(core[best].time)
        let parts = out.map { windParts(speed: Double(sea[$0].wind), from: sea[$0].windDir, facing: info.facing) }
        var gear: [String: Double] = [
            "size": mid { sea[$0].surf } * scale, "period": mid { sea[$0].period }, "wind": mid { Double(sea[$0].wind) },
            "onshore": parts.map(\.onshore).median, "cross": parts.map(\.cross).median, "offshore": parts.map(\.offshore).median,
            "sun": sky.contains("sunny") ? 1 : sky.contains("partly") ? 0.5 : 0,
        ]
        if let water { gear["water"] = Double(water) }
        let outAirs = out.compactMap { sea[$0].air }
        if let outAir = outAirs.isEmpty ? airTop : outAirs.median { gear["air"] = outAir }
        var gearWhen = tr("around \(at)")
        if let window, !inWindow.isEmpty { gearWhen = tr("\(clock.hhmm(window.start)) to \(clock.hhmm(window.end))") }

        // The lines under the headline, one finding each and the one to decide on first: when to go, then the waves,
        // the wind, the tide where the spot has one it works at, and what to wear. The reasons behind them are in
        // the notes over the map and in the sum behind the score.
        let was = gone || done
        var lines = [whenLine(clock, window: window, allDay: false, was: was, at: at, best: bestScore, minScore: minScore)]
        if let past { lines.append(pastLine(clock, past)) }
        if let storm = stormLine(place, hrs, codes: info.rules?.thunder ?? [], weather: { sea[$0].weather }, was: was,
                                 words: tr("Thunder, better ashore")) {
            lines.append(storm)
        }
        let size = got * scale, metres = "\(Num.one(got)) m"
        let sheltered = info.blocked.map { blocked in most { blocked.contains(sea[$0].swellDir) } } ?? false
        if got < profile.flat && wh >= profile.flat {
            lines.append(DayLine(.bad, open < 0.6 ? tr("Little gets in") : tr("Little breaks here"), tr("\(Num.one(wh)) m at sea")))
        } else if got < profile.flat {
            lines.append(DayLine(.bad, tr("Flat at the beach"), metres))
        } else if let tooBig = profile.tooBig, got >= tooBig {
            lines.append(DayLine(.bad, tr("Well overhead, too big here"), metres))
        } else if sheltered {
            let high = size < 0.3 ? tr("Ankle high, from the sheltered side") : size < 0.6 ? tr("Knee high, from the sheltered side")
                : size < 1 ? tr("Waist high, from the sheltered side") : size < 1.4 ? tr("Chest high, from the sheltered side")
                : size < 1.9 ? tr("Head high, from the sheltered side") : size < 2.8 ? tr("Overhead, from the sheltered side")
                : tr("Well overhead, from the sheltered side")
            lines.append(DayLine(.bad, high, metres))
        } else {
            let high = size < 0.3 ? tr("Ankle high at the beach") : size < 0.6 ? tr("Knee high at the beach")
                : size < 1 ? tr("Waist high at the beach") : size < 1.4 ? tr("Chest high at the beach")
                : size < 1.9 ? tr("Head high at the beach") : size < 2.8 ? tr("Overhead at the beach") : tr("Well overhead at the beach")
            lines.append(DayLine(got >= profile.bestLow && got <= profile.bestHigh ? .good : .fair, high, metres))
        }
        let seconds = "\(Num.int(wt)) s"
        lines.append(wt < profile.chopPeriod ? DayLine(.bad, tr("Short period, little push"), seconds)
            : wt < profile.swellPeriod ? DayLine(.fair, tr("Fair gap between waves"), seconds)
            : wt < profile.swellPeriod + 2 ? DayLine(.good, tr("Good gap between waves"), seconds)      // two seconds on: the last step of the period table on both coasts
            : DayLine(.good, tr("Long, powerful swell"), seconds))
        // what a buoy off this coast measured last (it comes with the forecast): on today only, and only while it is news
        if isToday, !done, let buoy = info.buoy, now.timeIntervalSince(buoy.time) < 6 * 3_600 {
            lines.append(DayLine(.plain, tr("Buoy \("\(buoy.kilometres)") km away, \(clock.hhmm(buoy.time))"),
                                 "\(Num.one(buoy.height)) m" + (buoy.period.map { ", \(Num.int($0)) s" } ?? "")))
        }
        let knots = "\(ws) kn"
        if ws < 5 || kind == .glassy {
            lines.append(DayLine(.good, tr("Hardly any wind, smooth water"), knots))
        } else if kind == .offshore {
            lines.append(ws > 20 ? DayLine(.fair, tr("Strong wind from the land"), knots) : DayLine(.good, tr("Wind from the land, clean"), knots))
        } else if kind == .cross {
            lines.append(ws < 8 ? DayLine(.good, tr("Light wind along the beach"), knots)
                : ws < 14 ? DayLine(.fair, tr("Wind along the beach, bumpy"), knots) : DayLine(.bad, tr("Strong wind along the beach"), knots))
        } else {
            lines.append(ws < 6 ? DayLine(.good, tr("Light wind from the sea"), knots) : ws < 12 ? DayLine(.fair, tr("Wind from the sea, bumpy"), knots)
                : ws < 18 ? DayLine(.bad, tr("Wind from the sea, choppy"), knots) : DayLine(.bad, tr("Strong wind from the sea, messy"), knots))
        }
        if let tide = tideLine(info, core, out) { lines.append(tide) }
        if let water {
            let degrees = "\(water) °C"
            lines.append(was ? DayLine(.plain, tr("Water"), degrees) : DayLine(.plain, tr("Water: \(suitWords(gear, suit))"), degrees))
        } else if let airTop {
            lines.append(DayLine(.plain, tr("Air at its warmest"), "\(Num.short(airTop)) °C"))
        }
        // a coast whose waves are made by the wind of the day: from `sureDays` ahead a forecast there is an early look
        if let sure = info.sureDays, core[day.all.lowerBound].time.timeIntervalSince(now) >= Double(sure - 1) * 86_400 {
            lines.append(DayLine(.plain, tr("Early look, check again closer to it")))
        }
        let chop = kind == .onshore && ws >= 10 ? (ws >= 18 ? 2 : 1) : 0
        return DaySay(head: head, lines: lines,
                      scene: .surf(SurfScene(reaching: got, flat: profile.flat, period: wt, sky: sky, chop: chop)),
                      gear: gear, gearWhen: gearWhen, gearPoor: bestScore < minScore)
    }

    // MARK: ski

    /// Snow in cm per hour: the far-out stretches carry three hours each.
    static func snowRate(_ hour: SkiHour, _ core: HourCore) -> Double {
        hour.snow / max(1, core.span / 3_600)
    }

    private static func skiSkyOfDay(_ place: Place, _ info: SkiInfo, _ hrs: [Int]) -> String {
        let n = hrs.count
        func count(_ test: (Int) -> Bool) -> Int { hrs.filter(test).count }
        let snowing = count { snowRate(info.hours[$0], place.hours[$0]) >= 0.3 }
        let raining = count { info.hours[$0].rain >= 0.2 }
        if count({ info.hours[$0].kind == .storm }) * 2 >= n { return key("stormy") }
        if raining * 2 >= n { return key("rainy") }
        if snowing * 2 >= n { return key("snowy") }
        if count({ info.hours[$0].kind == .fog }) * 2 >= n { return key("foggy") }
        let covers = hrs.compactMap { info.hours[$0].cloud }.map(Double.init)
        let cloud = covers.isEmpty ? 60 : covers.median
        let base = cloud < 30 ? key("sunny") : cloud < 70 ? key("partly cloudy") : key("cloudy")
        return snowing >= 2 ? base + " with some snow" : raining >= 2 ? base + " with some rain" : base
    }

    private static func ski(_ place: Place, _ info: SkiInfo, day: ForecastDay, now: Date, minScore: Double) -> DaySay {
        let clock = place.clock, core = place.hours, snowHours = info.hours
        let isToday = day.id == clock.dayNumber(now)
        let ahead = day.light.filter { core[$0].time.addingTimeInterval(3_600) > now }
        let done = isToday && ahead.isEmpty
        let hrs = isToday && !ahead.isEmpty ? ahead : day.light
        let best = hrs.firstMax { core[$0].score } ?? day.all.lowerBound
        let bestScore = core[best].score
        func most(_ test: (Int) -> Bool) -> Bool { hrs.filter(test).count * 2 > hrs.count }
        let fresh = day.light.map { snowHours[$0].fresh }.max() ?? 0          // the most new snow over 24 hours while the lifts run
        let during = day.light.reduce(0.0) { $0 + snowHours[$1].snow }
        let rain = day.light.reduce(0.0) { $0 + snowHours[$1].rain }
        let depths = hrs.compactMap { snowHours[$0].depth }.map(Double.init)
        let depth = depths.isEmpty ? nil : Optional(depths.median)
        let ws = Int(hrs.map { Double(snowHours[$0].wind) }.median)
        let gust = hrs.map { snowHours[$0].gust }.max() ?? 0
        let temp = hrs.map { snowHours[$0].temp }.median
        let feels = hrs.map { snowHours[$0].feels }.min() ?? 0
        let levels = hrs.compactMap { snowHours[$0].freezing }.map(Double.init)
        let freezing = levels.isEmpty ? nil : Optional(levels.median)
        let window = place.window(among: hrs)
        let past = window == nil && isToday ? place.window(among: Array(day.light)) : nil     // the good hours of today, when they are over
        let sky = skiSkyOfDay(place, info, day.light)

        let tail: String, word: String
        if bestScore >= 8 { tail = fresh >= 10 ? tr("with fresh powder") : tr("with great skiing"); word = key("great") }
        else if bestScore >= 6.5 { tail = fresh >= 10 ? tr("with fresh snow") : tr("with good skiing"); word = key("good") }
        else if bestScore >= minScore { tail = tr("with decent skiing"); word = key("decent") }
        else if rain >= 1 { tail = tr("and wet on the slopes"); word = key("wet") }
        else if gust >= 70 {
            tail = sky.contains("stormy") ? tr("with wild wind") : tr("and stormy"); word = key("stormy")
        }
        else if most({ snowHours[$0].kind == .thin }) {
            tail = tr("with hardly any snow"); word = key("thin")
        }
        else if most({ snowHours[$0].kind == .fog }) { tail = tr("and flat light"); word = key("foggy") }
        else if ws >= 30 { tail = tr("and windy"); word = key("windy") }
        else if feels < -25 { tail = tr("and bitterly cold"); word = key("bitter") }
        else if temp >= 6 { tail = tr("and slushy"); word = key("slushy") }
        else {
            tail = sky.contains("sunny") ? tr("but nothing special") : tr("and grey"); word = key("so-so")
        }

        let gone = !isToday && core[day.all.upperBound - 1].time < now
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: tr(word: word))

        // The lines under the headline, one finding each: when to go, the snow, the sky, the wind on the lifts and
        // the air up there.
        var allDay = false
        if let window, let first = day.light.first, let last = day.light.last {
            allDay = window.start <= core[first].time && window.end >= core[last].end
        }
        let was = gone || done
        var lines = [whenLine(clock, window: window, allDay: allDay, was: was, at: clock.hhmm(core[best].time), best: bestScore, minScore: minScore)]
        if let past { lines.append(pastLine(clock, past)) }
        if let storm = stormLine(place, hrs, codes: info.rules?.thunder ?? [], weather: { snowHours[$0].weather }, was: was,
                                 words: tr("Thunder, better indoors")) {
            lines.append(storm)
        }
        // where rain turns to snow, when that is on the slopes
        var falls = false, rainTo: Int?
        if during + rain >= 1, let freezing {
            falls = true
            if freezing - 300 > Double(info.base) { rainTo = Num.int((freezing - 300) / 100) * 100 }
        }
        let thin = most { snowHours[$0].kind == .thin }
        if fresh >= 2 { lines.append(DayLine(.good, falls && rainTo == nil ? tr("New snow, all the way down") : tr("New snow"), "\(fresh) cm")) }
        if let depth {
            lines.append(DayLine(thin ? .bad : depth >= 30 ? .good : .fair,
                                 thin ? tr("Thin cover on the ground") : fresh >= 2 ? tr("Snow on the ground") : tr("Snow on the ground, none new"),
                                 "\(Num.short(depth)) cm"))
        } else if fresh < 2 {
            lines.append(DayLine(.plain, tr("No new snow")))
        }
        let covers = hrs.compactMap { snowHours[$0].cloud }.map(Double.init)
        let cloud = covers.isEmpty ? 60 : covers.median
        let base = sky.contains("sunny") ? 0 : sky.contains("partly") ? 1 : 2, share = tr("\(Num.int(cloud)) % cloud")
        if sky == "stormy" {
            lines.append(DayLine(.bad, tr("Storm on the mountain")))
        } else if sky == "rainy" {
            lines.append(DayLine(.bad, tr("Rain on the slopes"), "\(Num.int(rain)) mm"))
        } else if sky == "snowy" {
            lines.append(DayLine(.fair, tr("Snowing, flat light"), "+\(Num.int(during)) cm"))
        } else if sky == "foggy" {
            lines.append(DayLine(.bad, tr("Fog, flat light")))
        } else if sky.hasSuffix(" with some snow") {
            lines.append(DayLine(base == 2 ? .fair : .good,
                                 [tr("Sun with some snow"), tr("Sun, cloud and some snow"), tr("Cloudy with some snow")][base], share))
        } else if sky.hasSuffix(" with some rain") {
            lines.append(DayLine(.fair, [tr("Sun with some rain"), tr("Sun, cloud and some rain"), tr("Cloudy with some rain")][base], share))
        } else {
            lines.append(DayLine(base == 2 ? .fair : .good, [tr("Sunny, clear view"), tr("Sun and cloud"), tr("Cloudy, flat light")][base], share))
        }
        lines.append(ws >= 30 || gust >= 70 ? DayLine(.bad, tr("Strong gusts, lifts may stop"), "\(gust) km/h")
            : ws >= 15 ? DayLine(.fair, tr("A breeze on the lifts"), tr("gusts \(gust) km/h")) : DayLine(.good, tr("Light wind on the lifts"), "\(ws) km/h"))
        // one line for the air: how cold it feels when that is the news, else where the rain starts on a day it
        // reaches the slopes, else the temperature up there
        let degrees = "\(Num.minus(temp)) °C"
        if feels < -25 {
            lines.append(DayLine(.bad, tr("Bitter cold, feels like \(Num.minus(feels)) °C"), degrees))
        } else if feels <= -18 {
            lines.append(DayLine(.fair, tr("Cold, feels like \(Num.minus(feels)) °C"), degrees))
        } else if let rainTo {
            lines.append(DayLine(rain >= 1 ? .bad : .fair, tr("Rain below"), "\(rainTo) m"))
        } else if temp >= 6 {
            lines.append(DayLine(.fair, tr("Warm, soft snow by midday"), degrees))
        } else {
            lines.append(DayLine(.plain, tr("Up at \(info.elevation) m"), degrees))
        }
        let scene = SkiScene(sky: sky, depth: depth, fresh: Double(fresh), windy: ws >= 25 || gust >= 55,
                             rain: rain >= 1, snowing: during >= 1 && !gone)
        // the light for the goggles: the share of clear sky, cut down to a fifth in fog or steady snowfall
        var gear: [String: Double] = [
            "fresh": Double(fresh), "temp": temp, "feels": Double(feels), "gust": Double(gust), "rain": rain,
            "bright": sky.contains("foggy") || during >= 3 ? min(20, 100 - cloud) : 100 - cloud,
        ]
        if let depth { gear["depth"] = depth }
        return DaySay(head: head, lines: lines, scene: .ski(scene),
                      gear: gear, gearWhen: tr("lift hours"), gearPoor: bestScore < minScore)
    }
}

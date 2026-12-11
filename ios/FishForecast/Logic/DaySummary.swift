import Foundation

/// A day in plain words, with what the day card needs to draw it.
///
/// This is `daySummary()` and `skiDaySummary()` of `docs/index.html`, sentence for sentence. The wording
/// describes the scoring rules of `surfwindows.py`, so when those change, reread this file with the page.
struct DaySay: Sendable, Equatable {
    let head: String
    let more: String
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
    /// `suit` names the wetsuit for a set of numbers the way `docs/design/gear.js` ranks it; without it the
    /// sentence falls back on the water temperature alone, as the page does when that file is missing.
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
        suit?(facts) ?? wetsuit(facts["water"] ?? 0)
    }

    // MARK: shared

    /// "Today is", "Tomorrow looks", "Saturday was"…
    private static func subject(_ place: Place, day: ForecastDay, now: Date, done: Bool, gone: Bool) -> String {
        let clock = place.clock, today = clock.dayNumber(now)
        let weekday = PlaceClock.weekdaysLong[PlaceClock.weekday(day.id)]
        if done { return "Today was" }
        if day.id == today { return "Today is" }
        if day.id == clock.dayNumber(now.addingTimeInterval(-86_400)) { return "Yesterday was" }
        if gone { return weekday + " was" }
        if day.id == clock.dayNumber(now.addingTimeInterval(86_400)) { return "Tomorrow looks" }
        return weekday + " looks"
    }

    private static func headline(subject: String, sky: String, tail: String, word: String) -> String {
        sky.isEmpty ? "\(subject) \(word)." : "\(subject) \(sky)\(sky.contains(" with ") ? "," : "") \(tail)."
    }

    // MARK: surf

    static func skyWord(_ code: Int) -> String {
        switch code {
        case 0: "clear"
        case 1: "mostly clear"
        case 2: "partly cloudy"
        case 3: "overcast"
        case 45, 48: "fog"
        case 51...57: "drizzle"
        case 61...67: "rain"
        case 71...77: "snow"
        case 80...82: "showers"
        case 85, 86: "snow showers"
        case 95...: "thunderstorm"
        default: ""
        }
    }

    private static func skyOfDay(_ codes: [Int]) -> String {
        let codes = codes.filter { $0 >= 0 }
        guard !codes.isEmpty else { return "" }
        let n = Double(codes.count)
        func count(_ test: (Int) -> Bool) -> Int { codes.filter(test).count }
        let wet = count { (51...67).contains($0) || (80...82).contains($0) }
        if count({ $0 >= 95 }) > 0 { return "stormy" }
        if count({ (71...77).contains($0) || $0 == 85 || $0 == 86 }) >= 2 { return "snowy" }
        if Double(wet) >= n / 2 { return "rainy" }
        if Double(count { $0 == 45 || $0 == 48 }) >= n / 2 { return "foggy" }
        let cloud = codes.reduce(0.0) { $0 + ($1 <= 1 ? 0 : $1 == 2 ? 0.5 : 1) } / n
        let base = cloud < 0.3 ? "sunny" : cloud < 0.7 ? "partly cloudy" : "cloudy"
        return wet > 0 ? base + " with a few showers" : base
    }

    static func wetsuit(_ sea: Double) -> String {
        sea >= 23 ? "boardshorts" : sea >= 20 ? "a shorty or 2 mm" : sea >= 17 ? "a 3/2 wetsuit"
            : sea >= 14 ? "a 4/3 wetsuit" : sea >= 11 ? "a 5/4 with boots" : "a 5/4 or 6/5 with boots, gloves and hood"
    }

    static func pushWord(_ energy: Double) -> String {
        energy < 2 ? "almost no push" : energy < 6 ? "weak" : energy < 15 ? "a decent push"
            : energy < 40 ? "plenty of push" : "a lot of power"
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
        let wh = hrs.map { sea[$0].height }.median
        let wt = hrs.map { sea[$0].period }.median
        let ws = Int(hrs.map { Double(sea[$0].wind) }.median)
        let got = hrs.map { sea[$0].surf }.median                                     // what actually breaks at the beach
        // an ocean coast's sizes are metres of a 12 s swell: in the same waves as a wind-swell coast they read a fifth smaller
        let scale = ((profile.referencePeriod ?? 8) / 8).squareRoot()
        let open = hrs.map { exposure * info.reach(sea[$0].swellDir) }.median           // how much of the swell the coast lets in

        // the commonest wind of the day; on a tie the one seen first
        var order: [WindKind] = [], tally: [WindKind: Int] = [:]
        for i in hrs {
            if tally[sea[i].kind] == nil { order.append(sea[i].kind) }
            tally[sea[i].kind, default: 0] += 1
        }
        let kind = order.firstMax { Double(tally[$0] ?? 0) } ?? .cross
        func most(_ test: (Int) -> Bool) -> Bool { hrs.filter(test).count * 2 > hrs.count }
        let window = place.window(on: day)

        let tail: String, word: String
        var why = ""
        if bestScore >= 8 { tail = "with very good surf"; word = "very good" }
        else if bestScore >= 6.5 { tail = "with good surf"; word = "good" }
        else if bestScore >= minScore && got < profile.bestLow * 0.5 { tail = "with mild, small surf"; word = "mild" }
        else if bestScore >= minScore { tail = "with surfable waves"; word = "surfable" }
        else if wh < profile.flat { tail = "and flat"; word = "flat"; why = "Too small to surf." }
        else if info.reachTable == nil, most({ Geo.angDiff(sea[$0].swellDir, info.swellFrom) > 100 }) {
            tail = "and flat"; word = "flat"; why = "The waves are moving away from this beach, so nothing arrives."
        }
        else if got < profile.flat && open < 0.6 { tail = "and nearly flat"; word = "nearly flat"; why = "There are waves out at sea, but they pass this beach by." }
        else if got < profile.flat {
            tail = "and nearly flat"; word = "nearly flat"; why = "The waves out at sea are small and too close together to break properly here."
        }
        else if let tooBig = profile.tooBig, got >= tooBig { tail = "and too big"; word = "too big"; why = "Too big and out of control." }
        else if kind == .onshore && ws >= 18 { tail = "and blown out"; word = "blown out"; why = "Strong wind from the sea is wrecking the waves." }
        else if kind == .onshore && ws >= 10 { tail = "and choppy"; word = "choppy"; why = "Wind from the sea makes it bumpy." }
        else if wt < profile.chopPeriod { tail = "with weak wind chop"; word = "weak"; why = "The waves are too close together to have any push." }
        else if kind == .cross && ws >= 14 { tail = "and messy"; word = "messy"; why = "Strong wind along the beach is tearing the waves up." }
        else if let blocked = info.blocked, most({ blocked.contains(sea[$0].swellDir) }) {
            tail = "and mostly blocked"; word = "blocked"; why = "The swell comes from a direction this beach is sheltered from."
        }
        else if got < profile.bestLow * 0.5 { tail = "with mild, small surf"; word = "mild"; why = "Enough for a longboard or a first lesson, not more." }
        else if got < profile.bestLow { tail = "with small waves"; word = "small"; why = "Small, and not quite worth the trip." }
        else { tail = "with so-so waves"; word = "so-so"; why = "The waves and the wind do not line up." }

        let sky = skyOfDay(day.light.map { sea[$0].weather })
        let gone = !isToday && core[day.all.upperBound - 1].time < now      // a day behind us: say what it was like
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: word)

        // the words under it: what to do first, then the waves, the wind and what to wear, with the numbers in brackets
        let at = clock.hhmm(core[best].time), points = "(\(Num.short(bestScore))/10)"
        let verdict: String
        if let window, gone {
            verdict = "The good hours were \(clock.hhmm(window.start)) to \(clock.hhmm(window.end)) (\(Num.short(window.best))/10)."
        } else if gone {
            verdict = (bestScore >= minScore ? "" : why + " ") + "The best hour was around \(at) \(points)."
        } else if let window {
            verdict = "Go between \(clock.hhmm(window.start)) and \(clock.hhmm(window.end)), that is when it is best (\(Num.short(window.best))/10)."
        } else if bestScore >= minScore {
            verdict = "Rideable around \(at) \(points), but only for a short while."
        } else {
            verdict = why + (bestScore >= 3 ? " Your best chance is around \(at) \(points)." : "")
        }

        let size = got * scale
        let high = size < 0.3 ? "about ankle high" : size < 0.6 ? "about knee high" : size < 1 ? "about waist high"
            : size < 1.4 ? "about chest high" : size < 1.9 ? "about head high" : size < 2.8 ? "overhead" : "well overhead"
        let seconds = Num.int(wt)
        let gap = wt < profile.chopPeriod ? "close together and weak (every \(seconds) s)"
            : wt < profile.swellPeriod ? "with a fair gap between them (\(seconds) s)"
            : "far apart and powerful (every \(seconds) s)"
        let waves: String
        if got < profile.flat && wh >= profile.flat {
            waves = open < 0.6 ? "Hardly anything reaches the beach, though it is \(Num.one(wh)) m out at sea."
                : "Hardly anything breaks at the beach: it is \(Num.one(wh)) m out at sea, but only \(seconds) s apart."
        } else {
            let where_ = abs(got - wh) > 0.2 * wh ? "at the beach (\(Num.one(wh)) m out at sea)" : "(\(Num.one(wh)) m)"
            waves = "Waves \(high) \(where_)\(word == "weak" ? "" : ", " + gap)."      // "weak" already said why
        }
        let wind: String
        if ws < 5 {
            wind = "Hardly any wind, so the water is smooth."
        } else if kind == .offshore {
            wind = "Wind from the land (\(ws) kn): the good kind, it keeps the waves clean\(ws > 20 ? ", but this strong it is hard work" : "")."
        } else if kind == .cross {
            wind = "Wind along the beach (\(ws) kn)\(ws < 8 ? ", too light to matter" : ws < 14 ? ", a little bumpy" : ", which roughs the waves up")."
        } else {
            wind = "Wind from the sea (\(ws) kn)\(ws < 6 ? ", too light to hurt" : ws < 12 ? ", which makes the waves bumpy" : ", which makes a mess of the waves")."
        }
        let airs = day.light.compactMap { sea[$0].air }, seas = day.all.compactMap { sea[$0].sea }
        let airTop = airs.max()
        let air = airTop.map { Num.short($0) }
        let water = seas.isEmpty ? nil : Optional(Num.int(seas.median))

        // What to take is judged on the hours you would be out: the day's window, else the best hour and the ones
        // beside it. The wind is split into what blows from the sea, along the beach and from the land.
        let bestAt = hrs.firstIndex(of: best) ?? 0
        let inWindow = window.map { w in hrs.filter { w.contains(core[$0].time) } } ?? []
        let out = inWindow.isEmpty ? Array(hrs[max(0, bestAt - 1)..<min(hrs.count, bestAt + 2)]) : inWindow
        func mid(_ value: (Int) -> Double) -> Double { out.map(value).median }
        let parts = out.map { windParts(speed: Double(sea[$0].wind), from: sea[$0].windDir, facing: info.facing) }
        var gear: [String: Double] = [
            "size": mid { sea[$0].surf } * scale, "period": mid { sea[$0].period }, "wind": mid { Double(sea[$0].wind) },
            "onshore": parts.map(\.onshore).median, "cross": parts.map(\.cross).median, "offshore": parts.map(\.offshore).median,
            "sun": sky.contains("sunny") ? 1 : sky.contains("partly") ? 0.5 : 0,
        ]
        if let water { gear["water"] = Double(water) }
        let outAirs = out.compactMap { sea[$0].air }
        if let outAir = outAirs.isEmpty ? airTop : outAirs.median { gear["air"] = outAir }
        var gearWhen = "around \(at)"
        if let window, !inWindow.isEmpty { gearWhen = "\(clock.hhmm(window.start)) to \(clock.hhmm(window.end))" }

        var wear = ""
        if let water {
            wear = (air.map { "Air up to \($0) °C, w" } ?? "W") + "ater \(water) °C" + (gone ? "." : ": wear \(suitWords(gear, suit)).")
        } else if let air {
            wear = "Air up to \(air) °C."
        }
        let more = [verdict, waves, wind, wear].filter { !$0.isEmpty }.joined(separator: " ")
        let chop = kind == .onshore && ws >= 10 ? (ws >= 18 ? 2 : 1) : 0
        return DaySay(head: head, more: more,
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
        if count({ info.hours[$0].kind == .storm }) * 2 >= n { return "stormy" }
        if raining * 2 >= n { return "rainy" }
        if snowing * 2 >= n { return "snowy" }
        if count({ info.hours[$0].kind == .fog }) * 2 >= n { return "foggy" }
        let covers = hrs.compactMap { info.hours[$0].cloud }.map(Double.init)
        let cloud = covers.isEmpty ? 60 : covers.median
        let base = cloud < 30 ? "sunny" : cloud < 70 ? "partly cloudy" : "cloudy"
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
        let window = place.window(on: day)
        let sky = skiSkyOfDay(place, info, day.light)

        let tail: String, word: String
        var why = ""
        if bestScore >= 8 { tail = fresh >= 10 ? "with fresh powder" : "with great skiing"; word = "great" }
        else if bestScore >= 6.5 { tail = fresh >= 10 ? "with fresh snow" : "with good skiing"; word = "good" }
        else if bestScore >= minScore { tail = "with decent skiing"; word = "decent" }
        else if rain >= 1 { tail = "and wet on the slopes"; word = "wet"; why = "Rain on the snow: heavy and wet, and icy once it freezes again." }
        else if gust >= 70 {
            tail = sky.contains("stormy") ? "with wild wind" : "and stormy"; word = "stormy"
            why = "Gusts up to \(gust) km/h: the upper lifts will probably stop."
        }
        else if most({ snowHours[$0].kind == .thin }) {
            tail = "with hardly any snow"; word = "thin"
            why = "The weather model sees almost no snow up here. Only runs on machine-made snow will be open, if any."
        }
        else if most({ snowHours[$0].kind == .fog }) { tail = "and flat light"; word = "foggy"; why = "Fog most of the day: you cannot see the bumps." }
        else if ws >= 30 { tail = "and windy"; word = "windy"; why = "Windy: cold on the lifts, and the top ones may close." }
        else if feels < -25 { tail = "and bitterly cold"; word = "bitter"; why = "Bitterly cold with the wind: short runs, cover your face." }
        else if temp >= 6 { tail = "and slushy"; word = "slushy"; why = "Warm: the snow turns soft and heavy by midday. Go early." }
        else {
            tail = sky.contains("sunny") ? "but nothing special" : "and grey"; word = "so-so"
            why = "Not much sun: fine for laps on groomed runs, nothing special."
        }

        let gone = !isToday && core[day.all.upperBound - 1].time < now
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: word)

        let at = clock.hhmm(core[best].time), points = "(\(Num.short(bestScore))/10)"
        var allDay = false
        if let window, let first = day.light.first, let last = day.light.last {
            allDay = window.start <= core[first].time && window.end >= core[last].end
        }
        let verdict: String
        if let window, gone {
            verdict = "The good hours were \(clock.hhmm(window.start)) to \(clock.hhmm(window.end)) (\(Num.short(window.best))/10)."
        } else if gone {
            verdict = (bestScore >= minScore ? "" : why + " ") + "The best hour was around \(at) \(points)."
        } else if let window, allDay {
            verdict = "Good from the first lift to the last (\(Num.short(window.best))/10)."
        } else if let window {
            verdict = "Go between \(clock.hhmm(window.start)) and \(clock.hhmm(window.end)), that is when it is best (\(Num.short(window.best))/10)."
        } else if bestScore >= minScore {
            verdict = "Worth it around \(at) \(points), but only for a short while."
        } else {
            verdict = why + (bestScore >= 3 ? " Your best chance is around \(at) \(points)." : "")
        }
        let snow = (fresh >= 2 ? "\(fresh) cm of new snow" : "No new snow")
            + (depth.map { ", about \(Num.short($0)) cm on the ground." } ?? ".")
            + (!gone && during >= 3 ? " More falls during the day." : "")
        let air = ws < 15 ? "Light wind (\(ws) km/h)." : ws < 30 ? "A breeze (\(ws) km/h, gusts \(gust))."
            : "Strong wind (\(ws) km/h, gusts \(gust)): the top lifts may stop."
        let low = temp + 0.0065 * Double(info.elevation - info.base)
        let cold = "\(Num.minus(temp)) °C at \(info.elevation) m, about \(Num.minus(low)) °C at the bottom"
            + (feels <= -18 ? "; it feels like \(Num.minus(feels)) °C" : "") + "."
        var wet = ""
        if during + rain >= 1, let freezing {
            wet = freezing - 300 > Double(info.base)
                ? " Rain below about \(Num.int((freezing - 300) / 100) * 100) m." : " Snow all the way down."
        }
        let scene = SkiScene(sky: sky, depth: depth, fresh: Double(fresh), windy: ws >= 25 || gust >= 55,
                             rain: rain >= 1, snowing: during >= 1 && !gone)
        // the light for the goggles: the share of clear sky, cut down to a fifth in fog or steady snowfall
        let covers = hrs.compactMap { snowHours[$0].cloud }.map(Double.init)
        let cloud = covers.isEmpty ? 60 : covers.median
        var gear: [String: Double] = [
            "fresh": Double(fresh), "temp": temp, "feels": Double(feels), "gust": Double(gust), "rain": rain,
            "bright": sky.contains("foggy") || during >= 3 ? min(20, 100 - cloud) : 100 - cloud,
        ]
        if let depth { gear["depth"] = depth }
        return DaySay(head: head, more: [verdict, snow, air, cold + wet].joined(separator: " "), scene: .ski(scene),
                      gear: gear, gearWhen: "lift hours", gearPoor: bestScore < minScore)
    }
}

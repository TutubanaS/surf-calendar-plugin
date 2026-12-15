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
        if bestScore >= 8 { tail = tr("with very good surf"); word = key("very good") }
        else if bestScore >= 6.5 { tail = tr("with good surf"); word = key("good") }
        else if bestScore >= minScore && got < profile.bestLow * 0.5 { tail = tr("with mild, small surf"); word = key("mild") }
        else if bestScore >= minScore { tail = tr("with surfable waves"); word = key("surfable") }
        else if wh < profile.flat { tail = tr("and flat"); word = key("flat"); why = tr("Too small to surf.") }
        else if info.reachTable == nil, most({ Geo.angDiff(sea[$0].swellDir, info.swellFrom) > 100 }) {
            tail = tr("and flat"); word = key("flat"); why = tr("The waves are moving away from this beach, so nothing arrives.")
        }
        else if got < profile.flat && open < 0.6 { tail = tr("and nearly flat"); word = key("nearly flat"); why = tr("There are waves out at sea, but they pass this beach by.") }
        else if got < profile.flat {
            tail = tr("and nearly flat"); word = key("nearly flat"); why = tr("The waves out at sea are small and too close together to break properly here.")
        }
        else if let tooBig = profile.tooBig, got >= tooBig { tail = tr("and too big"); word = key("too big"); why = tr("Too big and out of control.") }
        else if kind == .onshore && ws >= 18 { tail = tr("and blown out"); word = key("blown out"); why = tr("Strong wind from the sea is wrecking the waves.") }
        else if kind == .onshore && ws >= 10 { tail = tr("and choppy"); word = key("choppy"); why = tr("Wind from the sea makes it bumpy.") }
        else if wt < profile.chopPeriod { tail = tr("with weak wind chop"); word = key("weak"); why = tr("The waves are too close together to have any push.") }
        else if kind == .cross && ws >= 14 { tail = tr("and messy"); word = key("messy"); why = tr("Strong wind along the beach is tearing the waves up.") }
        else if let blocked = info.blocked, most({ blocked.contains(sea[$0].swellDir) }) {
            tail = tr("and mostly blocked"); word = key("blocked"); why = tr("The swell comes from a direction this beach is sheltered from.")
        }
        else if got < profile.bestLow * 0.5 { tail = tr("with mild, small surf"); word = key("mild"); why = tr("Enough for a longboard or a first lesson, not more.") }
        else if got < profile.bestLow { tail = tr("with small waves"); word = key("small"); why = tr("Small, and not quite worth the trip.") }
        else { tail = tr("with so-so waves"); word = key("so-so"); why = tr("The waves and the wind do not line up.") }

        let sky = skyOfDay(day.light.map { sea[$0].weather })
        let gone = !isToday && core[day.all.upperBound - 1].time < now      // a day behind us: say what it was like
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: tr(word: word))

        // the words under it: what to do first, then the waves, the wind and what to wear, with the numbers in brackets
        let at = clock.hhmm(core[best].time), points = "(\(Num.short(bestScore))/10)"
        let verdict: String
        if let window, gone {
            verdict = tr("The good hours were \(clock.hhmm(window.start)) to \(clock.hhmm(window.end)) (\(Num.short(window.best))/10).")
        } else if gone {
            let was = tr("The best hour was around \(at) \(points).")
            verdict = bestScore >= minScore ? was : why + " " + was
        } else if let window {
            verdict = tr("Go between \(clock.hhmm(window.start)) and \(clock.hhmm(window.end)), that is when it is best (\(Num.short(window.best))/10).")
        } else if bestScore >= minScore {
            verdict = tr("Rideable around \(at) \(points), but only for a short while.")
        } else {
            verdict = bestScore >= 3 ? why + " " + tr("Your best chance is around \(at) \(points).") : why
        }

        let size = got * scale
        let high = size < 0.3 ? tr("about ankle high") : size < 0.6 ? tr("about knee high") : size < 1 ? tr("about waist high")
            : size < 1.4 ? tr("about chest high") : size < 1.9 ? tr("about head high") : size < 2.8 ? tr("overhead") : tr("well overhead")
        let seconds = Num.int(wt)
        let gap = wt < profile.chopPeriod ? tr("close together and weak (every \(seconds) s)")
            : wt < profile.swellPeriod ? tr("with a fair gap between them (\(seconds) s)")
            : tr("far apart and powerful (every \(seconds) s)")
        let waves: String
        if got < profile.flat && wh >= profile.flat {
            waves = open < 0.6 ? tr("Hardly anything reaches the beach, though it is \(Num.one(wh)) m out at sea.")
                : tr("Hardly anything breaks at the beach: it is \(Num.one(wh)) m out at sea, but only \(seconds) s apart.")
        } else {
            let where_ = abs(got - wh) > 0.2 * wh ? tr("at the beach (\(Num.one(wh)) m out at sea)") : "(\(Num.one(wh)) m)"
            waves = word == "weak" ? tr("Waves \(high) \(where_).") : tr("Waves \(high) \(where_), \(gap).")      // "weak" already said why
        }
        let wind: String
        if ws < 5 {
            wind = tr("Hardly any wind, so the water is smooth.")
        } else if kind == .offshore {
            wind = ws > 20 ? tr("Wind from the land (\(ws) kn): the good kind, it keeps the waves clean, but this strong it is hard work.")
                : tr("Wind from the land (\(ws) kn): the good kind, it keeps the waves clean.")
        } else if kind == .cross {
            wind = ws < 8 ? tr("Wind along the beach (\(ws) kn), too light to matter.")
                : ws < 14 ? tr("Wind along the beach (\(ws) kn), a little bumpy.") : tr("Wind along the beach (\(ws) kn), which roughs the waves up.")
        } else {
            wind = ws < 6 ? tr("Wind from the sea (\(ws) kn), too light to hurt.")
                : ws < 12 ? tr("Wind from the sea (\(ws) kn), which makes the waves bumpy.") : tr("Wind from the sea (\(ws) kn), which makes a mess of the waves.")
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
        var gearWhen = tr("around \(at)")
        if let window, !inWindow.isEmpty { gearWhen = tr("\(clock.hhmm(window.start)) to \(clock.hhmm(window.end))") }

        var wear = ""
        if let water {
            let suit = gone ? "" : suitWords(gear, suit)
            switch (air, gone) {
            case (let air?, false): wear = tr("Air up to \(air) °C, water \(water) °C: wear \(suit).")
            case (let air?, true): wear = tr("Air up to \(air) °C, water \(water) °C.")
            case (nil, false): wear = tr("Water \(water) °C: wear \(suit).")
            case (nil, true): wear = tr("Water \(water) °C.")
            }
        } else if let air {
            wear = tr("Air up to \(air) °C.")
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
        let window = place.window(on: day)
        let sky = skiSkyOfDay(place, info, day.light)

        let tail: String, word: String
        var why = ""
        if bestScore >= 8 { tail = fresh >= 10 ? tr("with fresh powder") : tr("with great skiing"); word = key("great") }
        else if bestScore >= 6.5 { tail = fresh >= 10 ? tr("with fresh snow") : tr("with good skiing"); word = key("good") }
        else if bestScore >= minScore { tail = tr("with decent skiing"); word = key("decent") }
        else if rain >= 1 { tail = tr("and wet on the slopes"); word = key("wet"); why = tr("Rain on the snow: heavy and wet, and icy once it freezes again.") }
        else if gust >= 70 {
            tail = sky.contains("stormy") ? tr("with wild wind") : tr("and stormy"); word = key("stormy")
            why = tr("Gusts up to \(gust) km/h: the upper lifts will probably stop.")
        }
        else if most({ snowHours[$0].kind == .thin }) {
            tail = tr("with hardly any snow"); word = key("thin")
            why = tr("The weather model sees almost no snow up here. Only runs on machine-made snow will be open, if any.")
        }
        else if most({ snowHours[$0].kind == .fog }) { tail = tr("and flat light"); word = key("foggy"); why = tr("Fog most of the day: you cannot see the bumps.") }
        else if ws >= 30 { tail = tr("and windy"); word = key("windy"); why = tr("Windy: cold on the lifts, and the top ones may close.") }
        else if feels < -25 { tail = tr("and bitterly cold"); word = key("bitter"); why = tr("Bitterly cold with the wind: short runs, cover your face.") }
        else if temp >= 6 { tail = tr("and slushy"); word = key("slushy"); why = tr("Warm: the snow turns soft and heavy by midday. Go early.") }
        else {
            tail = sky.contains("sunny") ? tr("but nothing special") : tr("and grey"); word = key("so-so")
            why = tr("Not much sun: fine for laps on groomed runs, nothing special.")
        }

        let gone = !isToday && core[day.all.upperBound - 1].time < now
        let head = headline(subject: subject(place, day: day, now: now, done: done, gone: gone), sky: sky, tail: tail, word: tr(word: word))

        let at = clock.hhmm(core[best].time), points = "(\(Num.short(bestScore))/10)"
        var allDay = false
        if let window, let first = day.light.first, let last = day.light.last {
            allDay = window.start <= core[first].time && window.end >= core[last].end
        }
        let verdict: String
        if let window, gone {
            verdict = tr("The good hours were \(clock.hhmm(window.start)) to \(clock.hhmm(window.end)) (\(Num.short(window.best))/10).")
        } else if gone {
            let was = tr("The best hour was around \(at) \(points).")
            verdict = bestScore >= minScore ? was : why + " " + was
        } else if let window, allDay {
            verdict = tr("Good from the first lift to the last (\(Num.short(window.best))/10).")
        } else if let window {
            verdict = tr("Go between \(clock.hhmm(window.start)) and \(clock.hhmm(window.end)), that is when it is best (\(Num.short(window.best))/10).")
        } else if bestScore >= minScore {
            verdict = tr("Worth it around \(at) \(points), but only for a short while.")
        } else {
            verdict = bestScore >= 3 ? why + " " + tr("Your best chance is around \(at) \(points).") : why
        }
        var snow: String
        switch (fresh >= 2, depth) {
        case (true, let depth?): snow = tr("\(fresh) cm of new snow, about \(Num.short(depth)) cm on the ground.")
        case (true, nil): snow = tr("\(fresh) cm of new snow.")
        case (false, let depth?): snow = tr("No new snow, about \(Num.short(depth)) cm on the ground.")
        case (false, nil): snow = tr("No new snow.")
        }
        if !gone && during >= 3 { snow += " " + tr("More falls during the day.") }
        let air = ws < 15 ? tr("Light wind (\(ws) km/h).") : ws < 30 ? tr("A breeze (\(ws) km/h, gusts \(gust)).")
            : tr("Strong wind (\(ws) km/h, gusts \(gust)): the top lifts may stop.")
        let low = temp + 0.0065 * Double(info.elevation - info.base)
        let cold = feels <= -18
            ? tr("\(Num.minus(temp)) °C at \(info.elevation) m, about \(Num.minus(low)) °C at the bottom; it feels like \(Num.minus(feels)) °C.")
            : tr("\(Num.minus(temp)) °C at \(info.elevation) m, about \(Num.minus(low)) °C at the bottom.")
        var wet = ""
        if during + rain >= 1, let freezing {
            wet = " " + (freezing - 300 > Double(info.base)
                ? tr("Rain below about \(Num.int((freezing - 300) / 100) * 100) m.") : tr("Snow all the way down."))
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
                      gear: gear, gearWhen: tr("lift hours"), gearPoor: bestScore < minScore)
    }
}

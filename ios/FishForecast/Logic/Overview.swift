import Foundation

/// The stretch of time a list is ranked for: the page's "When" picker.
enum When: String, CaseIterable, Sendable, Identifiable {
    /// In the picker's order. The raw values are the page's own (`WHENS`), and what `-when` takes.
    case today, threeDays = "3days", fiveDays = "5days", sevenDays = "7days", weekend, week, all

    var id: String { rawValue }

    /// On the picker, a row of seven: the page's "Next 3 days" is "3 days" here.
    var title: String {
        switch self {
        case .today: tr("Today")
        case .threeDays: tr("3 days")
        case .fiveDays: tr("5 days")
        case .sevenDays: tr("7 days")
        case .weekend: tr("Weekend")
        case .week: tr("Week")
        case .all: tr("2 weeks")
        }
    }

    /// In a sentence: "No forecast for this weekend".
    var phrase: String {
        switch self {
        case .today: tr("today")
        case .threeDays: tr("in the next 3 days")
        case .fiveDays: tr("in the next 5 days")
        case .sevenDays: tr("in the next 7 days")
        case .weekend: tr("this weekend")
        case .week: tr("this week")
        case .all: tr("in the next 2 weeks")
        }
    }

    /// In a list row of a place the stretch is not in the forecast for.
    var nothing: String {
        switch self {
        case .today: tr("No forecast for today")
        case .threeDays: tr("No forecast for in the next 3 days")
        case .fiveDays: tr("No forecast for in the next 5 days")
        case .sevenDays: tr("No forecast for in the next 7 days")
        case .weekend: tr("No forecast for this weekend")
        case .week: tr("No forecast for this week")
        case .all: tr("No forecast for in the next 2 weeks")
        }
    }
}

/// What a list row says about a place for the chosen stretch: its best window there, or failing that
/// its best scored hour. `outlook()` of the page.
struct PlaceSummary: Sendable {
    /// The best scored hour of the stretch (the ones still ahead first).
    let bestIndex: Int?
    /// The best window of the stretch that has not ended yet.
    let window: ForecastWindow?
    /// The number shown in the list: the window's best, or the best hour's. Nil when the stretch is not in the forecast.
    let score: Double?
    /// Sort key: places with a window first, the better the higher.
    let rank: Double
    /// When, and what it will be like: "Today 15:00–17:00" and "1.8m 7s NNW".
    let when: String
    let what: String
    /// The day a tap on the row opens, when the stretch is not the whole forecast.
    let day: Int?

    var line: String { what.isEmpty ? when : "\(when), \(what)" }
    var hasWindow: Bool { window != nil }
}

/// The sentence at the top of a home screen, about the reader's own places.
struct Headline: Sendable, Equatable {
    let title: String
    /// The title as the lines it should break into: the time, then the place.
    let titleLines: [String]
    /// The line under it, in three parts so the score can take its band colour.
    let lead: String
    let score: Double?
    let trail: String
    /// The place the headline is about, if it is about one.
    let target: PlaceRef?
}

enum Overview {
    /// The days of the place's own calendar that a stretch covers, from today on.
    static func days(_ place: Place, in when: When, now: Date) -> ArraySlice<ForecastDay> {
        let days = place.days, today = place.clock.dayNumber(now)
        let ahead = days[(days.firstIndex { $0.id == today } ?? 0)...]
        switch when {
        case .today:
            return ahead.prefix(1)
        case .threeDays:
            // today and the two days after it
            return ahead.prefix(3)
        case .fiveDays:
            return ahead.prefix(5)
        case .sevenDays:
            // a week from today on, whatever the weekday: `week` is the one that ends on its Sunday
            return ahead.prefix(7)
        case .week:
            // today to the coming Sunday (0), the week being Monday to Sunday; on a Sunday that day alone
            guard let sunday = ahead.firstIndex(where: { PlaceClock.weekday($0.id) == 0 }) else { return ahead }
            return ahead[...sunday]
        case .weekend:
            // 6 is Saturday, 0 Sunday: from a Saturday both days, from a Sunday that day alone
            guard let first = ahead.firstIndex(where: { [0, 6].contains(PlaceClock.weekday($0.id)) }) else { return [] }
            return ahead[first...].prefix(PlaceClock.weekday(ahead[first].id) == 6 ? 2 : 1)
        case .all:
            return ahead
        }
    }

    /// The dates a stretch stands for at a place: "Sat 12 – Sun 13", "Mon 21 – Wed 23", "until Sun 20".
    static func span(_ place: Place, in when: When, now: Date) -> String {
        let days = days(place, in: when, now: now)
        guard let first = days.first, let last = days.last else { return tr("not in this forecast") }
        let clock = place.clock, hours = place.hours
        let a = clock.dayLabel(hours[first.all.lowerBound].time), z = clock.dayLabel(hours[last.all.lowerBound].time)
        return when == .all ? tr("until \(z)") : a == z ? a : "\(a) – \(z)"
    }

    static func summarize(_ place: Place, in when: When = .all, now: Date) -> PlaceSummary {
        let hours = place.hours, clock = place.clock
        let days = days(place, in: when, now: now)
        guard let first = days.first, let last = days.last else {
            return PlaceSummary(bestIndex: nil, window: nil, score: nil, rank: -1, when: when.nothing, what: "", day: nil)
        }
        let from = hours[first.all.lowerBound].time, to = hours[last.all.upperBound - 1].end
        // the best window that touches the stretch; the earlier one of two equally good
        let window = place.windows.filter { $0.end > now && $0.start < to && $0.end > from }
            .min { $0.best != $1.best ? $0.best > $1.best : $0.start < $1.start }
        let light = days.flatMap(\.light)
        let left = light.filter { hours[$0].time.addingTimeInterval(3_600) > now }
        let best = (left.isEmpty ? light : left).firstMax { hours[$0].score }
        let at = window?.start ?? best.map { hours[$0].time }
        let day = at.flatMap { at in
            days.first { at >= hours[$0.all.lowerBound].time && at <= hours[$0.all.upperBound - 1].time } ?? first
        }

        var whenText = when.nothing, what = ""
        if let window {
            whenText = "\(clock.dayName(window.start, now: now)) \(clock.hhmm(window.start))–\(clock.hhmm(window.end))"
            what = conditions(place, window).first
        } else if let best {
            let time = hours[best].time
            whenText = "\(clock.dayName(time, now: now)) \(clock.hhmm(time))"
            switch place.kind {
            case .surf(let info):
                let h = info.hours[best]
                let wind = said(h.kind)
                what = tr("\(Num.one(h.height)) m at \(Num.int(h.period)) s, \(wind)")
            case .ski(let info):
                let h = info.hours[best]
                let sky = tr(word: h.kind.word)
                what = tr("\(h.fresh) cm new, \(sky)")
            }
        }
        let score = window?.best ?? best.map { hours[$0].score }
        return PlaceSummary(bestIndex: best, window: window, score: score,
                            rank: window.map { 100 + $0.best } ?? score ?? -1,
                            when: whenText, what: what, day: day?.id)
    }

    /// A window in a few words: all of them for the headline, the first for a list row. In English they are the
    /// bot's own summary (`cond`: "1.4m 8s NW, 7kn ESE", "20 cm new snow, sunny, -6°C"), which the page shows
    /// too. A surf summary is numbers, units and compass points, the same in every language. A ski summary has
    /// English words in it, so in another language it is told again from the window's best hour, the way
    /// `ski_conditions()` of `surfwindows.py` tells it.
    static func conditions(_ place: Place, _ window: ForecastWindow) -> (first: String, all: String) {
        let written = (first: window.cond.split(separator: ",").first.map(String.init) ?? window.cond, all: window.cond)
        guard Lang.code != "en", case .ski(let info) = place.kind else { return written }
        let hours = place.hours
        guard let top = hours.indices.filter({ hours[$0].isDay && window.contains(hours[$0].time) }).firstMax(by: { hours[$0].score }) else {
            return written
        }
        let h = info.hours[top]
        let snow = h.fresh >= 2 ? tr("\(h.fresh) cm new snow") : h.depth.map { tr("\($0) cm of snow") } ?? tr("no new snow")
        let sky: String
        switch ScoreStory.sky(h, fogBelow: info.rules?.fogBelow ?? 1_000) {
        case "clear": sky = tr("sunny")
        case "partly": sky = tr("sun and cloud")
        case "snow": sky = tr("snowing")
        case "fog": sky = tr("fog")
        default: sky = tr("grey")
        }
        return (snow, tr("\(snow), \(sky), \(Num.minus(h.temp)) °C"))
    }

    /// The wind in a word, as the data files have it: "offshore", "cross".
    private static func said(_ kind: WindKind) -> String {
        switch kind {
        case .offshore: tr("offshore")
        case .onshore: tr("onshore")
        case .cross: tr("cross")
        case .glassy: tr("glassy")
        }
    }

    /// The best scored hour still ahead in the whole forecast, for the headline's "closest call".
    static func bestAhead(_ place: Place, now: Date, until: Date? = nil) -> Int {
        let hours = place.hours
        let light = hours.indices.filter { hours[$0].isDay }
        let ahead = light.filter { index in
            hours[index].time.addingTimeInterval(3_600) > now && (until.map { hours[index].time < $0 } ?? true)
        }
        let pool = !ahead.isEmpty ? ahead : !light.isEmpty ? light : Array(hours.indices)
        return pool.firstMax { hours[$0].score } ?? 0
    }

    /// Best first; places with a window ahead of all others; names break ties.
    static func ranked(_ places: [Place], summaries: [String: PlaceSummary]) -> [Place] {
        places.sorted { a, b in
            let ra = summaries[a.id]?.rank ?? 0, rb = summaries[b.id]?.rank ?? 0
            return ra != rb ? ra > rb : a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    /// `within` is how many days ahead the reader wants the headline to look, when not the whole forecast:
    /// the far end of a forecast rarely holds, and a window there is not news yet.
    /// `best` leads with the best window in that time instead of the next one.
    static func headline(_ data: Dataset, mine: [Place], now: Date, within: Int? = nil, best: Bool = false) -> Headline {
        let world = data.world
        let until = within.map { now.addingTimeInterval(Double($0) * 86_400) }
        guard !mine.isEmpty else {
            let words = world == .ski ? tr("Pick your resorts.") : tr("Pick your spots.")
            return Headline(title: words, titleLines: [words],
                            lead: world == .ski ? tr("Star the resorts you ride. This headline will then tell you when they are worth the trip.")
                                : tr("Star the spots you surf. This headline will then tell you when they are worth the trip."),
                            score: nil, trail: "", target: nil)
        }
        var coming: [(place: Place, window: ForecastWindow)] = []
        for place in mine {
            for window in place.windows where window.end > now && (until.map { window.start < $0 } ?? true) { coming.append((place, window)) }
        }
        coming.sort { best && $0.window.best != $1.window.best ? $0.window.best > $1.window.best : $0.window.start < $1.window.start }

        if let first = coming.first {
            let place = first.place, w = first.window, clock = place.clock, more = coming.count - 1
            let words = conditions(place, w).all
            var trail = tr(" with \(words).")
            if more > 0 {
                switch (world, more > 1) {
                case (.ski, true): trail += " " + tr("\(more) more good stretches at your resorts.")
                case (.ski, false): trail += " " + tr("\(more) more good stretch at your resorts.")
                case (.surf, true): trail += " " + tr("\(more) more windows at your spots.")
                case (.surf, false): trail += " " + tr("\(more) more window at your spots.")
                }
            }
            let when = "\(clock.dayName(w.start, now: now)) \(clock.hhmm(w.start))–\(clock.hhmm(w.end))"
            return Headline(title: tr("\(when) at \(place.name)."), titleLines: [when, tr("at \(place.name).")],
                            lead: tr("Peaks at "), score: w.best, trail: trail, target: place.ref)
        }

        let nothing = tr("Nothing worth the trip in the next \(within ?? data.forecastDays) days.")
        let closest = mine.map { (place: $0, best: bestAhead($0, now: now, until: until)) }
        guard let (place, best) = closest.firstMax(by: { $0.place.hours[$0.best].score }) else {
            return Headline(title: nothing, titleLines: [nothing], lead: "", score: nil, trail: "", target: nil)
        }
        let hour = place.hours[best], clock = place.clock
        let detail: String
        switch place.kind {
        case .surf(let info):
            let h = info.hours[best], wind = said(h.kind)
            detail = tr(" with \(Num.one(h.height)) m at \(Num.int(h.period)) s and \(h.wind) kn \(wind) wind.")
        case .ski(let info):
            let h = info.hours[best], sky = tr(word: h.kind.word)
            detail = tr(" with \(h.fresh) cm of new snow, \(sky) and \(Num.minus(h.temp)) °C.")
        }
        return Headline(title: nothing, titleLines: [nothing],
                        lead: tr("Closest call: \(place.name), \(clock.dayName(hour.time, now: now, lower: true)) \(clock.hhmm(hour.time)), "),
                        score: hour.score, trail: detail, target: place.ref)
    }

    /// The headline for the list on screen: the best window among its places in the time the card looks at
    /// (or the next one, with `soonest`), with a word on how good that is. Without a window it is the best
    /// hour there is, said as what it is: the card is never an empty "nothing". `name` is how the list is
    /// spoken of: "your spots", "Portugal", a list's own name.
    static func headline(_ data: Dataset, among places: [Place], name: String, own: Bool, now: Date, within: Int?,
                         soonest: Bool = false) -> Headline {
        let world = data.world
        let until = within.map { now.addingTimeInterval(Double($0) * 86_400) }
        let single = places.count == 1
        guard !places.isEmpty else {
            let words = !own ? tr("Nothing in \(name) yet.") : world == .ski ? tr("Pick your resorts.") : tr("Pick your spots.")
            let lead: String
            switch (own, world) {
            case (true, .ski): lead = tr("Star the resorts you ride. This card will then tell you when they are worth the trip.")
            case (true, .surf): lead = tr("Star the spots you surf. This card will then tell you when they are worth the trip.")
            case (false, .ski): lead = tr("Add resorts to this list and this card will tell you when they are worth the trip.")
            case (false, .surf): lead = tr("Add spots to this list and this card will tell you when they are worth the trip.")
            }
            return Headline(title: words, titleLines: [words], lead: lead, score: nil, trail: "", target: nil)
        }
        var coming: [(place: Place, window: ForecastWindow)] = []
        for place in places {
            for window in place.windows where window.end > now && (until.map { window.start < $0 } ?? true) { coming.append((place, window)) }
        }
        coming.sort { !soonest && $0.window.best != $1.window.best ? $0.window.best > $1.window.best : $0.window.start < $1.window.start }
        if let first = coming.first {
            let place = first.place, w = first.window, clock = place.clock, more = coming.count - 1
            let word = w.best >= 8 ? tr("This could be very good.") : w.best >= 6.5 ? tr("A good one.") : tr("A modest one, the pick of a quiet spell.")
            var trail = ". \(word)"
            if more > 0 {
                switch (world, more > 1, single) {
                case (.ski, true, true): trail += " " + tr("\(more) more good stretches here.")
                case (.ski, true, false): trail += " " + tr("\(more) more good stretches there.")
                case (.ski, false, true): trail += " " + tr("\(more) more good stretch here.")
                case (.ski, false, false): trail += " " + tr("\(more) more good stretch there.")
                case (.surf, true, true): trail += " " + tr("\(more) more windows here.")
                case (.surf, true, false): trail += " " + tr("\(more) more windows there.")
                case (.surf, false, true): trail += " " + tr("\(more) more window here.")
                case (.surf, false, false): trail += " " + tr("\(more) more window there.")
                }
            }
            let when = "\(clock.dayName(w.start, now: now)) \(clock.hhmm(w.start))–\(clock.hhmm(w.end))"
            let lead: String
            if single { lead = tr("Peaks at ") }
            else if soonest { lead = own ? tr("Next at \(name): ") : tr("Next in \(name): ") }
            else { lead = own ? tr("The best at \(name): ") : tr("The best in \(name): ") }
            return Headline(title: tr("\(when) at \(place.name)."), titleLines: [when, tr("at \(place.name).")],
                            lead: lead, score: w.best, trail: trail, target: place.ref)
        }
        // no window in that time: the best hour there is, as a headline like any other
        guard let (place, best) = places.map({ (place: $0, best: bestAhead($0, now: now, until: until)) }).firstMax(by: { $0.place.hours[$0.best].score }) else {
            let words = tr("The forecast is on its way.")
            return Headline(title: words, titleLines: [words], lead: "", score: nil, trail: "", target: nil)
        }
        let hour = place.hours[best], clock = place.clock
        let when = "\(clock.dayName(hour.time, now: now)) \(clock.hhmm(hour.time))"
        let lead = single ? tr("The best we have here: ") : own ? tr("The best we have at \(name): ") : tr("The best we have in \(name): ")
        return Headline(title: tr("\(when) at \(place.name)."), titleLines: [when, tr("at \(place.name).")],
                        lead: lead, score: hour.score,
                        trail: ". " + tr("A quiet spell, and this is the pick of it."), target: place.ref)
    }

    /// "Fri 11 Dec, 06:02", in the reader's own time zone.
    static func stamp(_ date: Date) -> String {
        let clock = PlaceClock.device
        return "\(clock.dateLabel(date)), \(clock.hhmm(date))"
    }

    static func updated(_ date: Date) -> String {
        let at = stamp(date)
        return tr("Updated \(at)")
    }
}

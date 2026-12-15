import Foundation

/// `docs/today.json`: every place's coming days in one line each, written by the bot for the widget.
/// Only what the widget shows is decoded.
struct TodayFile: Decodable, Sendable {
    let generated: Double
    let minScore: Double
    /// The owner's own places per side ("surf", "ski"): what the widget is about until places are chosen.
    let defaults: [String: [String]]
    let places: [TodayPlace]

    private enum CodingKeys: String, CodingKey {
        case generated, minScore = "min_score", defaults, places
    }

    init(generated: Double, minScore: Double, defaults: [String: [String]], places: [TodayPlace]) {
        self.generated = generated
        self.minScore = minScore
        self.defaults = defaults
        self.places = places
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        generated = try box.decodeIfPresent(Double.self, forKey: .generated) ?? 0
        minScore = try box.decodeIfPresent(Double.self, forKey: .minScore) ?? 5
        defaults = try box.decodeIfPresent([String: [String]].self, forKey: .defaults) ?? [:]
        places = try box.decode([TodayPlace].self, forKey: .places)
    }
}

struct TodayPlace: Decodable, Sendable, Equatable {
    let id: String
    let name: String
    /// "surf" or "ski".
    let world: String
    let country: String
    let tz: String
    /// The place's own local days, in order.
    let days: [TodayDay]

    private enum CodingKeys: String, CodingKey {
        case id, name, world, country, tz, days
    }

    init(id: String, name: String, world: String, country: String = "", tz: String, days: [TodayDay]) {
        self.id = id
        self.name = name
        self.world = world
        self.country = country
        self.tz = tz
        self.days = days
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        world = try box.decode(String.self, forKey: .world)
        country = try box.decodeIfPresent(String.self, forKey: .country) ?? ""
        tz = try box.decodeIfPresent(String.self, forKey: .tz) ?? "GMT"
        days = try box.decodeIfPresent([TodayDay].self, forKey: .days) ?? []
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: tz) ?? .gmt
        return calendar
    }

    /// The local day a moment falls on, written like the file's `d`: "2026-12-16".
    func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(parts.year ?? 0)-\(two(parts.month ?? 0))-\(two(parts.day ?? 0))"
    }

    /// Where today is among `days`. A fresh file has it first, an old copy further on or not at all.
    func index(on date: Date) -> Int? {
        let key = dayKey(date)
        return days.firstIndex { $0.d == key }
    }

    /// "09:00", on the place's own clock.
    func hhmm(_ unix: Double) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: unix))
        let h = parts.hour ?? 0, m = parts.minute ?? 0
        return "\(h < 10 ? "0" : "")\(h):\(m < 10 ? "0" : "")\(m)"
    }

    /// When the local day after the one `date` falls on begins.
    func nextDay(after date: Date) -> Date? {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))
    }
}

struct TodayDay: Decodable, Sendable, Equatable {
    /// "2026-12-16"
    let d: String
    /// The best score of the day and the hour it is reached; nil for a day without scored hours.
    let best: Double?
    let at: Double?
    /// The day's window: start, end, its best score.
    let win: [Double]?
    /// "1.4m 8s NW, 7kn ESE" at the sea, English words on the mountain.
    let say: String?

    init(d: String, best: Double?, at: Double?, win: [Double]? = nil, say: String? = nil) {
        self.d = d
        self.best = best
        self.at = at
        self.win = win
        self.say = say
    }

    var window: (start: Double, end: Double, best: Double)? {
        guard let win, win.count >= 3 else { return nil }
        return (win[0], win[1], win[2])
    }

    /// The score the day is shown with: its window's, else its best hour's (as in the app's morning note).
    var score: Double? { window?.best ?? best }

    /// Monday 0 … Sunday 6, from `d`.
    var weekday: Int? {
        let parts = d.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return nil }
        return (calendar.component(.weekday, from: date) + 5) % 7
    }
}

/// What the widget shows at one moment: one place, its today and the days after.
struct TodayPick: Sendable, Equatable {
    let place: TodayPlace
    /// Where today is in the place's days.
    let index: Int
    let minScore: Double

    var today: TodayDay { place.days[index] }
    var score: Double { today.score ?? 0 }

    /// "09:00–12:00", when the day has a window.
    var window: String? {
        guard let window = today.window else { return nil }
        return "\(place.hhmm(window.start))–\(place.hhmm(window.end))"
    }

    /// "09–12" for a window of whole hours: the line above the lock screen's clock is short.
    var windowShort: String? {
        guard let window = today.window else { return nil }
        let start = place.hhmm(window.start), end = place.hhmm(window.end)
        guard start.hasSuffix(":00"), end.hasSuffix(":00") else { return "\(start)–\(end)" }
        return "\(start.dropLast(3))–\(end.dropLast(3))"
    }

    /// "13:00": the best hour of a day without a window.
    var bestHour: String? { today.at.map(place.hhmm) }

    /// The next days that have a score, three at most.
    var next: [TodayDay] { Array(place.days.dropFirst(index + 1).filter { $0.score != nil }.prefix(3)) }

    /// The link the app opens the place with, `offset` days from today.
    func link(day offset: Int = 0) -> URL? {
        var parts = URLComponents()
        parts.scheme = "fishforecast"
        parts.host = "spot"
        parts.path = "/" + place.id
        parts.queryItems = [URLQueryItem(name: "day", value: String(offset))]
        return parts.url
    }
}

extension TodayFile {
    /// The places the widget chooses among: the chosen ones of that side; without any the owner's own;
    /// without those the whole side.
    func candidates(world: String, chosen: [String]) -> [TodayPlace] {
        let side = places.filter { $0.world == world }
        let named = side.filter { chosen.contains($0.id) }
        if !named.isEmpty { return named }
        let own = defaults[world] ?? []
        let mine = side.filter { own.contains($0.id) }
        return mine.isEmpty ? side : mine
    }

    /// The best of the candidates on their own today, ranked like the app's morning note: a window beats
    /// a lone good hour, then the higher score. Of equals the earlier in the file stays.
    func pick(world: String, chosen: [String], at date: Date) -> TodayPick? {
        var top: TodayPick?
        for place in candidates(world: world, chosen: chosen) {
            guard let index = place.index(on: date), place.days[index].score != nil else { continue }
            let pick = TodayPick(place: place, index: index, minScore: minScore)
            guard let held = top else { top = pick; continue }
            let a = (pick.today.window != nil ? 1 : 0, pick.score), b = (held.today.window != nil ? 1 : 0, held.score)
            if a > b { top = pick }
        }
        return top
    }

    /// The moments the widget has to be drawn anew: now, and every time one of the candidates' own days
    /// begins, for `days` days ahead. In order, without doubles.
    func turns(world: String, chosen: [String], from now: Date, days: Int = 3) -> [Date] {
        var found: Set<Date> = []
        var zones: Set<String> = []
        for place in candidates(world: world, chosen: chosen) where zones.insert(place.tz).inserted {
            var at = now
            for _ in 0..<days {
                guard let next = place.nextDay(after: at) else { break }
                found.insert(next)
                at = next
            }
        }
        return [now] + found.filter { $0 > now }.sorted()
    }
}

extension TodayFile {
    /// One drawing of the widget per turn of the day: what it shows from that moment on. After the first
    /// moment the file has no day for, nothing more is planned: the next fetch brings the days after.
    func frames(world: String, chosen: [String], from now: Date, days: Int = 3) -> [(date: Date, pick: TodayPick?)] {
        var frames: [(date: Date, pick: TodayPick?)] = []
        for date in turns(world: world, chosen: chosen, from: now, days: days) {
            let pick = pick(world: world, chosen: chosen, at: date)
            if pick == nil, !frames.isEmpty { break }
            frames.append((date, pick))
        }
        return frames
    }
}

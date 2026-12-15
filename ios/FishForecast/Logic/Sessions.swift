import Foundation

/// A session the reader really had, kept beside the score the forecast gave that hour. How a session was
/// is the one thing the scoring cannot find out by itself: the two numbers side by side are what it is
/// tuned with. A session stays on the phone and goes to the makers only when the reader sends it.
struct Session: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    let world: World
    /// The place by its id in the data files, and by the name it had: a place can leave the forecast, a
    /// session of the reader's stays.
    let place: String
    let name: String
    /// The place's time zone, in which the hour is shown.
    let zone: String
    /// The start of the forecast hour the reader was out in.
    let hour: Date
    /// The forecast's score for that hour when the session was logged. The past days are scored again with
    /// every run; what counts here is the number the reader had in front of them.
    let forecast: Double
    /// The reader's own score for it, 0 to 10 in halves.
    var mine: Double
    /// A line of their own about it; empty when they left it out.
    var note = ""
    let logged: Date
    /// The numbers the app showed for that hour, as one English line: it travels with the session to
    /// whoever tunes the scoring.
    let shown: String

    var clock: PlaceClock { PlaceClock(identifier: zone) }
}

/// The reader's log of sessions: which hours can be logged, what the log adds up to, and the reports that
/// carry it to the makers.
enum SessionLog {
    /// Two scores this far apart are worth a report of their own, straight from the place's screen.
    static let apart = 2.0

    /// A score as the reader gives it: 0 to 10, in halves.
    static func halves(_ score: Double) -> Double {
        min(10, max(0, Num.round(score * 2) / 2))
    }

    /// A note as it is kept: one line, and short enough to travel in a link.
    static func line(_ note: String) -> String {
        let one = note.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return String(one.prefix(140))
    }

    /// The reader's score in a word. The steps are the ones the scores are coloured by: 5 is where a
    /// window starts, 6.5 is good, 8 is the best there is.
    static func word(_ score: Double) -> String {
        switch score {
        case ..<2: tr("Nothing to ride")
        case ..<4: tr("Not much in it")
        case ..<5: tr("Almost worth it")
        case ..<6.5: tr("Worth going")
        case ..<8: tr("A good one")
        case ..<9.5: tr("A great one")
        default: tr("One to remember")
        }
    }

    // MARK: the hours

    /// The scored hours of a place that have begun, day by day: what a session can be logged for. The
    /// forecast's past days are among them.
    static func hours(_ place: Place, now: Date) -> [(day: ForecastDay, hours: [Int])] {
        place.days.compactMap { day in
            let begun = day.light.filter { place.hours[$0].time <= now }
            return begun.isEmpty ? nil : (day, begun)
        }
    }

    /// The hour a new session opens on: the one on the map when that is a scored hour that has begun, else
    /// the last such hour before it. Nil when no scored hour has begun yet.
    static func startHour(_ place: Place, map: Int, now: Date) -> Int? {
        let begun = hours(place, now: now).flatMap(\.hours)
        if begun.contains(map) { return map }
        return begun.last { $0 <= map } ?? begun.last
    }

    static func session(at place: Place, hour: Int, mine: Double, note: String, now: Date) -> Session {
        let core = place.hours[hour]
        return Session(world: place.world, place: place.id, name: place.name, zone: place.clock.zone.identifier, hour: core.time,
                       forecast: core.score, mine: halves(mine), note: line(note), logged: now, shown: shown(place, hour: hour))
    }

    /// The numbers the app showed for an hour, in English: what a report says after "Shown:".
    static func shown(_ place: Place, hour: Int) -> String {
        switch place.kind {
        case .surf(let info):
            let h = info.hours[hour]
            return "\(Num.one(h.surf)) m at the beach, \(Num.one(h.height)) m at sea, \(Num.int(h.period)) s from \(Geo.compass(h.swellDir)); wind \(h.wind) kn \(Geo.compass(h.windDir)) (\(h.kind.word))"
                + (h.sea.map { "; water \(Num.int($0)) °C" } ?? "")
        case .ski(let info):
            let h = info.hours[hour]
            return "\(h.fresh) cm new in 24 h, \(h.depth.map { "\($0) cm" } ?? "no depth") on the ground, \(Num.minus(h.temp)) °C, wind \(h.wind) km/h, gusts \(h.gust)"
        }
    }

    // MARK: the sums

    static func newestFirst(_ sessions: [Session]) -> [Session] {
        sessions.sorted { ($0.hour, $0.logged) > ($1.hour, $1.logged) }
    }

    /// How far the forecast ran above the reader on average; below, when it is under zero. Nil without sessions.
    static func difference(_ sessions: [Session]) -> Double? {
        guard !sessions.isEmpty else { return nil }
        return sessions.reduce(0) { $0 + $1.forecast - $1.mine } / Double(sessions.count)
    }

    /// Whether the two agree: less than a quarter of a point between them, which is under half a step of
    /// the reader's own scale.
    private static func agrees(_ difference: Double) -> Bool { abs(difference) < 0.25 }

    /// One line on how the forecast did against the reader's own scores.
    static func summary(_ sessions: [Session]) -> String? {
        guard let difference = difference(sessions) else { return nil }
        let count = sessions.count, by = Num.short(abs(difference))
        if agrees(difference) {
            return count == 1 ? tr("On your one session the forecast and you agreed.") : tr("On \(count) sessions the forecast and you agreed.")
        }
        if difference > 0 {
            return count == 1 ? tr("On your one session the forecast ran \(by) higher than you.") : tr("On \(count) sessions the forecast ran \(by) higher than you.")
        }
        return count == 1 ? tr("On your one session the forecast ran \(by) lower than you.") : tr("On \(count) sessions the forecast ran \(by) lower than you.")
    }

    // MARK: the reports

    /// A moment in a form no language changes: "2026-12-15 10:00".
    static func stamp(_ date: Date, _ clock: PlaceClock) -> String {
        let day = PlaceClock.civil(clock.dayNumber(date))
        func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(day.year)-\(two(day.month))-\(two(day.day)) \(clock.hhmm(date))"
    }

    /// One session, for the makers: sent from the place's screen when it lies far from the forecast.
    static func report(_ session: Session) -> Report {
        let forecast = Num.short(session.forecast), mine = Num.short(session.mine)
        var lines = [
            "**\(session.name)** (`\(session.place)`), \(stamp(session.hour, session.clock)) local. The forecast gave it **\(forecast)**, I give it **\(mine)**.",
            "",
            "Shown: \(session.shown)",
        ]
        if !session.note.isEmpty { lines.append("My note: \(session.note)") }
        lines += ["Logged: \(stamp(session.logged, PlaceClock(zone: .gmt))) UTC", "", "What made it better or worse than the forecast said:", ""]
        return Report(title: "Session at \(session.name): forecast \(forecast), I say \(mine)", body: lines.joined(separator: "\n"))
    }

    /// The same sum as `summary`, in English for the report.
    private static func sum(_ sessions: [Session], side: String) -> String? {
        guard let difference = difference(sessions) else { return nil }
        let count = sessions.count == 1 ? "1 session" : "\(sessions.count) sessions"
        if agrees(difference) { return "\(side): over \(count) the forecast and I agreed." }
        return "\(side): over \(count) the forecast ran \(Num.short(abs(difference))) \(difference > 0 ? "higher" : "lower") than me."
    }

    /// Every session as one table, the newest first. A report travels inside a link, and a link only
    /// holds so much: `room` is what the table may take once it is written into one, and `sent` says how
    /// many sessions found a place in it.
    static func report(all sessions: [Session], room: Int = 5_500) -> (report: Report, sent: Int) {
        let ordered = newestFirst(sessions)
        var rows: [String] = [], used = 0
        for session in ordered {
            let note = session.note.replacingOccurrences(of: "|", with: "/")
            let row = "| \(stamp(session.hour, session.clock)) | \(session.name) (`\(session.place)`) | \(Num.short(session.forecast)) | \(Num.short(session.mine)) | \(session.shown) | \(note) |"
            let size = (row.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? row).count
            if !rows.isEmpty, used + size > room { break }
            rows.append(row)
            used += size
        }
        var lines = ["Sessions logged in the Fish Forecast app: how it really was, beside the forecast's score for that hour.", ""]
        lines += [sum(sessions.filter { $0.world == .surf }, side: "Surf"), sum(sessions.filter { $0.world == .ski }, side: "Ski")].compactMap { $0 }
        lines += ["", "| When (local) | Place | Forecast | Me | Shown | Note |", "|---|---|---|---|---|---|"] + rows
        let left = ordered.count - rows.count
        if left > 0 { lines += ["", "\(left) earlier \(left == 1 ? "session" : "sessions") did not fit in this link."] }
        lines.append("")
        let title = "My sessions beside the forecast: \(sessions.count == 1 ? "1 session" : "\(sessions.count) sessions")"
        return (Report(title: title, body: lines.joined(separator: "\n")), rows.count)
    }
}

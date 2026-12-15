import Foundation

/// Time at one place. All stored times are UTC; a place's zone is only used to show them.
///
/// Works on whole numbers instead of date formatters: every list row and table column asks for
/// an hour or a weekday, and this is far cheaper than a formatter. The wording follows the page.
struct PlaceClock: Sendable, Hashable {
    let zone: TimeZone
    /// The zone's offset from UTC, in seconds, for every moment from `steadyFrom` up to `steadyUntil`: the
    /// stretch around now in which the clocks do not change. A forecast has thousands of hours and every one
    /// asks for its local hour and day; asking the zone each time was a good part of reading a forecast.
    private let offset: Int
    private let steadyFrom: TimeInterval
    private let steadyUntil: TimeInterval

    init(zone: TimeZone) {
        self.zone = zone
        let now = Date()
        let from = now.addingTimeInterval(-40 * 86_400), until = now.addingTimeInterval(60 * 86_400)
        offset = zone.secondsFromGMT(for: from)
        steadyFrom = from.timeIntervalSince1970
        // up to the next change of the clocks, if one falls inside the stretch
        steadyUntil = min(zone.nextDaylightSavingTimeTransition(after: from) ?? until, until).timeIntervalSince1970
    }

    init(identifier: String) {
        self.init(zone: TimeZone(identifier: identifier) ?? .gmt)
    }

    static func == (a: PlaceClock, b: PlaceClock) -> Bool { a.zone == b.zone }
    func hash(into hasher: inout Hasher) { hasher.combine(zone) }

    /// Seconds ahead of UTC at a moment: from the steady stretch when the moment is in it, else from the zone.
    func secondsFromGMT(_ date: Date) -> Int {
        let time = date.timeIntervalSince1970
        return time >= steadyFrom && time < steadyUntil ? offset : zone.secondsFromGMT(for: date)
    }

    static let device = PlaceClock(zone: .current)

    /// The city part of the zone's name: "Amsterdam".
    var city: String {
        (zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier)
            .replacingOccurrences(of: "_", with: " ")
    }

    // MARK: numbers

    private func localSeconds(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970.rounded(.down)) + secondsFromGMT(date)
    }

    /// Days since 1970 in this zone: two times on the same local day share it.
    func dayNumber(_ date: Date) -> Int {
        Self.floorDiv(localSeconds(date), 86_400)
    }

    func hour(_ date: Date) -> Int {
        Self.floorMod(localSeconds(date), 86_400) / 3_600
    }

    func minute(_ date: Date) -> Int {
        Self.floorMod(localSeconds(date), 3_600) / 60
    }

    /// The moment a local day starts.
    func start(ofDay day: Int) -> Date {
        let guess = Date(timeIntervalSince1970: TimeInterval(day * 86_400))
        let first = guess.addingTimeInterval(-TimeInterval(secondsFromGMT(guess)))
        // around a clock change the offset at the guess is not the offset at midnight
        return guess.addingTimeInterval(-TimeInterval(secondsFromGMT(first)))
    }

    // MARK: words

    func hhmm(_ date: Date) -> String {
        let h = hour(date), m = minute(date)
        return "\(h < 10 ? "0" : "")\(h):\(m < 10 ? "0" : "")\(m)"
    }

    func weekdayLong(_ date: Date) -> String { tr(word: Self.weekdaysLong[Self.weekday(dayNumber(date))]) }

    /// "Sat 12"
    func dayLabel(_ date: Date) -> String {
        let n = dayNumber(date)
        return "\(tr(word: Self.weekdaysShort[Self.weekday(n)])) \(Self.civil(n).day)"
    }

    /// "Sat 12 Dec"
    func dateLabel(_ date: Date) -> String {
        let n = dayNumber(date), c = Self.civil(n)
        return "\(tr(word: Self.weekdaysShort[Self.weekday(n)])) \(c.day) \(tr(word: Self.months[c.month - 1]))"
    }

    /// Today, Tomorrow, Yesterday, a weekday within the week, or a date further out
    /// (two Sundays fit in two weeks).
    func dayName(_ date: Date, now: Date, lower: Bool = false) -> String {
        let n = dayNumber(date)
        if n == dayNumber(now) { return lower ? tr("today") : tr("Today") }
        if n == dayNumber(now.addingTimeInterval(86_400)) { return lower ? tr("tomorrow") : tr("Tomorrow") }
        if n == dayNumber(now.addingTimeInterval(-86_400)) { return lower ? tr("yesterday") : tr("Yesterday") }
        if date.timeIntervalSince(now) > 6 * 86_400 || date < now.addingTimeInterval(-86_400) {
            return dateLabel(date)
        }
        return weekdayLong(date)
    }

    // MARK: calendar arithmetic

    static let weekdaysShort = [key("Sun"), key("Mon"), key("Tue"), key("Wed"), key("Thu"), key("Fri"), key("Sat")]
    static let weekdaysLong = [key("Sunday"), key("Monday"), key("Tuesday"), key("Wednesday"), key("Thursday"), key("Friday"), key("Saturday")]
    static let months = [key("Jan"), key("Feb"), key("Mar"), key("Apr"), key("May"), key("Jun"), key("Jul"), key("Aug"), key("Sep"), key("Oct"), key("Nov"), key("Dec")]

    /// 0 is Sunday. 1 January 1970 was a Thursday.
    static func weekday(_ day: Int) -> Int { floorMod(day + 4, 7) }

    /// Year, month and day of a day number (Howard Hinnant's `civil_from_days`).
    static func civil(_ dayNumber: Int) -> (year: Int, month: Int, day: Int) {
        let z = dayNumber + 719_468
        let era = floorDiv(z, 146_097)
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let day = doy - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    static func floorMod(_ a: Int, _ b: Int) -> Int {
        let r = a % b
        return r < 0 ? r + b : r
    }
}

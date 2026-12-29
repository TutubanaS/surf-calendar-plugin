import Foundation
import UserNotifications

/// A note in the morning: which of the reader's own places is the best today, and whether there is a window.
///
/// There is no server behind the app, so these are local notifications, planned ahead from the forecast the
/// app holds: one a day at six for the coming week, written again whenever a newer forecast arrives, the
/// starred places change or the language does. The system wakes the app now and then to fetch a newer
/// forecast (`FishForecastApp`), so a note is at most as old as that last wake.
@MainActor
enum Morning {
    /// The hour of the note, on the phone's own clock.
    static let hour = 6
    static let days = 7
    private static let prefix = "morning-"
    /// The name the system knows the app's background fetch by (also in `Info.plist`).
    static let refreshTask = "com.tutubanas.FishForecast.refresh"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: "morning") }

    /// The earliest the system should wake the app for a newer forecast: it is only for the note at six, so in the
    /// night before it, twice at most, and never during the day. At midnight, which leaves the system hours to pick
    /// a good moment (on the charger, on Wi-Fi), and once more from three, when the bot has published again.
    static func nextWake(after now: Date, calendar: Calendar = .current) -> Date? {
        [hour - 6, hour - 3].compactMap { calendar.nextDate(after: now, matching: DateComponents(hour: $0, minute: 0), matchingPolicy: .nextTime) }.min()
    }

    /// Asks the reader once whether notes may be shown. False when they said no.
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// What the note of one calendar day says for one side; nil without starred places or a forecast for that day.
    static func note(_ store: ForecastStore, _ world: World, on date: Date) -> (title: String, body: String)? {
        struct Found {
            let place: Place
            let score: Double
            let window: ForecastWindow?
            let at: Date
        }
        let found: [Found] = store.mine(world).compactMap { place in
            guard let day = place.day(place.clock.dayNumber(date)), !day.light.isEmpty else { return nil }
            if let window = place.window(on: day) { return Found(place: place, score: window.best, window: window, at: window.start) }
            let best = place.bestHour(of: day)
            return Found(place: place, score: place.hours[best].score, window: nil, at: place.hours[best].time)
        }
        // a window beats a lone good hour; then the higher score
        guard let top = found.max(by: { ($0.window != nil ? 1 : 0, $0.score) < ($1.window != nil ? 1 : 0, $1.score) }) else { return nil }
        let clock = top.place.clock, score = Num.short(top.score)
        guard let window = top.window else {
            // one good hour is not a window, and not a quiet day either: a day whose best hour is a 7.5 was
            // called quiet until the titles were read
            let good = top.score >= (store.dataset(world)?.minScore ?? 5)
            let title = world == .ski ? (good ? tr("A good hour at your resorts") : tr("A quiet day at your resorts"))
                                      : (good ? tr("A good hour at your spots") : tr("A quiet day at your spots"))
            return (title, tr("The best today is \(top.place.name), around \(clock.hhmm(top.at)): \(score)/10."))
        }
        var body = world == .ski ? tr("The best of your resorts today: \(score)/10.") : tr("The best of your spots today: \(score)/10.")
        let others = found.filter { $0.window != nil }.count - 1
        if others == 1 { body += " " + tr("One more of them has a window today.") }
        if others > 1 { body += " " + tr("\(others) more of them have a window today.") }
        return ("\(top.place.name), \(clock.hhmm(window.start))–\(clock.hhmm(window.end))", body)
    }

    /// Takes the planned notes away and, when the reader wants them, plans the coming week's again.
    static func plan(_ store: ForecastStore) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard isOn, await center.notificationSettings().authorizationStatus == .authorized else { return }
        let calendar = Calendar.current, now = Date()
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let at = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day), at > now,
                  let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { continue }
            for world in World.allCases {
                guard let note = note(store, world, on: noon) else { continue }
                let content = UNMutableNotificationContent()
                content.title = note.title
                content.body = note.body
                content.sound = .default
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                let request = UNNotificationRequest(identifier: "\(prefix)\(world.rawValue)-\(offset)", content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
                try? await center.add(request)
            }
        }
        #if DEBUG || TRACE
        await record()
        #endif
    }

    #if DEBUG || TRACE
    /// The note the app would send today for the surf side, shown in `seconds` from now instead of at six:
    /// `-morningNow 8` as a launch argument, to see one arrive and read it on the lock or home screen. It asks
    /// for the permission the switch in the menu asks for.
    static func showNow(_ store: ForecastStore, in seconds: Double) async {
        guard await allow() else { return Trace.log("morning now: not allowed") }
        guard let note = note(store, .surf, on: Date()) else { return Trace.log("morning now: nothing to say") }
        let content = UNMutableNotificationContent()
        content.title = note.title
        content.body = note.body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "now-\(prefix)surf", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false))
        try? await UNUserNotificationCenter.current().add(request)
        Trace.log("morning now: title=\(note.title) | body=\(note.body)")
    }

    /// Writes what is planned to the record (`-trace <file>`), a line a note: a test reads the week off it.
    private static func record() async {
        guard Trace.on else { return }
        let planned = await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        Trace.log("morning planned count=\(planned.count)")
        for request in planned.sorted(by: { $0.identifier < $1.identifier }) {
            let at = (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            let when = at.map { String(format: "%04d-%02d-%02d %02d:%02d", $0.year ?? 0, $0.month ?? 0, $0.day ?? 0, $0.hour ?? -1, $0.minute ?? -1) } ?? "no calendar trigger"
            Trace.log("morning note id=\(request.identifier) at=\(when) title=\(request.content.title) | body=\(request.content.body)")
        }
    }
    #endif
}

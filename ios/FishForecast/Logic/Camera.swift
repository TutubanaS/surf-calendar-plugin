import Foundation

/// What a place's camera can do here: play in the app, play on its own site, or nothing.
enum CameraKind: Equatable {
    /// A player its owner offers for embedding (`cam`), with the camera's own page to open beside it.
    case play(player: URL, page: URL)
    /// Only the camera's own page (`webcam`): most camera sites refuse to be shown inside another.
    case link(URL)
    case none

    init(_ place: Place) {
        if let player = place.cam {
            self = .play(player: player, page: place.webcam ?? player)
        } else if let page = place.webcam {
            self = .link(page)
        } else {
            self = .none
        }
    }

    /// The site the camera lives on: "hartbeach.nl".
    var host: String {
        let url: URL? = switch self {
        case .play(_, let page): page
        case .link(let page): page
        case .none: nil
        }
        let host = url?.host() ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The symbol in a list row: none when there is no camera.
    var symbol: String? {
        self == .none ? nil : "video.fill"
    }
}

/// The words of the camera frame, for any day: `renderCam()` of the page.
enum CameraWords {
    struct Card: Equatable {
        let status: String
        let title: String
        let text: String
    }

    /// A camera films today only: on any other day the frame says so, with one of the lines from
    /// `docs/design/jokes.js`, picked by the day of the month so every day keeps its own.
    static func otherDay(_ place: Place, day: ForecastDay, now: Date, later: [CameraJoke], earlier: [CameraJoke]) -> Card {
        let clock = place.clock
        let first = place.hours[day.all.lowerBound].time
        let joke = joke(place, day: day, now: now, later: later, earlier: earlier)
        let name = clock.dayName(first, now: now)
        let relative = nextDoor(first, now: now, clock)
        let low = relative ? clock.dayName(first, now: now, lower: true) : name
        // "on DAY" reads "tomorrow" or "on Sunday"; DAY at the start of a sentence keeps its capital
        var text = tr(word: joke.text(place.world)).replacingOccurrences(of: "on DAY", with: relative ? low : tr("on \(name)"))
        text = text.replacing(/(^|[.!?] )DAY/) { "\($0.output.1)\(name)" }
        text = text.replacingOccurrences(of: "DAY", with: low)
        return Card(status: tr("Only today"), title: tr(word: joke.title), text: text)
    }

    /// Whether `dayName()` calls the day "Yesterday" or "Tomorrow".
    private static func nextDoor(_ date: Date, now: Date, _ clock: PlaceClock) -> Bool {
        let n = clock.dayNumber(date)
        return n != clock.dayNumber(now)
            && (n == clock.dayNumber(now.addingTimeInterval(86_400)) || n == clock.dayNumber(now.addingTimeInterval(-86_400)))
    }

    /// The line a day gets: one of the later ones for a day to come, one of the earlier ones for a day gone.
    static func joke(_ place: Place, day: ForecastDay, now: Date, later: [CameraJoke], earlier: [CameraJoke]) -> CameraJoke {
        let lines = day.id > place.clock.dayNumber(now) ? later : earlier
        return lines[PlaceClock.civil(day.id).day % max(lines.count, 1)]
    }

    /// What the app's short card says under its title, in a long form (two lines on a phone) and a short one
    /// (one line): the card shows the longest that fits, so it is always full and never a different height.
    struct Hint: Equatable {
        let long: String
        let short: String
    }

    /// Under the line of a day that is not today: said plainly, when the camera is worth looking at again.
    static func comeBack(_ place: Place, day: ForecastDay, now: Date) -> Hint {
        let clock = place.clock
        let first = place.hours[day.all.lowerBound].time
        let name = clock.dayName(first, now: now)
        if day.id > clock.dayNumber(now) {
            if nextDoor(first, now: now, clock) {
                let low = clock.dayName(first, now: now, lower: true)
                return Hint(long: tr("Look at it again \(low), when that day is live."), short: tr("Look at it again \(low)."))
            }
            return Hint(long: tr("Look at it again on \(name), when that day is live."), short: tr("Look at it again on \(name)."))
        }
        return Hint(long: tr("\(name) is over: the camera only shows today."), short: tr("It only shows today."))
    }

    /// Under the title of a camera that only plays on its own site.
    static func ownSite(_ world: World) -> Hint {
        Hint(long: tr("This camera only plays on its own site. A tap opens it there."), short: tr("A tap opens it there."))
    }

    static func onItsOwnSite(host: String) -> Card {
        Card(status: tr("On its own site"), title: tr("Live on \(host)"), text: tr("This camera only plays on its own site."))
    }

    static func missing(_ world: World) -> Card {
        Card(status: tr("Not available"), title: tr("No camera here"),
             text: world == .ski ? tr("We have not found a live camera for this resort.") : tr("We have not found a live camera for this beach."))
    }
}

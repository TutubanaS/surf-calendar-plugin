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
        let relative = name == "Yesterday" || name == "Tomorrow"
        let low = relative ? name.lowercased() : name
        // "on DAY" reads "tomorrow" or "on Sunday"; DAY at the start of a sentence keeps its capital
        var text = joke.text(place.world).replacingOccurrences(of: "on DAY", with: relative ? low : "on \(name)")
        text = text.replacing(/(^|[.!?] )DAY/) { "\($0.output.1)\(name)" }
        text = text.replacingOccurrences(of: "DAY", with: low)
        return Card(status: "Only today", title: joke.title, text: text)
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
        let name = clock.dayName(place.hours[day.all.lowerBound].time, now: now)
        let relative = name == "Yesterday" || name == "Tomorrow"
        if day.id > clock.dayNumber(now) {
            let when = relative ? name.lowercased() : "on \(name)"
            return Hint(long: "Look at it again \(when), when that day is live.", short: "Look at it again \(when).")
        }
        return Hint(long: "\(name) is over: the camera only shows today.", short: "It only shows today.")
    }

    /// Under the title of a camera that only plays on its own site.
    static func ownSite(_ world: World) -> Hint {
        Hint(long: "This camera only plays on its own site. A tap opens it there.", short: "A tap opens it there.")
    }

    static func onItsOwnSite(host: String) -> Card {
        Card(status: "On its own site", title: "Live on \(host)", text: "This camera only plays on its own site.")
    }

    static func missing(_ world: World) -> Card {
        Card(status: "Not available", title: "No camera here",
             text: "We have not found a live camera for this \(world == .ski ? "resort" : "beach").")
    }
}

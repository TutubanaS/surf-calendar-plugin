import SwiftUI

enum AppTab: String, Hashable, Sendable {
    case surf, ski, gear, search
}

/// How a spot screen should open when a link asks for more than the spot itself.
/// `fishforecast://spot/<id>?view=charts&day=2&section=map&facts=1&guide=score`
struct DetailLaunch: Equatable, Sendable {
    var id: String
    /// Table or charts.
    var view: String?
    /// Days from today: 0 today, 1 tomorrow, −1 yesterday.
    var day: Int?
    /// A part of the screen to scroll to: "camera", "gear", "about", "map", "timeline" or "notes".
    var section: String?
    var guide: Guide.Key?
    /// Start the live camera.
    var play: Bool?
    /// Play the sum behind the score of the day's best hour.
    var story: Bool?
    /// Bring the notes of the hour up over the map.
    var notes: Bool?
}

/// Which tab is in front and what each tab has open.
@MainActor
@Observable
final class Router {
    var tab: AppTab = .surf
    var surfPath: [PlaceLink] = []
    var skiPath: [PlaceLink] = []
    var searchPath: [PlaceLink] = []
    /// The side whose colours the search tab borrows: the one last looked at.
    private(set) var lastWorld: World = .surf
    /// The tour of the app is asked for again, from the guide of a home screen.
    var showsTour = false
    /// What is typed in the search tab.
    var searchQuery = ""
    /// Waiting for the spot screen that a link opened.
    var launch: DetailLaunch?
    /// A link that arrived before the forecast did.
    private var pending: DetailLaunch?

    private static let tabKey = "tab"

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.tabKey), let tab = AppTab(rawValue: saved), tab == .surf || tab == .ski {
            self.tab = tab
            lastWorld = tab == .ski ? .ski : .surf
        }
    }

    func tabChanged() {
        if tab == .surf { lastWorld = .surf }
        if tab == .ski { lastWorld = .ski }
        if tab == .surf || tab == .ski { UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey) }      // the app opens on a forecast
    }

    func open(_ ref: PlaceRef) {
        switch ref.world {
        case .surf:
            surfPath = [PlaceLink(ref)]
            tab = .surf
        case .ski:
            skiPath = [PlaceLink(ref)]
            tab = .ski
        }
        tabChanged()
    }

    /// Opens what a link names; a spot waits until the forecast that contains it has loaded.
    func handle(_ url: URL, store: ForecastStore) {
        guard url.scheme == "fishforecast" else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch url.host() {
        case "surf": tab = .surf; tabChanged()
        case "ski": tab = .ski; tabChanged()
        case "search":
            tab = .search
            if let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value {
                searchQuery = query
            }
        case "spot":
            guard let id = parts.first else { return }
            var launch = DetailLaunch(id: id)
            for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
                switch item.name {
                case "view": launch.view = item.value
                case "day": launch.day = item.value.flatMap(Int.init)
                case "section": launch.section = item.value
                case "guide": launch.guide = item.value.flatMap(Guide.Key.init(rawValue:))
                case "play": launch.play = item.value == "1"
                case "story": launch.story = item.value == "1"
                case "facts": launch.notes = item.value == "1"
                default: break
                }
            }
            pending = launch
            resolve(store: store)
        default: break
        }
    }

    func resolve(store: ForecastStore) {
        guard let pending, let ref = store.ref(forID: pending.id) else { return }
        self.pending = nil
        launch = pending
        open(ref)
    }
}

import Foundation
import Observation

/// The forecast the app shows, the reader's favourites, and the clock everything is judged against.
@MainActor
@Observable
final class ForecastStore {
    enum Phase: Equatable {
        case loading
        case ready
        /// Nothing to show: no copy on disk and the fetch failed.
        case failed(String)
    }

    private(set) var datasets: [World: Dataset] = [:]
    private(set) var summaries: [World: [String: PlaceSummary]] = [:]
    private(set) var phases: [World: Phase] = [.surf: .loading, .ski: .loading]
    private(set) var favourites: [World: Set<String>] = [:]
    /// "Now" for every score, window and "today": set when the app comes to the front and after a refresh.
    private(set) var now = Date()
    /// Set when a refresh failed while an older forecast is still on screen.
    private(set) var refreshError: String?
    /// The stretch the lists are ranked for: today, this weekend, or the whole forecast.
    var when: When {
        didSet {
            guard when != oldValue else { return }
            defaults.set(when.rawValue, forKey: Self.whenKey)
            for world in World.allCases { summarize(world) }
        }
    }
    /// The page's "what to take" rules and camera lines, once they have been read.
    private(set) var gear: GearEngine?

    private let service = ForecastService()
    private let defaults = UserDefaults.standard
    private static let whenKey = "when"
    private var designSignature: [Int] = []
    private var lastCheck: Date?
    private var started = false
    private var refreshing = false

    init() {
        when = UserDefaults.standard.string(forKey: Self.whenKey).flatMap(When.init(rawValue:)) ?? .all
    }

    // MARK: reading

    func dataset(_ world: World) -> Dataset? { datasets[world] }
    func phase(_ world: World) -> Phase { phases[world] ?? .loading }

    func place(_ ref: PlaceRef) -> Place? { datasets[ref.world]?.byID[ref.id] }

    /// Which side a place id belongs to: calendar links only carry the id.
    func ref(forID id: String) -> PlaceRef? {
        World.allCases.first { datasets[$0]?.byID[id] != nil }.map { PlaceRef(world: $0, id: id) }
    }

    func summary(_ place: Place) -> PlaceSummary? { summaries[place.world]?[place.id] }

    func isFavourite(_ ref: PlaceRef) -> Bool { favourites[ref.world]?.contains(ref.id) ?? false }

    func mine(_ world: World) -> [Place] {
        guard let data = datasets[world], let ids = favourites[world] else { return [] }
        return data.places.filter { ids.contains($0.id) }
    }

    func ranked(_ places: [Place], in world: World) -> [Place] {
        Overview.ranked(places, summaries: summaries[world] ?? [:])
    }

    func headline(_ world: World) -> Headline? {
        guard let data = datasets[world] else { return nil }
        return Overview.headline(data, mine: mine(world), now: now)
    }

    /// The wetsuit for a set of numbers, in words, when the ranking has been read.
    var suit: (([String: Double]) -> String?)? {
        gear.map { engine in { engine.suit($0) } }
    }

    func daySay(_ place: Place, day: ForecastDay) -> DaySay {
        DaySummary.make(place, day: day, now: now, minScore: datasets[place.world]?.minScore ?? 5, suit: suit)
    }

    // MARK: favourites

    private func favouritesKey(_ world: World) -> String { "favourites.\(world.rawValue)" }

    func toggleFavourite(_ ref: PlaceRef) {
        var ids = favourites[ref.world] ?? []
        if ids.contains(ref.id) { ids.remove(ref.id) } else { ids.insert(ref.id) }
        favourites[ref.world] = ids
        defaults.set(ids.sorted(), forKey: favouritesKey(ref.world))
    }

    /// The saved list, or the owner's own spots until the reader has picked any.
    private func loadFavourites(_ data: Dataset) {
        guard favourites[data.world] == nil else { return }
        if let saved = defaults.stringArray(forKey: favouritesKey(data.world)) {
            favourites[data.world] = Set(saved)
        } else {
            favourites[data.world] = Set(data.defaults)
        }
    }

    // MARK: loading

    /// Shows the copy on disk at once, then asks GitHub for a newer one.
    func start() async {
        guard !started else { return }
        started = true
        async let surf = service.cached(.surf)
        async let ski = service.cached(.ski)
        for data in [await surf, await ski] {
            if let data { adopt(data) }
        }
        await loadDesign(fetch: false)
        await refresh()
    }

    /// Back in front, or five more minutes gone by: the clock moves on, and after a quarter of
    /// an hour the forecast is checked again.
    func catchUp() async {
        guard started else { return }
        tick()
        if let lastCheck, Date().timeIntervalSince(lastCheck) < 15 * 60 { return }
        await refresh()
    }

    /// Runs for as long as the app is open, so "now" and "today" never go stale on screen.
    func keepTime() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(300))
            await catchUp()
        }
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        lastCheck = Date()
        var failure: String?
        await withTaskGroup(of: (World, Result<Dataset?, Error>).self) { group in
            for world in World.allCases {
                let haveCopy = datasets[world] != nil
                group.addTask { [service] in
                    do { return (world, .success(try await service.fetch(world, haveCopy: haveCopy))) }
                    catch { return (world, .failure(error)) }
                }
            }
            for await (world, result) in group {
                switch result {
                case .success(let data?): adopt(data)
                case .success(nil): break
                case .failure(let error):
                    if datasets[world] == nil { phases[world] = .failed(Self.describe(error)) }
                    failure = Self.describe(error)
                }
            }
        }
        refreshError = failure
        tick()
        await loadDesign(fetch: true)
    }

    /// Reads the page's gear rules and camera lines: the copies on disk first, then the repository's.
    /// The app also carries the files of the commit it was built from. Those serve a first start without
    /// a connection, and they take over when the repository's copy cannot rank (an older `gear-view.js`).
    private func loadDesign(fetch: Bool) async {
        var texts: [RepoFile: String] = [:]
        for file in [RepoFile.gear, .gearView, .jokes] {
            let fetched = fetch ? (try? await service.text(file)) ?? nil : nil
            if let text = fetched { texts[file] = text } else if let copy = await service.cachedText(file) { texts[file] = copy }
        }
        let signature = [texts[.gear] ?? "", texts[.gearView] ?? "", texts[.jokes] ?? ""].map(\.hashValue)
        guard gear == nil || signature != designSignature else { return }       // nothing changed: keep the engine that is running
        designSignature = signature
        var engine = texts[.gear].flatMap { rules in
            texts[.gearView].flatMap { view in GearEngine(gear: rules, view: view, jokes: texts[.jokes]) }
        }
        if engine?.ranks != true, let own = Self.builtIn(), own.ranks || engine == nil { engine = own }
        if let engine { gear = engine }
    }

    private static func builtIn() -> GearEngine? {
        func text(_ name: String) -> String? {
            Bundle.main.url(forResource: name, withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
        guard let rules = text("gear"), let view = text("gear-view") else { return nil }
        return GearEngine(gear: rules, view: view, jokes: text("jokes"))
    }

    private func adopt(_ data: Dataset) {
        datasets[data.world] = data
        phases[data.world] = .ready
        loadFavourites(data)
        summarize(data.world)
    }

    private func tick() {
        now = Date()
        for world in World.allCases { summarize(world) }
    }

    private func summarize(_ world: World) {
        guard let data = datasets[world] else { return }
        var out: [String: PlaceSummary] = [:]
        out.reserveCapacity(data.places.count)
        for place in data.places { out[place.id] = Overview.summarize(place, in: when, now: now) }
        summaries[world] = out
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "No internet connection."
            case .timedOut:
                return "GitHub took too long to answer."
            default:
                return "Could not reach GitHub."
            }
        }
        return (error as? LocalizedError)?.errorDescription ?? "The forecast could not be read."
    }
}

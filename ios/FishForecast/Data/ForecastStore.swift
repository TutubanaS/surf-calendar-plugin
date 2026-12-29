import Foundation
import Observation
import WidgetKit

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
    /// The stretch the lists are ranked for: today, the next three, five or seven days, this weekend, this week, or the whole forecast.
    var when: When {
        didSet {
            guard when != oldValue else { return }
            defaults.set(when.rawValue, forKey: Self.whenKey)
            for world in World.allCases { summarize(world) }
        }
    }
    /// How many days ahead the headline card looks; 0 is the whole forecast. The reader's choice.
    var horizon: Int {
        didSet { defaults.set(horizon, forKey: Self.horizonKey) }
    }
    /// Set when this copy of the app is older than the repository allows (`docs/app.json`): the app then
    /// shows the way to the new version and nothing else.
    private(set) var outdated: AppRequirement?
    /// The notes of `docs/app.json`: words for the readers that need no new version of the app.
    private(set) var notes: [PlaceNote] = []
    /// The places with a photograph or something to say about them (`docs/about/index.js`). Empty when it could
    /// not be had: the places then open as they do without one.
    private(set) var about: [String: AboutEntry] = [:]
    /// The reader's own lists of places.
    private(set) var lists: [PlaceList] = [] {
        didSet { if let data = try? JSONEncoder().encode(lists) { defaults.set(data, forKey: "lists") } }
    }
    /// What the headline card of each side is about: "soonest" (the next window at the reader's places),
    /// "best" (the best one in the time the card looks at), "nearest" (the place nearest to the reader), or
    /// "place:<id>" (one place of their choice).
    private(set) var leads: [World: String] = [:]
    /// Where the phone is, once the reader has let the app know; in memory only.
    private(set) var here: Whereabouts?
    /// What the lists are sorted by. The reader's choice.
    private(set) var order: Order
    /// The place nearest to the reader on each side, once they have asked for it.
    private(set) var nearest: [World: String] = [:]
    /// The page's "what to take" rules and camera lines, once they have been read.
    private(set) var gear: GearEngine?
    /// What the reader owns: boards, wetsuits, skis, snowboards. Kept on the phone.
    private(set) var owned: [OwnedGear] = [] {
        didSet {
            rides.removeAll()
            if let data = try? JSONEncoder().encode(owned) { defaults.set(data, forKey: Self.ownedKey) }
        }
    }
    /// The sessions the reader logged: how it really was, beside the score the forecast gave that hour.
    /// Kept on the phone, like their gear.
    private(set) var sessions: [Session] = [] {
        didSet { if let data = try? JSONEncoder().encode(sessions) { defaults.set(data, forKey: Self.sessionsKey) } }
    }

    private let service = ForecastService()
    /// The wave map's sums, shared by every place's map so a sea that was solved once stays solved.
    @ObservationIgnored private(set) lazy var sea = SeaEngine(service: service)
    private let defaults: UserDefaults
    private static let whenKey = "when"
    private static let ownedKey = "inventory"
    private static let sessionsKey = "sessions"
    private static let horizonKey = "horizon"
    private let locator = Locator()
    /// The photographs of the places, made for the screen.
    @ObservationIgnored private(set) lazy var photos = PhotoShelf(service: service)
    @ObservationIgnored private var rides: [String: OwnedGear?] = [:]
    private var designSignature: [Int] = []
    private var lastCheck: Date?
    private var started = false
    /// The copies on disk have been read. Before that nothing is asked of GitHub: without them it would send
    /// everything whole, a megabyte the phone has already.
    private var opened = false
    private var refreshing = false
    /// Worked out once per place and forecast, and asked for on every redraw of a place's screen.
    @ObservationIgnored private var said: [String: [DaySay]] = [:]

    /// `defaults` is where the reader's choices are kept: the app's own, or a set of a test's own.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        when = defaults.string(forKey: Self.whenKey).flatMap(When.init(rawValue:)) ?? .all
        horizon = defaults.integer(forKey: Self.horizonKey)
        order = defaults.string(forKey: "order").flatMap(Order.init(rawValue:)) ?? .best
        if let data = defaults.data(forKey: "lists"), let saved = try? JSONDecoder().decode([PlaceList].self, from: data) { lists = saved }
        for world in World.allCases {
            leads[world] = defaults.string(forKey: "lead.\(world.rawValue)")
            nearest[world] = defaults.string(forKey: "nearest.\(world.rawValue)")
        }
        if let data = defaults.data(forKey: Self.ownedKey), let saved = try? JSONDecoder().decode([OwnedGear].self, from: data) {
            owned = saved
        }
        if let data = defaults.data(forKey: Self.sessionsKey), let saved = try? JSONDecoder().decode([Session].self, from: data) {
            sessions = saved
        }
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
        if order == .nearest, let here { return here.nearestFirst(places) }
        return Overview.ranked(places, summaries: summaries[world] ?? [:])
    }

    /// How far a place is, in words, once the app knows where the phone is.
    func away(_ place: Place) -> String? { here?.kilometres(to: place).map(Whereabouts.words) }

    /// Sorts the lists another way. By distance they stay as they are until the phone has said where it is (`locate`).
    func sort(by wanted: Order) {
        order = wanted
        defaults.set(wanted.rawValue, forKey: "order")
    }

    /// Keeps the distances true: when the app opens or comes back. It never asks the reader anything unless they
    /// chose to sort by distance and the phone has since forgotten their answer ("Allow Once").
    func follow() async {
        #if DEBUG || TRACE
        // `-here 52.1,4.3` puts the phone somewhere, for tests and pictures
        if let asked = defaults.string(forKey: "here")?.split(separator: ",").compactMap({ Double($0) }), asked.count == 2 {
            here = Whereabouts(latitude: asked[0], longitude: asked[1])
            return
        }
        #endif
        guard locator.allowed || (order == .nearest && !locator.refused) else {
            here = nil
            return
        }
        if here == nil, let last = locator.last { settle(last.coordinate.latitude, last.coordinate.longitude) }
        await locate()
    }

    /// A step of less than half a kilometre changes no number worth drawing the lists again for.
    private func settle(_ latitude: Double, _ longitude: Double) {
        if let here, here.kilometres(latitude, longitude) < 0.5 { return }
        here = Whereabouts(latitude: latitude, longitude: longitude)
    }

    func headline(_ world: World) -> Headline? {
        guard let data = datasets[world] else { return nil }
        let within = horizon > 0 && horizon < data.forecastDays ? horizon : nil
        let lead = lead(world)
        var about: Place?
        if lead == "nearest" { about = nearest[world].flatMap { data.byID[$0] } }
        if lead.hasPrefix("place:") { about = data.byID[String(lead.dropFirst(6))] }
        if let about { return Overview.headline(data, among: [about], name: about.name, own: true, now: now, within: within) }
        return Overview.headline(data, among: mine(world), name: world == .ski ? tr("your resorts") : tr("your spots"), own: true, now: now, within: within,
                                 soonest: lead == "soonest")
    }

    func lead(_ world: World) -> String { leads[world] ?? "soonest" }

    func setLead(_ lead: String, for world: World) {
        leads[world] = lead
        defaults.set(lead, forKey: "lead.\(world.rawValue)")
        if lead == "nearest", nearest[world] == nil { Task { await locate() } }
    }

    /// Asks where the phone is, once, and keeps the nearest place of each side. False when the reader says no.
    @discardableResult
    func locate() async -> Bool {
        guard let found = await locator.once() else { return false }
        settle(found.coordinate.latitude, found.coordinate.longitude)
        let here = Whereabouts(latitude: found.coordinate.latitude, longitude: found.coordinate.longitude)
        for world in World.allCases {
            guard let data = datasets[world] else { continue }
            if let place = here.nearestFirst(data.places).first {
                nearest[world] = place.id
                defaults.set(place.id, forKey: "nearest.\(world.rawValue)")
            }
        }
        return true
    }

    /// The wetsuit for a set of numbers, in words, when the ranking has been read.
    var suit: (([String: Double]) -> String?)? {
        gear.map { engine in { engine.suit($0) } }
    }

    func daySay(_ place: Place, day: ForecastDay) -> DaySay {
        let name: (([String: Double]) -> String?)? = gear.map { engine in { engine.suitName($0) } }       // the card names the suit by its tile
        return DaySummary.make(place, day: day, now: now, minScore: datasets[place.world]?.minScore ?? 5, suit: name)
    }

    /// Every day of a place in words, in the order of its days. The day card shows one of them and keeps
    /// room for the longest, so it does not change height from day to day.
    func daySays(_ place: Place) -> [DaySay] {
        let key = "\(stamp(place)) \(now.timeIntervalSince1970)"
        if let known = said[key] { return known }
        let days = Trace.time("daySays \(place.id)") { place.days.map { daySay(place, day: $0) } }
        if said.count > 24 { said.removeAll() }         // a few screens back and forth, not every place ever opened
        said[key] = days
        return days
    }

    /// A place in one forecast, read with one set of gear rules.
    private func stamp(_ place: Place) -> String {
        let forecast = datasets[place.world]?.generated.timeIntervalSince1970 ?? 0
        return "\(place.world.rawValue) \(place.id) \(forecast) \(gear.map { ObjectIdentifier($0).hashValue } ?? 0)"
    }

    /// `-photos none` leaves the photographs out, for tests and pictures of a place without one: which places
    /// have one changes with the repository.
    private static func asAsked(_ about: [String: AboutEntry]) -> [String: AboutEntry] {
        #if DEBUG || TRACE
        let photos = UserDefaults.standard.string(forKey: "photos") != "none"
        let scenes = UserDefaults.standard.string(forKey: "scenes") != "none"       // `-scenes none`: the plain day card everywhere
        if !photos || !scenes {
            return about.mapValues { entry in
                var entry = entry
                if !photos { entry.photo = nil }
                if !scenes { entry.scene = nil }
                return entry
            }
        }
        #endif
        return about
    }

    /// The facts about a place, from its own file.
    func facts(_ place: Place) async -> AboutFacts? { await service.facts(place.id) }

    /// The scene of its own on a place's day card: the drawing, for the web view that shows it. Nothing where
    /// the file could not be had; such a place opens with the plain card until the app is started again.
    func scene(_ place: Place) async -> String? {
        if let known = scenes[place.id] { return known }
        guard !withoutScene.contains(place.id) else { return nil }
        let drawing = await service.scene(place.id)
        if let drawing { scenes[place.id] = drawing } else { withoutScene.insert(place.id) }
        return drawing
    }

    /// Whether a place's day card keeps room for a scene of its own: the index names one, and nothing says it
    /// cannot be had.
    func hasScene(_ id: String) -> Bool { about[id]?.scene != nil && !withoutScene.contains(id) }

    /// The drawings that were read since the app started, and the places whose drawing did not come.
    @ObservationIgnored private var scenes: [String: String] = [:]
    @ObservationIgnored private var withoutScene: Set<String> = []

    // MARK: the reader's own lists

    func addList(_ name: String, world: World) -> PlaceList {
        let list = PlaceList(world: world, name: name)
        lists.append(list)
        return list
    }

    func removeList(_ id: UUID) { lists.removeAll { $0.id == id } }

    func rename(_ id: UUID, to name: String) {
        if let index = lists.firstIndex(where: { $0.id == id }) { lists[index].name = name }
    }

    func toggle(_ place: String, in id: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        if let at = lists[index].places.firstIndex(of: place) { lists[index].places.remove(at: at) } else { lists[index].places.append(place) }
    }

    /// The headline for the list on screen (`Overview.headline(_:among:…)`).
    func headline(_ world: World, among places: [Place], name: String, own: Bool) -> Headline? {
        guard let data = datasets[world] else { return nil }
        return Overview.headline(data, among: places, name: name, own: own, now: now,
                                 within: horizon > 0 && horizon < data.forecastDays ? horizon : nil)
    }

    // MARK: the reader's own gear

    func own(_ gear: OwnedGear) { owned.append(gear) }

    func disown(_ id: UUID) { owned.removeAll { $0.id == id } }

    /// Another name or another kind for something already owned.
    func change(_ thing: OwnedGear) {
        if let index = owned.firstIndex(where: { $0.id == thing.id }) { owned[index] = thing }
    }

    func owned(_ world: World, group: String? = nil) -> [OwnedGear] {
        owned.filter { $0.world == world && (group == nil || $0.group == group) }
    }

    /// The reader's things of one group and how each fits a day, the best first.
    func ownFits(_ world: World, group: String, say: DaySay) -> [OwnFit] {
        let mine = owned(world, group: group)
        guard !mine.isEmpty, let gear else { return [] }
        return Inventory.fits(mine, in: gear.ranking(world, group: group, say.gear))
    }

    /// What of the reader's own is made for the day a list row is about: asked only for a place with a window
    /// coming, because a board that fits a day not worth going is no advice. Nil when nothing of theirs is.
    func ownRide(_ place: Place) -> OwnedGear? {
        guard !owned.isEmpty, gear != nil, let window = summary(place)?.window,
              let day = place.day(place.clock.dayNumber(window.start)) else { return nil }
        let key = "\(stamp(place)) \(day.id) \(now.timeIntervalSince1970)"
        if let known = rides[key] { return known }
        let say = daySay(place, day: day)
        var best: OwnFit?
        if !say.gearPoor {
            for group in Inventory.rides(place.world) {
                for fit in ownFits(place.world, group: group, say: say) where fit.ideal && fit.score > (best?.score ?? -1) { best = fit }
            }
        }
        if rides.count > 600 { rides.removeAll() }
        rides[key] = .some(best?.gear)
        return best?.gear
    }

    /// The next day in the forecast, at the reader's own places, that is worth going and that one of their
    /// things is made for; without such a day, the next one it would do on (`ideal` is false then).
    func nextDay(for thing: OwnedGear) -> (place: Place, day: ForecastDay, ideal: Bool)? {
        if let made = nextDay(for: thing, ideal: true) { return (made.place, made.day, true) }
        return nextDay(for: thing, ideal: false).map { ($0.place, $0.day, false) }
    }

    private func nextDay(for thing: OwnedGear, ideal: Bool) -> (place: Place, day: ForecastDay)? {
        guard let gear else { return nil }
        var found: (place: Place, day: ForecastDay, score: Double)?
        for place in mine(thing.world) {
            let says = daySays(place), today = place.clock.dayNumber(now)
            for (index, day) in place.days.enumerated() where day.id >= today && says.indices.contains(index) && !says[index].gearPoor {
                if let found, day.id > found.day.id { break }        // later than the day another place already has
                let fit = Inventory.fits([thing], in: gear.ranking(thing.world, group: thing.group, says[index].gear)).first
                guard let fit, ideal ? fit.ideal : fit.good else { continue }
                if found.map({ day.id < $0.day.id || fit.score > $0.score }) ?? true { found = (place, day, fit.score) }
                break                                                // this place's first day that suits
            }
        }
        return found.map { ($0.place, $0.day) }
    }

    // MARK: the reader's sessions

    /// Keeps a session. One hour at one place is one session: logged again, it takes the earlier one's place.
    func log(_ session: Session) {
        if let index = sessions.firstIndex(where: { $0.world == session.world && $0.place == session.place && $0.hour == session.hour }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
    }

    func unlog(_ id: UUID) { sessions.removeAll { $0.id == id } }

    /// Another score or another note for a session already kept.
    func change(_ session: Session) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) { sessions[index] = session }
    }

    /// The reader's sessions at a place on one of its days, in the order of their hours.
    func sessions(at place: Place, on day: ForecastDay) -> [Session] {
        sessions.filter { $0.world == place.world && $0.place == place.id && place.clock.dayNumber($0.hour) == day.id }
            .sorted { $0.hour < $1.hour }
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
        // the two forecasts are read off the main actor, side by side; meanwhile the gear rules are read
        // here, and each side is shown as soon as it has been read, without waiting for the other
        let reading = Task { [service] in
            // a small file, and in first: a place a link opens with the forecast knows then whether it has a photograph
            if let about = await service.cachedAbout() {
                self.about = Self.asAsked(about)
                Task { await Months.prepare() }
            }
            await withTaskGroup(of: Dataset?.self) { group in
                for world in World.allCases { group.addTask { await service.cached(world) } }
                for await data in group {
                    if let data { self.adopt(data) }
                }
            }
        }
        await loadDesign(fetch: false)
        await checkVersion(fetch: false)
        await reading.value
        opened = true
        await refresh()
    }

    /// Back in front, or five more minutes gone by: the clock moves on, and when it is time for it the forecast
    /// is checked again.
    func catchUp() async {
        guard opened else { return }
        tick()
        let known = World.allCases.map { datasets[$0]?.generated }
        guard Self.isTimeToAsk(last: lastCheck, failed: refreshError != nil, forecasts: known, now: Date()) else { return }
        await refresh()
    }

    /// The forecast is rebuilt every three hours: while both are younger than that there is no newer one to be had,
    /// and once an hour is enough for the words and rules that come beside it. Otherwise, and after an attempt that
    /// failed, it is asked for again after a quarter of an hour.
    nonisolated static func isTimeToAsk(last: Date?, failed: Bool, forecasts: [Date?], now: Date) -> Bool {
        guard let last else { return true }
        let newest = !failed && forecasts.allSatisfy { $0.map { now.timeIntervalSince($0) < 3 * 3_600 } ?? false }
        return now.timeIntervalSince(last) >= (newest ? 60 : 15) * 60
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
        // asked for beside the forecast; without an answer there are the photographs there were
        let abouts = Task { [service, haveCopy = !about.isEmpty] in
            if let fresh = (try? await service.fetchAbout(haveCopy: haveCopy)).flatMap({ $0 }).map(Self.asAsked), fresh != self.about {
                self.about = fresh
                await Months.prepare()
            }
        }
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
        await checkVersion(fetch: true)
        await abouts.value
        // the widget fetches its own small file; with the app just open it should not be behind it. It is told once
        // of every forecast: woken for one it has, it would only fetch the same file again
        let known = World.allCases.map { "\(datasets[$0]?.generated.timeIntervalSince1970 ?? 0)" }.joined(separator: " ")
        if known != defaults.string(forKey: "widget.told") {
            defaults.set(known, forKey: "widget.told")
            WidgetCenter.shared.reloadAllTimelines()
            Trace.log("widget told")
        }
    }

    /// Reads what the repository asks of the app, from the copy on disk or afresh. A file that cannot be had
    /// or read asks for nothing: only a clear "you are too old" locks the app.
    private func checkVersion(fetch: Bool) async {
        let fetched = fetch ? (try? await service.text(.app)) ?? nil : nil
        let text: String?
        if let fetched { text = fetched } else { text = await service.cachedText(.app) }
        guard let text, let asked = try? JSONDecoder().decode(AppRequirement.self, from: Data(text.utf8)) else { return }
        outdated = asked.outdates(AppRequirement.installed) ? asked : nil
        notes = asked.notes ?? []
    }

    /// The notes to show on a place's screen today, or on the home screens when no place is given.
    func notes(for place: Place?) -> [PlaceNote] {
        notes.filter { note in
            let about = note.place ?? ""
            return (place.map { $0.id == about } ?? about.isEmpty) && note.shows(on: now)
        }
    }

    /// Reads the page's gear rules and camera lines: the copies on disk first, then the repository's.
    /// The app also carries the files of the commit it was built from. Those serve a first start without
    /// a connection, and they take over when the repository's copy cannot rank (an older `gear-view.js`).
    private func loadDesign(fetch: Bool) async {
        var texts: [RepoFile: String] = [:]
        await withTaskGroup(of: (RepoFile, String?).self) { group in       // the files are asked for together
            for file in [RepoFile.gear, .gearView, .jokes, .boards] {
                group.addTask { [service] in
                    let fetched = fetch ? (try? await service.text(file)) ?? nil : nil
                    if let fetched { return (file, fetched) }
                    return (file, await service.cachedText(file))
                }
            }
            for await (file, text) in group { texts[file] = text }
        }
        let signature = [texts[.gear] ?? "", texts[.gearView] ?? "", texts[.jokes] ?? "", texts[.boards] ?? ""].map(\.hashValue)
        guard gear == nil || signature != designSignature else { return }       // nothing changed: keep the engine that is running
        designSignature = signature
        var engine = Trace.time("gear engine") {
            texts[.gear].flatMap { rules in
                texts[.gearView].flatMap { view in GearEngine(gear: rules, view: view, jokes: texts[.jokes], boards: texts[.boards]) }
            }
        }
        if engine?.ranks != true, let own = Self.builtIn(), own.ranks || engine == nil { engine = own }
        if let engine { gear = engine }
    }

    /// The files of the stage beside "What to take", each where its copy lies: asked for when that is opened.
    func stageFiles() async -> StageShelf.Handout? {
        await service.dropOldStage()
        return await service.stage.files()
    }

    /// One more rider file for that set, which the page's scripts ask for and this build does not know.
    func stageExtra(_ path: String, in set: String) async -> URL? { await service.stage.extra(path, in: set) }

    private static func builtIn() -> GearEngine? {
        func text(_ name: String) -> String? {
            Bundle.main.url(forResource: name, withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
        guard let rules = text("gear"), let view = text("gear-view") else { return nil }
        return GearEngine(gear: rules, view: view, jokes: text("jokes"))
    }

    /// Takes a forecast in: its places, the reader's stars for that side, the list lines. Not private, so a
    /// test can hand the store a forecast of its own.
    func adopt(_ data: Dataset) {
        Trace.log("adopt \(data.world.rawValue)")
        datasets[data.world] = data
        phases[data.world] = .ready
        loadFavourites(data)
        summarize(data.world)
    }

    /// Another language: every sentence kept here is forgotten, and the list lines are made again.
    func languageChanged() {
        said.removeAll()
        rides.removeAll()
        for world in World.allCases { summarize(world) }
    }

    /// The clock moves on. Everything on screen is worked out against it and drawn again when it does, so a glance at
    /// another app and back, or a check right after the start, does not count as a step.
    private func tick() {
        let time = Date()
        guard abs(time.timeIntervalSince(now)) >= 60 else { return }
        now = time
        for world in World.allCases { summarize(world) }
    }

    private func summarize(_ world: World) {
        guard let data = datasets[world] else { return }
        Trace.time("summarize \(world.rawValue) places=\(data.places.count)") {
            var out: [String: PlaceSummary] = [:]
            out.reserveCapacity(data.places.count)
            for place in data.places { out[place.id] = Overview.summarize(place, in: when, now: now) }
            summaries[world] = out
        }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return tr("No internet connection.")
            case .timedOut:
                return tr("GitHub took too long to answer.")
            default:
                return tr("Could not reach GitHub.")
            }
        }
        return (error as? LocalizedError)?.errorDescription ?? tr("The forecast could not be read.")
    }
}

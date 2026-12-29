import SwiftUI
import UIKit

/// A spot or a resort: its days, the day in words, the map, and the hours behind the score.
struct PlaceScreen: View {
    let link: PlaceLink
    @Environment(ForecastStore.self) private var store

    var body: some View {
        let ref = link.ref, palette = Palette.of(ref.world)
        Group {
            if let place = store.place(ref), let data = store.dataset(ref.world), !place.days.isEmpty {
                PlaceDetail(place: place, data: data, about: store.about[place.id], now: store.now, day: link.day,
                            scene: store.hasScene(place.id))
            } else {
                ContentUnavailableView(tr("Not in the forecast"), systemImage: "questionmark.circle",
                                       description: Text(ref.world == .ski ? tr("This resort is no longer part of the forecast.") : tr("This spot is no longer part of the forecast.")))
            }
        }
        .background(palette.ground.ignoresSafeArea())
        .environment(\.palette, palette)
        .tint(palette.tint)
    }
}

/// An hour whose score is to be explained.
private struct StoryHour: Identifiable {
    let id: Int
}

private struct PlaceDetail: View {
    let place: Place
    let data: Dataset

    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @AppStorage("view") private var viewMode = "table"
    /// The score a calendar subscription starts from; 0 stands for every window.
    @AppStorage("calendarFrom") private var calendarFrom = 0.0
    @State private var selectedDay: Int?
    @State private var pickedHour: Int?
    /// The hour under a finger held on a chart, while it moves. The maps and the charts' own line read it;
    /// this screen does not, and learns the hour (`pickedHour`) when the finger lifts.
    @State private var scrub = HourMarker()
    /// Counts the hours picked by a tap, for the tick each one gets.
    @State private var taps = 0
    /// Where the strip of days and the charts are scrolled to, as one number they are both placed from.
    @State private var track: DayTrack
    /// The day in the middle of the strip while the days are moving. The chosen day (`selectedDay`), and with
    /// it everything under the day card, follows when they come to rest: redrawing the screen in the middle
    /// of a swipe made the swipe stumble.
    @State private var marker: DayMarker
    /// Which day's charts are on a scale of their own: the one the days rest on, a moment after they do.
    @State private var fit: ChartFit
    /// The day the table was last asked to show.
    @State private var jump: DayJump
    @State private var guide: Guide?
    @State private var copied = false
    /// Whether the live camera is playing.
    @State private var cameraOn = false
    /// Whether the "what to take" screen is up.
    @State private var showsGear = false
    /// Whether the sum behind the hour's score is being played.
    /// The hour whose sum is being played. The hour travels with the sheet itself: set beside a flag, the
    /// sheet opened on the hour of the time before.
    @State private var story: StoryHour?
    /// Whether a sheet as high as the screen has come all the way up over the page: nothing in the page moves then
    /// (`underSheet`). Not for the guide cards, over which half of the page is still seen.
    @State private var covered = false
    /// Whether the notes of the hour are up over the map.
    @State private var showsNotes = false
    /// Whether the small map is pinned over the forecast, and its picture of the place.
    @State private var pin = MapPin()
    @State private var still = MapStill()
    /// What the big map is made of: the small one's picture follows it.
    @AppStorage private var mapLook: MapLook
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    /// Whether the parts below the first screenful are on screen yet: the map, and the table or the charts.
    /// They are the expensive ones to make, and nobody sees them while the place slides in. Made with the
    /// rest, they held the slide back by a few tenths of a second; they are made a moment after it has begun,
    /// in the room they will take, so nothing moves when they arrive.
    @State private var settled = false
    /// The photograph, the months and the rest of what is known about the place itself. As it was when the place
    /// opened: a banner that came in later would push the page down under the reader.
    @State private var about: AboutEntry?
    /// The scene of its own on the day card, where the place had one when it opened and its drawing can be had:
    /// the card keeps its room from the first frame.
    @State private var scene: AboutScene?
    /// The drawing of that scene, once it is read, and whether the place has slid in and stands still: the web
    /// view that shows it is made then.
    @State private var drawing: String?
    @State private var arrived = false
    /// How far the page is over its photograph; nil at a place without one.
    @State private var pose: BannerPose?
    /// The facts about the place, for its card or its banner.
    @State private var words = AboutWords()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `day` is the day a list row was about, when the list was ranked for today or the weekend.
    init(place: Place, data: Dataset, about: AboutEntry?, now: Date, day: Int? = nil, scene: Bool = true) {
        self.place = place
        self.data = data
        let first = day.flatMap { place.day($0) } ?? place.currentDay(now: now) ?? place.days[0]
        _selectedDay = State(initialValue: day == nil ? nil : first.id)
        _jump = State(initialValue: DayJump(day: first.id))
        _track = State(initialValue: DayTrack(count: place.days.count, index: place.days.firstIndex(of: first) ?? 0))
        _marker = State(initialValue: DayMarker(place.days.firstIndex(of: first) ?? 0))
        _fit = State(initialValue: ChartFit(day: place.days.firstIndex(of: first) ?? 0))
        _about = State(initialValue: about)
        _scene = State(initialValue: scene ? about?.scene : nil)
        _pose = State(initialValue: about?.photo == nil ? nil : BannerPose())
        _mapLook = AppStorage(wrappedValue: .map, MapLook.key(place.world))
        Trace.log("place init \(place.id)")       // with the first `frame scene` after it: how long a place takes to open
    }

    private var now: Date { store.now }

    private var day: ForecastDay {
        selectedDay.flatMap { place.day($0) } ?? place.currentDay(now: now) ?? place.days[0]
    }

    /// The hour on the map: the one picked, else now on today, else the day's best.
    private var hour: Int {
        if let pickedHour, place.hours.indices.contains(pickedHour) { return pickedHour }
        return place.defaultHour(of: day, now: now)
    }

    var body: some View {
        let _ = Trace.log("screen")         // the whole screen is asked for again: the record shows how often
        let day = day, hour = hour
        let index = place.days.firstIndex(of: day) ?? 0
        let says = store.daySays(place)
        let say = says.indices.contains(index) ? says[index] : store.daySay(place, day: day)
        let sceneDrawing: String? = arrived ? drawing : nil
        ScrollViewReader { proxy in
            ScrollView {
                // Everything above the forecast keeps one height whatever the day says, so the table and the
                // charts stay where they are while the day changes. Only the camera differs, between today
                // and any other day, and it waits with that until it is in view.
                VStack(alignment: .leading, spacing: 26) {
                    SceneCard(say: say, room: says, track: track, marker: marker,
                              scores: place.days.map { place.hours[place.bestHour(of: $0)].score }, minScore: data.minScore,
                              scene: scene, drawing: sceneDrawing) {
                        // the sum behind the best hour of the day on the card; where there is none to tell, the card about scores
                        let shown = place.days.indices.contains(marker.index) ? place.days[marker.index] : day
                        let best = place.bestHour(of: shown)
                        if sum(at: best) != nil {
                            story = StoryHour(id: best)
                        } else {
                            show(.score)
                        }
                    }
                        .gesture(swipe)
                        .padding(.horizontal, 16)
                        .traced("scene")

                    // words about this place from the repository (`docs/app.json`): the same on every day
                    ForEach(store.notes(for: place)) { note in
                        NoteCard(note: note)
                            .padding(.horizontal, 16)
                    }

                    // New snow and an avalanche bulletin for the region: read it before leaving the piste. The card is
                    // there on every day of a forecast that has such a day, in a quieter voice on the others, so
                    // nothing under it moves when the day changes.
                    if let bulletin = place.ski?.avalanche {
                        let powder = place.ski?.rules?.powder ?? 10
                        if says.contains(where: { ($0.gear["fresh"] ?? 0) >= powder }) {
                            AvalancheCard(bulletin: bulletin, fresh: (say.gear["fresh"] ?? 0) >= powder)
                                .padding(.horizontal, 16)
                                .traced("avalanche")
                        }
                    }

                    CameraCard(place: place, day: day, now: now, site: URL(string: data.feedBase),
                               later: store.gear?.later ?? GearEngine.spareLater,
                               earlier: store.gear?.earlier ?? GearEngine.spareEarlier, playing: $cameraOn) {
                        if let today = place.day(place.clock.dayNumber(now)) { go(to: today) }
                    }
                    .gesture(swipe)
                    .padding(.horizontal, 16)
                    .traced("camera")
                    .id("camera")

                    if let engine = store.gear {
                        GearButton(world: place.world, say: say, engine: engine, owned: store.owned(place.world)) { showsGear = true }
                            .equatable()
                            .gesture(swipe)
                            .padding(.horizontal, 16)
                            .traced("gear")
                            .id("gear")
                    }

                    // about the place itself; where it has a photograph, that is behind "See more" on it
                    if let about, about.speaks, pose == nil {
                        AboutCard(place: place, entry: about, words: words)
                            .equatable()
                            .gesture(swipe)
                            .padding(.horizontal, 16)
                            .traced("about")
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Trace.space)).minY } action: { words.card(at: $0) }
                            .id("about")
                    }

                    // The map sits right above the forecast, with the notes of its hour a tap away, on the map
                    // itself: under it they were a screenful between the map and the charts.
                    MapCard(place: place, hour: hour, marker: scrub, live: settled, minScore: data.minScore, open: $showsNotes,
                            suit: store.suit, info: show,
                            // a tap on the line with an hour's score plays the sum of that very hour
                            explain: { asked in sum(at: asked) == nil ? nil : { story = StoryHour(id: asked) } }, swipe: swipe)
                        .padding(.horizontal, 16)
                        .traced("map")
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Trace.space)) } action: { pin.map = $0 }
                        // the picture for the small map is asked for once the big one has been looked at: by the
                        // time it has scrolled away the picture is there
                        .onScrollVisibilityChange(threshold: 0.5) { seen in
                            if seen, settled { still.take(of: place, look: mapLook, dark: scheme == .dark, scale: displayScale) }
                        }
                        .sheet(item: $story) { asked in
                            let hour = place.hours.indices.contains(asked.id) ? asked.id : hour
                            if let story = sum(at: hour) {
                                let dayWord = tr(word: place.clock.dayName(place.hours[hour].time, now: now, lower: true))
                                ScoreStoryView(story: story, place: place,
                                               when: tr("\(dayWord) at \(place.clock.hhmm(place.hours[hour].time))"),
                                               minScore: data.minScore)
                                    .environment(\.palette, palette)
                                    .textSizeTheAppIsMadeFor()
                            }
                        }
                        .id("map")

                    timeline(day: day, hour: hour)
                        .traced("timeline")
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Trace.space)) } action: { pin.forecast = $0 }
                        // what a link to the forecast scrolls to: the forecast with the room above it that
                        // the pinned map takes, so the Table / Charts switch lands under that map and not behind it
                        .background(alignment: .top) {
                            Color.clear
                                .frame(height: MapStrip.room)
                                .id("timeline")
                                .padding(.top, -MapStrip.room)
                        }

                    notes
                        .gesture(swipe)
                        .padding(.horizontal, 16)
                        .id("notes")
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)     // as wide as the screen, whatever is in it
                .headed {
                    if let about, let photo = about.photo, let pose {
                        PlaceBanner(place: place, entry: about, photo: photo, whereabouts: away(place.whereaboutsUnderName),
                                    words: words, pose: pose, shelf: store.photos) { turn(pose, proxy) }
                            .gesture(swipe)
                            .overlay(alignment: .bottom) { strip(.banner).modifier(StandsIn(pose: pose, bar: false)) }
                            .traced("banner")
                            .id("banner")
                    }
                }
                .coordinateSpace(.named(Trace.space))
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in Trace.log("page y=\(Trace.n(y))") }
            // where the page is, is what pins the small map and lets it go
            .onScrollGeometryChange(for: Int.self) { page in
                pin.zone(top: page.contentOffset.y + page.contentInsets.top,
                         bottom: page.contentOffset.y + page.containerSize.height - page.contentInsets.bottom)
            } action: { _, zone in
                pin.follow(zone)
            }
            .onScrollGeometryChange(for: ClosedRange<CGFloat>.self) { page in
                let top = page.contentOffset.y + page.contentInsets.top       // what is seen of the page, between its bars
                return top...max(top, page.contentOffset.y + page.containerSize.height - page.contentInsets.bottom)
            } action: { _, seen in
                pose?.follow(seen.lowerBound)
                words.seen(seen)
            }
            .onScrollPhaseChange { _, phase in
                pin.moving = phase != .idle
                pin.rehearse()
            }
            // The small map lies over the page, under the strip of days: laid into the page or into the bar
            // it would push the forecast down as it came, under the very finger that is on a chart.
            .overlay(alignment: .top) {
                PinnedMap(pin: pin, place: place, hour: hour, marker: scrub, still: still) {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.4)) { proxy.scrollTo("map", anchor: .top) }
                }
            }
            .safeAreaBar(edge: .top) {
                StripInBar(pose: pose) { strip(.strip) }
            }
            .modifier(BarOnBanner(pose: pose))
            .onAppear { apply(router.launch, proxy) }
            .onChange(of: router.launch) { apply(router.launch, proxy) }
        }
        .environment(\.underSheet, covered)
        .task(id: showsGear || story != nil) {
            // the page goes on until the sheet is up, and again from the moment it leaves
            let sheet = showsGear || story != nil
            if sheet {
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
            }
            if covered != sheet { covered = sheet }
        }
        .navigationTitle(place.name)        // what VoiceOver and the way back call this screen; the bar shows the two lines below
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $guide) { guide in
            GuideSheet(guide: guide).environment(\.palette, palette).textSizeTheAppIsMadeFor()
        }
        .sheet(isPresented: $showsGear) {
            if let engine = store.gear {
                GearSheet(place: place, say: store.daySay(place, day: self.day), engine: engine)
                    .environment(\.palette, palette)
                    .textSizeTheAppIsMadeFor()
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .onChange(of: data.generated) {       // hours are counted from the start of one forecast
            pickedHour = nil
            scrub.live = nil
        }
        .onChange(of: place.days.map(\.id), initial: true) { old, new in
            if old != new {
                // a newer forecast has other days: the rows are put back on the chosen one, without a move
                track.reset(count: place.days.count, index: place.days.firstIndex(of: self.day) ?? 0)
                marker.index = place.days.firstIndex(of: self.day) ?? 0
                fit.reset(to: marker.index)
            }
            // when the days come to rest, the screen turns to the day they rest on
            let days = place.days
            track.left = { fit.leave() }
            track.rested = { index in
                fit.rest(on: index)
                guard !track.held, days.indices.contains(index) else { return }
                let quiet = track.quiet
                track.quiet = false
                commit(days[index], moveTable: !quiet)
            }
        }
        .onChange(of: day.id) {
            Trace.log("day \(day.id - place.clock.dayNumber(now))")
            // a day chosen by something that is not a row (an hour of the table, midnight): the rows go there
            marker.index = index
            if track.middle != index { track.go(to: index, animated: !reduceMotion) }
        }
        .onDisappear { track.stop() }
        .task(id: about?.hasFacts == true) {        // (on a first start the index comes after the place has opened)
            if about?.hasFacts == true { words.came(await store.facts(place)) }
        }
        .task {
            guard scene != nil else { return }
            if let read = await store.scene(place) {
                drawing = read
            } else if !Task.isCancelled {       // no drawing after all: the plain card
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { scene = nil }
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(80))      // the first frame is out and the slide has begun
            settled = true
            try? await Task.sleep(for: .milliseconds(520))     // the slide is over: the scene's web view is made,
            while pin.moving, !Task.isCancelled {              // between two strokes: the first one of a start takes a moment
                try? await Task.sleep(for: .milliseconds(120))
            }
            arrived = true
            try? await Task.sleep(for: .milliseconds(380))     // the place stands still
            pose?.wanted = true
            pin.arrived = true
            pin.rehearse()
        }
    }

    /// The strip of days: in the bar, and at a place with a photograph also under that. One of the two is seen.
    private func strip(_ row: DayTrack.Row) -> some View {
        DayBar(place: place, minScore: data.minScore, now: now, marker: marker, track: track, row: row,
               tap: { go(to: $0) }, pass: passed)
            // The strip is a time axis and does not grow with the phone's text beyond the usual size:
            // one step larger and the day beside the middle touches the "Today" button, two and it is under it.
            .dynamicTypeSize(...DynamicTypeSize.large)
    }

    /// Opens the banner for the words about the place, or closes it. A page that was scrolled a little goes back
    /// to its head in the same move: that is where the name goes.
    private func turn(_ pose: BannerPose, _ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : BannerPose.ease) {
            pose.toggle()
            proxy.scrollTo("banner", anchor: .top)
        }
    }

    // MARK: picking

    /// A sideways drag on the screen, away from the strip and the charts, turns the days too.
    private var swipe: DaySwipe {
        DaySwipe(track: track) { index, rested in
            if place.days.indices.contains(index) { passed(place.days[index], rested: rested) }
        }
    }

    /// A day that was tapped, or asked for by a link or by the camera's way back to today. The strip, the
    /// charts and the table all set off for it at once; the rest of the screen turns to it when they arrive.
    private func go(to picked: ForecastDay) {
        Trace.log("go \(picked.id - place.clock.dayNumber(now))")
        let index = place.days.firstIndex(of: picked) ?? 0
        marker.index = index
        jump = DayJump(day: picked.id, count: jump.count + 1)
        track.go(to: index, animated: !reduceMotion)
    }

    /// Another day came to the middle of the strip under a finger, on the strip, on the charts or on the
    /// screen. Only the strip and the day card follow at once.
    private func passed(_ picked: ForecastDay, rested: Bool) {
        Trace.log("passed \(picked.id - place.clock.dayNumber(now)) rested=\(rested)")
        marker.index = place.days.firstIndex(of: picked) ?? marker.index
    }

    /// The days have come to rest: now the whole screen is about that day.
    private func commit(_ picked: ForecastDay, moveTable: Bool) {
        Trace.log("commit \(picked.id - place.clock.dayNumber(now))")
        choose(picked)
        // Asked again even when a tap has asked already: a table that was not on screen yet when the tap came
        // (a link that opens a place on another day) never heard it, and stayed on today.
        if moveTable { jump = DayJump(day: picked.id, count: jump.count + 1) }
    }

    /// The table was dragged so that another day lies at its leading edge. The strip turns to it; the
    /// screen follows once the hand is off the table, and the table stays where the hand left it.
    private func read(_ picked: ForecastDay, rested: Bool) {
        let index = place.days.firstIndex(of: picked) ?? 0
        marker.index = index
        track.held = !rested
        track.quiet = true
        track.go(to: index, animated: !reduceMotion)
    }

    private func choose(_ picked: ForecastDay) {
        guard picked.id != day.id else { return }
        pickedHour = nil
        selectedDay = picked.id
    }

    /// An hour tapped in the table or the charts goes on the map, and its day into the card. So does the hour
    /// a finger held on a chart was lifted from; that one has had its ticks on the way.
    private func pick(hour index: Int) {
        if scrub.live == nil, index != hour { taps += 1 }
        pickedHour = index
        if let owner = place.day(containing: index) { selectedDay = owner.id }
    }

    private func show(_ key: Guide.Key) {
        show(key, note: nil)
    }

    /// The sum behind an hour's score, on either side; nil where there is none to tell (an hour in the dark
    /// or with the lifts closed, a data file without the tables).
    private func sum(at hour: Int) -> ScoreStory? {
        guard place.hours.indices.contains(hour) else { return nil }
        switch place.kind {
        case .surf(let info): return ScoreStory.surf(info, hour: info.hours[hour], core: place.hours[hour])
        case .ski(let info): return ScoreStory.ski(info, hour: info.hours[hour], core: place.hours[hour])
        }
    }

    /// `note` is the short line a chart used to carry under its title: it is read here now. `fitted` is a
    /// chart that goes to the scale of the day in view: how high its curve stands is not the same number on
    /// every day, and the card says where to read it.
    private func show(_ key: Guide.Key, note: String?, fitted: Bool = false) {
        var card = Guides.guide(key, place: place, data: data)
        if let note { card.read.insert(note + ".", at: 0) }
        if fitted {
            card.read.append(tr("Once the days rest, this chart fills its height with the day in view. The numbers on the left say how big that is."))
        }
        if key == .score || key == .table {
            let from = Num.short(data.minScore)
            card.read.append(place.world == .ski
                ? tr("How a score comes about: it starts from the new snow and the snow on the ground, then the weather, the wind on the lifts and the cold add to it or take from it. Rain or closed lifts keep it low.")
                : tr("How a score comes about: it starts from the size of the waves at the beach, then the time between waves, the direction of the swell and the wind add to it or take from it. A flat sea, blown-out chop or waves far too big keep it low."))
            // home water or the home mountain, where this place has it
            let home: (points: Double, why: String?) = {
                switch place.kind {
                case .surf(let info): (info.bias, info.biasWhy)
                case .ski(let info): (info.bias, info.biasWhy)
                }
            }()
            if home.points != 0 {
                let sign = home.points > 0 ? "+" : "−"
                let points = Num.short(abs(home.points))
                let why = home.why.flatMap { $0.isEmpty ? nil : $0 } ?? tr("A place is rated against what it gets.")
                card.read.append(place.world == .ski
                    ? tr("Home mountain: \(sign)\(points) for a modest hour here, as far as a score of 5; an hour that is good by itself gets none. \(why)")
                    : tr("Home water: \(sign)\(points) for a modest hour here, as far as a score of 5; an hour that is good by itself gets none. \(why)"))
            }
            card.read.append(place.world == .ski
                ? tr("The colour of a score: pink is the best there is, 8 and up. From 6.5 it has the strong colour of this side, from \(from) (where the calendar starts) the calm one, and below that it is grey. Pink never means anything but the best. From 5 up a score is also set heavier with every point.")
                : tr("The colour of a score: orange is the best there is, 8 and up. From 6.5 it has the strong colour of this side, from \(from) (where the calendar starts) the calm one, and below that it is grey. Orange never means anything but the best. From 5 up a score is also set heavier with every point."))
        }
        if key == .table {
            card.read.append(place.world == .ski
                ? tr("The table runs hour by hour from two hours before the lifts open to two hours after they close: the time you are on the way up or down. Only lift hours have a score.")
                : tr("The table runs hour by hour from two hours before first light to two hours after dark: the time you are on the way, in the water or packing up. Only daylight hours have a score."))
            card.read.append(place.world == .ski
                ? tr("The columns a shade darker are hours with the lifts closed: there to see what the morning starts from and the evening ends in.")
                : tr("The columns a shade darker are hours without daylight: there to see what you paddle out into at first light and come in from at dusk."))
        }
        if key == .wind, note == nil {
            card.read.append(tr("The dots: green is good for the day, blue-grey is so-so, red is bad. A faint dot is a number that is neither, like the water or the tide."))
            card.read.append(tr("The wind's arrow and word have the same colours: green from the land, blue-grey along the beach, red from the sea."))
            card.read.append(tr("Orange is kept for the best: a score of 8 or more, and a window on the charts."))
        }
        guide = card
    }

    /// What a link asked for beyond the place itself.
    private func apply(_ launch: DetailLaunch?, _ proxy: ScrollViewProxy) {
        guard let launch, launch.id == place.id else { return }
        router.launch = nil
        if let view = launch.view, view == "table" || view == "charts" { viewMode = view }
        if let key = launch.guide { show(key) }
        if launch.play == true { cameraOn = true }
        if launch.section == "suggested" { showsGear = true }
        Task {      // once the screen has settled, like a tap would find it
            try? await Task.sleep(for: .milliseconds(350))
            if let offset = launch.day, let wanted = place.day(place.clock.dayNumber(now) + offset) { go(to: wanted) }
            if launch.section == "about", let pose {
                turn(pose, proxy)
            } else if let section = launch.section {
                proxy.scrollTo(section, anchor: .top)
            }
            if launch.notes == true { showsNotes = true }
            if launch.story == true {
                let best = place.bestHour(of: launch.day.flatMap { place.day(place.clock.dayNumber(now) + $0) } ?? day)
                if sum(at: best) != nil { story = StoryHour(id: best) }
            }
        }
    }

    // MARK: the hours

    private func timeline(day: ForecastDay, hour: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Picker(tr("Show the forecast as"), selection: $viewMode) {
                    Text(tr("Table")).tag("table")
                    Text(tr("Charts")).tag("charts")
                }
                .pickerStyle(.segmented)
                InfoButton(key: viewMode == "charts" ? .score : .table,
                           about: viewMode == "charts" ? tr("the charts") : tr("the table"), action: show)
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)

            if viewMode == "charts" {
                ForecastCharts(place: place, data: data, now: now, selectedHour: hour, marker: scrub, track: track, fit: fit, live: settled,
                               pass: passed, pick: pick(hour:), info: { show($0, note: $1, fitted: $2) })
            } else {
                ForecastTable(place: place, stamp: data.generated, minScore: data.minScore, now: now, selectedHour: hour, shown: day.id, jump: jump,
                              live: settled, leading: read, pick: pick(hour:))
            }
        }
    }

    // MARK: about the place

    private var facts: String {
        var text = place.whereabouts + ". "
        switch place.kind {
        case .surf(let info):
            text += tr("Faces \(Geo.compass(info.facing)). Works on swell from \(Geo.compass(info.good.start)) round to \(Geo.compass(info.good.end)).")
        case .ski(let info):
            text += tr("Lifts from \(info.base) to \(info.top) m; the weather is for \(info.elevation) m.")
        }
        if let notes = place.notes, !notes.isEmpty { text += " " + notes }
        return text
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(facts)
                .font(.subheadline)
                .foregroundStyle(palette.ink)

            // on one line where they fit; the bulletin on a line of its own where they do not
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    webcamLink
                    mapsLink
                    bulletinLink
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        webcamLink
                        mapsLink
                    }
                    bulletinLink
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)

            VStack(alignment: .leading, spacing: 6) {
                Text(place.world == .ski ? tr("Times are local to the resort (\(place.clock.city)). Beyond about 3 days the forecast is rough.") : tr("Times are local to the spot (\(place.clock.city)). Beyond about 3 days the forecast is rough."))
                switch place.kind {
                case .surf:
                    Text(tr("Waves are the median of five wave models, the wind that of four over the water by the beach."))
                case .ski(let info):
                    let metres = info.elevation.formatted()
                    Text(tr("For \(metres) m, two thirds of the way up the lifts. Snow on the ground is an estimate from the weather model, not the resort's snow report."))
                }
            }
            .font(.footnote)
            .foregroundStyle(palette.muted)

            FeedbackCard(place: place, data: data, day: day, hour: hour)
        }
    }

    @ViewBuilder private var webcamLink: some View {
        if let webcam = place.webcam {
            Link(destination: webcam) {
                Label(tr("Check the webcam"), systemImage: "video")
            }
        }
    }

    @ViewBuilder private var mapsLink: some View {
        if place.latitude != nil {
            Menu {
                MapsLinks(place: place)
            } label: {
                Label(tr("Open in Maps"), systemImage: "map")
            }
            .accessibilityIdentifier("open-in-maps")
        }
    }

    /// The official avalanche bulletin of the resort's region, where the forecast knows one.
    @ViewBuilder private var bulletinLink: some View {
        if let bulletin = place.ski?.avalanche {
            Link(destination: bulletin) {
                Label(tr("Avalanche bulletin"), systemImage: "mountain.2")
            }
        }
    }

    // MARK: the bar

    /// Where the place is, for the line under its name. How far it is comes first: a long region may be cut
    /// short, that should not be.
    private func away(_ region: String) -> String {
        [store.away(place), region].compactMap(\.self).joined(separator: " · ")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        let starred = store.isFavourite(place.ref)
        // The name, and under it where the place is, right after the way back at every place. Left to itself
        // the bar puts a title that is short enough in the middle and a longer one at the leading edge:
        // "Uludağ" sat in the middle and "Scheveningen" at the side. In the bar's own two places for a title,
        // each as wide as its place, they are at the side whatever their length. At a place with a photograph
        // they come in as the large name on it scrolls away.
        ToolbarItem(placement: .title) {
            Text(place.name)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("place-title")
                .modifier(ComesIntoBar(pose: pose))
        }
        ToolbarItem(placement: .subtitle) {
            Text(away(place.whereabouts))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("place-where")
                .modifier(ComesIntoBar(pose: pose))
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                store.toggleFavourite(place.ref)
            } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .symbolEffect(.bounce, value: starred)
            }
            .accessibilityLabel(place.world == .ski ? (starred ? tr("Remove from my resorts") : tr("Add to my resorts")) : (starred ? tr("Remove from my spots") : tr("Add to my spots")))
            .sensoryFeedback(.impact(weight: .light), trigger: starred)

            Menu {
                let scores = data.calendarScores
                let from = scores.contains(calendarFrom) ? calendarFrom : scores.first ?? data.minScore
                if scores.count > 1 {
                    // one feed holds every window; the stricter ones only the stretches from that score up
                    Picker(tr("In my calendar from a score of"), selection: $calendarFrom) {
                        ForEach(scores, id: \.self) { score in
                            Text(tr("\(Num.short(score)) and up")).tag(score == scores.first ? 0 : score)
                        }
                    }
                    .pickerStyle(.menu)
                }
                if let feed = data.feedURL(for: place, from: from) {
                    let what = place.world == .ski ? tr("Good days at \(place.name) that score \(Num.short(from)) or more, as calendar events") : tr("Windows at \(place.name) that score \(Num.short(from)) or more, as calendar events")
                    // Every event carries a reminder (`calendar_alarm` in `config.json`); the iPhone's calendar drops
                    // it from a subscription unless told not to. The page's pop-up says the same. It is said here,
                    // above the buttons: a menu shows words only at the head of a section.
                    let rings = data.calendarAlarm.map { tr("Each event has a reminder at \($0) on its day. On iPhone it only rings after you switch off \"Remove Alarms\" for this calendar: in Settings, under Apps, Calendar, at the subscribed calendar.") }
                    Section(rings.map { what + ".\n\n" + $0 } ?? what) {
                        Button(tr("Subscribe in Calendar"), systemImage: "calendar.badge.plus") {
                            if let url = webcal(feed) { openURL(url) }
                        }
                        Button(tr("Add to Google Calendar"), systemImage: "globe") {
                            if let url = google(feed) { openURL(url) }
                        }
                        Button(copied ? tr("Copied") : tr("Copy the feed link"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = feed.absoluteString
                            copied = true
                        }
                    }
                }
            } label: {
                Image(systemName: "calendar.badge.plus")
            }
            .accessibilityLabel(tr("Subscribe to calendar"))
        }
    }

    /// Calendar apps take a feed as `webcal:`; Google's add-by-link refuses `https:`.
    private func webcal(_ feed: URL) -> URL? {
        var parts = URLComponents(url: feed, resolvingAgainstBaseURL: false)
        parts?.scheme = "webcal"
        return parts?.url
    }

    private func google(_ feed: URL) -> URL? {
        guard let link = webcal(feed)?.absoluteString else { return nil }
        var parts = URLComponents(string: "https://calendar.google.com/calendar/r")
        parts?.queryItems = [URLQueryItem(name: "cid", value: link)]
        return parts?.url
    }
}

/// The line about the avalanche bulletin under the day card of a resort: on a day with new snow it asks to read
/// the bulletin before leaving the piste, on the other days of such a forecast it says so more quietly. Both
/// texts are laid out, so the card is as high on one day as on the next.
private struct AvalancheCard: View {
    let bulletin: URL
    /// Whether the day on the card has enough new snow to be a powder day.
    let fresh: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        let today = tr("New snow on this day. Before you leave the piste, read the avalanche bulletin.")
        let other = tr("New snow is in this forecast. On those days, the avalanche bulletin comes before the open slopes.")
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "snowflake")
                .font(.title3)
                .foregroundStyle(fresh ? palette.tint : palette.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .topLeading) {
                    Text(today).foregroundStyle(palette.ink).opacity(fresh ? 1 : 0).accessibilityHidden(!fresh)
                    Text(other).foregroundStyle(palette.muted).opacity(fresh ? 0 : 1).accessibilityHidden(fresh)
                }
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                Link(tr("Avalanche bulletin"), destination: bulletin)
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .animation(.easeInOut(duration: 0.25), value: fresh)
    }
}

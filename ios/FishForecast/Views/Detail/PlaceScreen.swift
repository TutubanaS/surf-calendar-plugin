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
                PlaceDetail(place: place, data: data, now: store.now, day: link.day)
            } else {
                ContentUnavailableView("Not in the forecast", systemImage: "questionmark.circle",
                                       description: Text("This \(ref.world.one) is no longer part of the forecast."))
            }
        }
        .background(palette.ground.ignoresSafeArea())
        .environment(\.palette, palette)
        .tint(palette.tint)
    }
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
    /// The day the table or the charts are showing first, as they report it.
    @State private var leadingDay: Int?
    /// The day they were last asked to show.
    @State private var jump: DayJump
    @State private var guide: Guide?
    @State private var copied = false
    /// Whether the live camera is playing.
    @State private var cameraOn = false

    /// `day` is the day a list row was about, when the list was ranked for today or the weekend.
    init(place: Place, data: Dataset, now: Date, day: Int? = nil) {
        self.place = place
        self.data = data
        let first = day.flatMap { place.day($0) } ?? place.currentDay(now: now) ?? place.days[0]
        _selectedDay = State(initialValue: day == nil ? nil : first.id)
        _jump = State(initialValue: DayJump(day: first.id))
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
        let day = day, hour = hour
        let say = store.daySay(place, day: day)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    SceneCard(say: say)
                        .padding(.horizontal, 16)

                    CameraCard(place: place, day: day, now: now, site: URL(string: data.feedBase),
                               later: store.gear?.later ?? GearEngine.spareLater,
                               earlier: store.gear?.earlier ?? GearEngine.spareEarlier, playing: $cameraOn) {
                        if let today = place.day(place.clock.dayNumber(now)) { pick(today) }
                    }
                    .padding(.horizontal, 16)
                    .id("camera")

                    if let engine = store.gear {
                        GearSection(world: place.world, say: say, engine: engine)
                            .equatable()
                            .id("gear")
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        WindMap(place: place, hour: hour)
                        FactsView(report: HourFacts.report(place, hour: hour, suit: store.suit), minScore: data.minScore, info: show)
                    }
                    .padding(.horizontal, 16)
                    .id("map")

                    timeline(hour: hour)
                        .id("timeline")

                    notes
                        .padding(.horizontal, 16)
                        .id("notes")
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .safeAreaBar(edge: .top) {
                DayBar(place: place, minScore: data.minScore, now: now, selected: day.id,
                       inView: leadingDay == day.id ? nil : leadingDay, pick: pick)
            }
            .onAppear { apply(router.launch, proxy) }
            .onChange(of: router.launch) { apply(router.launch, proxy) }
        }
        .navigationTitle(place.name)
        .navigationSubtitle([place.region, place.countryName].filter { !$0.isEmpty }.joined(separator: ", "))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $guide) { guide in
            GuideSheet(guide: guide).environment(\.palette, palette)
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
        .sensoryFeedback(.selection, trigger: pickedHour)
        .onChange(of: data.generated) { pickedHour = nil }      // hours are counted from the start of one forecast
    }

    // MARK: picking

    private func pick(_ picked: ForecastDay) {
        selectedDay = picked.id
        pickedHour = nil
        jump = DayJump(day: picked.id, count: jump.count + 1)
    }

    /// An hour tapped in the table or the charts goes on the map, and its day into the card.
    private func pick(hour index: Int) {
        pickedHour = index
        if let owner = place.day(containing: index) { selectedDay = owner.id }
    }

    private func show(_ key: Guide.Key) {
        guide = Guides.guide(key, place: place, data: data)
    }

    /// What a link asked for beyond the place itself.
    private func apply(_ launch: DetailLaunch?, _ proxy: ScrollViewProxy) {
        guard let launch, launch.id == place.id else { return }
        router.launch = nil
        if let view = launch.view, view == "table" || view == "charts" { viewMode = view }
        if let key = launch.guide { show(key) }
        if launch.play == true { cameraOn = true }
        Task {      // once the screen has settled, like a tap would find it
            try? await Task.sleep(for: .milliseconds(350))
            if let offset = launch.day, let wanted = place.day(place.clock.dayNumber(now) + offset) { pick(wanted) }
            if let section = launch.section { proxy.scrollTo(section, anchor: .top) }
        }
    }

    // MARK: the hours

    private func timeline(hour: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Picker("Show the forecast as", selection: $viewMode) {
                    Text("Table").tag("table")
                    Text("Charts").tag("charts")
                }
                .pickerStyle(.segmented)
                InfoButton(key: viewMode == "charts" ? .score : .table,
                           about: viewMode == "charts" ? "the charts" : "the table", action: show)
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)

            if viewMode == "charts" {
                ForecastCharts(place: place, data: data, now: now, selectedHour: hour, jump: jump, leadingDay: $leadingDay,
                               pick: pick(hour:), info: show)
            } else {
                ForecastTable(place: place, minScore: data.minScore, now: now, selectedHour: hour, jump: jump,
                              leadingDay: $leadingDay, pick: pick(hour:))
            }
        }
    }

    // MARK: about the place

    private var facts: String {
        var text = [place.region, place.countryName].filter { !$0.isEmpty }.joined(separator: ", ") + ". "
        switch place.kind {
        case .surf(let info):
            text += "Faces \(Geo.compass(info.facing)). Works on swell from \(Geo.compass(info.good.start)) round to \(Geo.compass(info.good.end))."
        case .ski(let info):
            text += "Lifts from \(info.base) to \(info.top) m; the weather is for \(info.elevation) m."
        }
        if let notes = place.notes, !notes.isEmpty { text += " " + notes }
        return text
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(facts)
                .font(.subheadline)
                .foregroundStyle(palette.ink)

            HStack(spacing: 10) {
                if let webcam = place.webcam {
                    Link(destination: webcam) {
                        Label("Check the webcam", systemImage: "video")
                    }
                }
                if let maps = mapsURL {
                    Link(destination: maps) {
                        Label("Open in Maps", systemImage: "map")
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)

            VStack(alignment: .leading, spacing: 6) {
                Text("Times are local to the \(place.world.one) (\(place.clock.city)). Beyond about 3 days the forecast is rough.")
                switch place.kind {
                case .surf:
                    Text("Forecast data from [Open-Meteo](https://open-meteo.com): waves are the median of five wave models, wind and weather come from the best local model.")
                case .ski(let info):
                    Text("Forecast data from [Open-Meteo](https://open-meteo.com), for \(info.elevation) m, two thirds of the way up the lifts. Snow on the ground is an estimate from the weather model, not the resort's snow report.")
                }
            }
            .font(.footnote)
            .foregroundStyle(palette.muted)
        }
    }

    private var mapsURL: URL? {
        guard let latitude = place.latitude, let longitude = place.longitude else { return nil }
        var parts = URLComponents(string: "https://maps.apple.com/")
        parts?.queryItems = [URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"), URLQueryItem(name: "q", value: place.name)]
        return parts?.url
    }

    // MARK: the bar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        let starred = store.isFavourite(place.ref)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                store.toggleFavourite(place.ref)
            } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .symbolEffect(.bounce, value: starred)
            }
            .accessibilityLabel(starred ? "Remove from \(place.world.mine.lowercased())" : "Add to \(place.world.mine.lowercased())")
            .sensoryFeedback(.impact(weight: .light), trigger: starred)

            Menu {
                let scores = data.calendarScores
                let from = scores.contains(calendarFrom) ? calendarFrom : scores.first ?? data.minScore
                let what = place.world == .ski ? "Good days" : "Windows"
                if scores.count > 1 {
                    // one feed holds every window; the stricter ones only the stretches from that score up
                    Picker("In my calendar from a score of", selection: $calendarFrom) {
                        ForEach(scores, id: \.self) { score in
                            Text("\(Num.short(score)) and up").tag(score == scores.first ? 0 : score)
                        }
                    }
                    .pickerStyle(.menu)
                }
                if let feed = data.feedURL(for: place, from: from) {
                    Section("\(what) at \(place.name) that score \(Num.short(from)) or more, as calendar events") {
                        Button("Subscribe in Calendar", systemImage: "calendar.badge.plus") {
                            if let url = webcal(feed) { openURL(url) }
                        }
                        Button("Add to Google Calendar", systemImage: "globe") {
                            if let url = google(feed) { openURL(url) }
                        }
                        Button(copied ? "Copied" : "Copy the feed link", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = feed.absoluteString
                            copied = true
                        }
                    }
                }
            } label: {
                Image(systemName: "calendar.badge.plus")
            }
            .accessibilityLabel("Subscribe to calendar")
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

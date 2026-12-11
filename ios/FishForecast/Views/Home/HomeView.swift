import SwiftUI

/// One side of the app: the headline about your places, then the places themselves.
struct HomeView: View {
    let world: World
    @Binding var path: [PlaceLink]

    @Environment(ForecastStore.self) private var store
    @AppStorage private var savedScope: String
    @State private var guide: Guide?

    init(world: World, path: Binding<[PlaceLink]>) {
        self.world = world
        _path = path
        _savedScope = AppStorage(wrappedValue: "", "scope.\(world.rawValue)")
    }

    private var palette: Palette { .of(world) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let data = store.dataset(world) {
                    forecast(data)
                } else if case .failed(let message) = store.phase(world) {
                    failure(message)
                } else {
                    loading
                }
            }
            .background(palette.ground.ignoresSafeArea())
            .navigationTitle(world == .surf ? "Surf" : "Ski & snowboard")
            .navigationDestination(for: PlaceLink.self) { PlaceScreen(link: $0) }
            .sheet(item: $guide) { guide in
                GuideSheet(guide: guide).environment(\.palette, palette)
            }
        }
        .environment(\.palette, palette)
        .tint(palette.tint)
    }

    // MARK: the forecast

    /// "my", or a country code. Starts on your own places when you have any.
    private func scope(_ data: Dataset) -> String {
        if savedScope == "my" || data.countries.contains(where: { $0.code == savedScope }) { return savedScope }
        if !(store.mine(world).isEmpty) { return "my" }
        return data.countries.first?.code ?? "my"
    }

    private func forecast(_ data: Dataset) -> some View {
        let scope = scope(data)
        let mine = store.mine(world)
        let places = store.ranked(scope == "my" ? mine : data.places.filter { $0.country == scope }, in: world)
        let headline = store.headline(world)
        return List {
            Section {
                if let headline {
                    HeroCard(headline: headline, place: headline.target.flatMap(store.place), data: data, now: store.now) {
                        if let target = headline.target { path.append(PlaceLink(target)) }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }

            Section {
                if places.isEmpty {
                    Text("No \(world.many) here yet. Star a \(world.one) in another list to follow it.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .listRowBackground(palette.surface)
                } else {
                    ForEach(places) { place in
                        row(place, showsCountry: scope == "my")
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 10) {
                    ScopeBar(world: world, mine: mine.count, countries: data.countries, selection: scope) { picked in
                        withAnimation(.snappy(duration: 0.25)) { savedScope = picked }
                    }
                    WhenPicker(span: places.first.map { Overview.span($0, in: store.when, now: store.now) })
                }
                .listRowInsets(EdgeInsets())
                .textCase(nil)
            } footer: {
                Text(store.refreshError.map { "\($0) Showing the forecast from \(Overview.stamp(data.generated))." }
                     ?? "\(Overview.updated(data.generated)). The forecast is rebuilt every 3 hours from Open-Meteo data.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .padding(.top, 6)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .contentMargins(.top, 4, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("How it works", systemImage: "info.circle") {
                    guide = Guides.guide(.page, place: nil, data: data)
                }
            }
        }
    }

    private func row(_ place: Place, showsCountry: Bool) -> some View {
        let starred = store.isFavourite(place.ref)
        let summary = store.summary(place)
        // a list for today or the weekend opens the day its line is about
        return NavigationLink(value: PlaceLink(place.ref, day: store.when == .all ? nil : summary?.day)) {
            PlaceRow(place: place, summary: summary, minScore: store.dataset(world)?.minScore ?? 5,
                     showsCountry: showsCountry, starred: starred && !showsCountry)
        }
        .listRowBackground(palette.surface)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                withAnimation { store.toggleFavourite(place.ref) }
            } label: {
                Label(starred ? "Remove" : "Star", systemImage: starred ? "star.slash.fill" : "star.fill")
            }
            .tint(palette.tint)
        }
        .contextMenu {
            Button {
                withAnimation { store.toggleFavourite(place.ref) }
            } label: {
                Label(starred ? "Remove from \(world.mine.lowercased())" : "Add to \(world.mine.lowercased())",
                      systemImage: starred ? "star.slash" : "star")
            }
        }
    }

    // MARK: before there is a forecast

    private var loading: some View {
        List {
            Section {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "Scheveningen beach")
                            .font(.body.weight(.semibold))
                        Text(verbatim: "Today 15:00–17:00, 1.8m 7s NNW")
                            .font(.subheadline)
                    }
                    .foregroundStyle(palette.muted)
                    .listRowBackground(palette.surface)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityLabel("Loading the forecast")
    }

    private func failure(_ message: String) -> some View {
        ContentUnavailableView {
            Label("No forecast yet", systemImage: "wifi.slash")
        } description: {
            Text("\(message) The forecast is read from GitHub, where it is rebuilt every 3 hours.")
        } actions: {
            Button("Try again") {
                Task { await store.refresh() }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// The lists a home screen can show: your own places, or one country.
private struct ScopeBar: View {
    let world: World
    let mine: Int
    let countries: [Dataset.Country]
    let selection: String
    let pick: (String) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("my", world.mine, mine)
                ForEach(countries) { country in
                    chip(country.code, country.name, country.count)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func chip(_ code: String, _ name: String, _ count: Int) -> some View {
        let on = code == selection
        return Button {
            pick(code)
        } label: {
            HStack(spacing: 6) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: "\(count)")
                    .font(.figure(.footnote, weight: .semibold))
                    .opacity(0.7)
            }
            .foregroundStyle(on ? palette.ground : palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(on ? AnyShapeStyle(palette.ink) : AnyShapeStyle(palette.surface), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(count) \(world.many)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The stretch the list is ranked for: today, this weekend, or the whole forecast.
struct WhenPicker: View {
    /// The dates the chosen stretch stands for at the first place of the list: "Sat 12 – Sun 13".
    let span: String?
    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 6) {
            Picker("When", selection: $store.when.animation(.snappy(duration: 0.25))) {
                ForEach(When.allCases) { when in
                    Text(when.title).tag(when)
                }
            }
            .pickerStyle(.segmented)
            if let span {
                Text("Best \(store.when.phrase): \(span)")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .padding(.leading, 4)
            }
        }
        .padding(.bottom, 4)
    }
}

/// One place in a list: its name, what is coming, and the score that goes with it.
struct PlaceRow: View {
    let place: Place
    let summary: PlaceSummary?
    let minScore: Double
    var showsCountry = false
    var starred = false
    var showsWorld = false
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            if showsWorld {
                Image(systemName: place.world == .surf ? "water.waves" : "mountain.2.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .frame(width: 26)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(place.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                    if showsCountry {
                        Text(place.country)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.muted)
                    }
                    if starred {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.muted)
                            .accessibilityLabel("In \(place.world.mine.lowercased())")
                    }
                }
                if let summary {
                    HStack(spacing: 6) {
                        if summary.hasWindow {
                            Circle()
                                .fill(palette.dot)
                                .frame(width: 7, height: 7)
                                .accessibilityLabel(place.world == .ski ? "Good stretch coming" : "Window coming")
                        }
                        ViewThatFits(in: .horizontal) {       // the conditions when they fit, else the time alone
                            Text(summary.line).lineLimit(1)
                            Text(summary.when).lineLimit(1)
                            Text(summary.when)                // at the largest text sizes even that takes two lines
                        }
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                    }
                }
            }
            .layoutPriority(1)          // the words get the room first; the gap takes what is left
            Spacer(minLength: 8)
            if let symbol = CameraKind(place).symbol {
                // a camera that plays here; a yellow one only plays on its own site
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundStyle(place.cam == nil ? Signal.sun : palette.muted)
                    .accessibilityLabel(place.cam == nil ? "Camera on its own site" : "Live camera")
            }
            if let score = summary?.score {
                ScoreText(score: score, minScore: minScore)
                    .fixedSize()
                    .accessibilityLabel("\(Num.short(score)) out of 10")
            } else if summary != nil {
                Text(verbatim: "–")
                    .font(.figure(.title2))
                    .foregroundStyle(palette.muted)
                    .accessibilityLabel("No score")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

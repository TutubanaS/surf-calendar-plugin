import SwiftUI

/// One side of the app: the headline about your places, then the places themselves.
struct HomeView: View {
    let world: World
    @Binding var path: [PlaceLink]

    var body: some View {
        let palette = Palette.of(world)
        NavigationStack(path: $path) {
            // The list is a view of its own that does not hold the path. Opening a place, coming back and
            // switching tabs all change the path, and would otherwise run the whole list again each time.
            HomeList(world: world) { path.append($0) }
                .equatable()
        }
        .environment(\.palette, palette)
        .tint(palette.tint)
    }
}

/// The headline, the pickers and the places of one side.
private struct HomeList: View, Equatable {
    /// The air between the parts of the screen: the card, the chips, the stretch and the list.
    static let gap: CGFloat = 18

    let world: World
    /// Opens a place from the headline card.
    let open: (PlaceLink) -> Void

    @Environment(ForecastStore.self) private var store
    @AppStorage private var savedScope: String
    @State private var guide: Guide?
    /// Naming a new list, and the list whose places are being chosen.
    @State private var naming = false
    @State private var newName = ""
    @State private var editing: PlaceList?
    @AppStorage("theme") private var theme = "system"
    @AppStorage("language") private var language = ""
    @AppStorage("morning") private var morning = false
    @Environment(Router.self) private var router
    /// The reader's lists are trembling, each with a button to delete it; and whether the touch under way is theirs.
    @State private var trembling = false
    @State private var kept = false

    init(world: World, open: @escaping (PlaceLink) -> Void) {
        self.world = world
        self.open = open
        _savedScope = AppStorage(wrappedValue: "", "scope.\(world.rawValue)")
    }

    nonisolated static func == (a: HomeList, b: HomeList) -> Bool { a.world == b.world }

    private var palette: Palette { .of(world) }

    var body: some View {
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
        .navigationTitle(world == .surf ? tr("Surf") : tr("Ski & snowboard"))
        .navigationDestination(for: PlaceLink.self) { PlaceScreen(link: $0) }
        .sheet(item: $guide) { shown in
            GuideSheet(guide: shown, tour: shown.key == .page ? {
                guide = nil
                Task {      // once the card is down: two things cannot be put up at the same time
                    try? await Task.sleep(for: .milliseconds(450))
                    router.showsTour = true
                }
            } : nil)
            .environment(\.palette, palette)
            .textSizeTheAppIsMadeFor()
        }
    }

    // MARK: the forecast

    /// "my", a country code, or "list:<id>" for a list of the reader's own. Starts on your own places when you have any.
    private func scope(_ data: Dataset) -> String {
        if savedScope == "my" || data.countries.contains(where: { $0.code == savedScope }) { return savedScope }
        if store.lists.contains(where: { "list:\($0.id)" == savedScope && $0.world == world }) { return savedScope }
        if !(store.mine(world).isEmpty) { return "my" }
        return data.countries.first?.code ?? "my"
    }

    private func forecast(_ data: Dataset) -> some View {
        let scope = scope(data)
        let mine = store.mine(world)
        let list = store.lists.first { "list:\($0.id)" == scope }
        let shown = scope == "my" ? mine : list.map { list in data.places.filter { list.places.contains($0.id) } }
            ?? data.places.filter { $0.country == scope }
        let places = store.ranked(shown, in: world)
        // the card at the top is about the list under it; on the reader's own places it can also be about
        // one place of their choice, the nearest, or simply the next window
        let lead = store.lead(world)
        let headline = scope == "my" && lead != "best"
            ? store.headline(world)
            : store.headline(world, among: shown,
                             name: scope == "my" ? (world == .ski ? tr("your resorts") : tr("your spots")) : list?.name ?? data.countries.first { $0.code == scope }.map { Lang.country($0.code, $0.name) } ?? tr("this list"),
                             own: scope == "my")
        return List {
            Section {
                if let headline {
                    HeroCard(headline: headline, place: headline.target.flatMap(store.place), data: data, now: store.now,
                             horizon: store.horizon, setHorizon: { store.horizon = $0 },
                             lead: store.lead(world), choices: mine, setLead: { store.setLead($0, for: world) }) {
                        if let target = headline.target { open(PlaceLink(target)) }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                ForEach(store.notes(for: nil)) { note in
                    NoteCard(note: note)
                        .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            Section {
                // What the list under it is: whose places, ranked for which stretch. It heads the card like a
                // row of its own, in the side's colour, and follows the chip and the stretch chosen above.
                if let first = places.first {
                    ListLead(title: scope == "my" ? tr(word: world.mine) : list?.name ?? data.countries.first { $0.code == scope }.map { Lang.country($0.code, $0.name) } ?? "",
                             mark: scope == "my" ? .symbol("star.fill") : list != nil ? .symbol("list.bullet") : ScopeBar.flag(scope).map { .flag($0) } ?? .symbol("globe.europe.africa.fill"),
                             stretch: tr(word: store.when.phrase), span: Overview.span(first, in: store.when, now: store.now),
                             nearest: store.order == .nearest && store.here != nil)
                        .listRowBackground(LinearGradient(colors: [palette.heroTop, palette.heroBottom], startPoint: .top, endPoint: .bottom))
                        .listRowSeparator(.hidden)
                }
                if let list {
                    Button {
                        editing = list
                    } label: {
                        Label(places.isEmpty ? (world == .ski ? tr("Add resorts to \(list.name)") : tr("Add spots to \(list.name)")) : world == .ski ? tr("Add or remove resorts") : tr("Add or remove spots"), systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.tint)
                    }
                    .listRowBackground(palette.surface)
                }
                if places.isEmpty, list == nil {
                    Text(world == .ski ? tr("No resorts here yet. Star a resort in another list to follow it.") : tr("No spots here yet. Star a spot in another list to follow it."))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .listRowBackground(palette.surface)
                } else {
                    ForEach(places) { place in
                        row(place, showsCountry: scope == "my")
                    }
                }
            } header: {
                // one rhythm down the screen: the card, the chips, the stretch, the list, each with the same air
                VStack(alignment: .leading, spacing: HomeList.gap) {
                    ScopeBar(world: world, mine: mine.count, lists: store.lists.filter { $0.world == world }, countries: data.countries,
                             selection: scope, add: { newName = ""; naming = true },
                             remove: { id in withAnimation(.snappy(duration: 0.25)) { store.removeList(id) } },
                             keep: { kept = true }, trembling: $trembling) { picked in
                        withAnimation(.snappy(duration: 0.25)) { savedScope = picked }
                    }
                    HStack(spacing: 8) {
                        WhenPicker()
                        OrderButton()
                    }
                }
                .padding(.bottom, HomeList.gap - 2)
                .listRowInsets(EdgeInsets())
                .textCase(nil)
            } footer: {
                Text(store.refreshError.map { tr("\($0) Showing the forecast from \(Overview.stamp(data.generated)).") }
                     ?? tr("\(Overview.updated(data.generated)). The forecast is rebuilt every 3 hours."))
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .padding(.top, 10)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(HomeList.gap)
        .contentMargins(.top, 4, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .refreshable { await store.refresh() }
        // a tap anywhere but on the trembling lists puts them at rest again
        .simultaneousGesture(TapGesture().onEnded {
            guard trembling else { return }
            Task { @MainActor in
                if kept { kept = false } else { withAnimation(.snappy(duration: 0.2)) { trembling = false } }
            }
        }, including: trembling ? .all : .subviews)       // only while they tremble: otherwise it takes the taps meant for the rows
        .alert(tr("A list of your own"), isPresented: $naming) {
            TextField(tr("Its name"), text: $newName)
            Button(tr("Create")) {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                let list = store.addList(name, world: world)
                savedScope = "list:\(list.id)"
                editing = list
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(world == .ski ? tr("Give it a name, then put the resorts you want in it.") : tr("Give it a name, then put the spots you want in it."))
        }
        .sheet(item: $editing) { list in
            ListEditor(id: list.id, world: world).environment(\.palette, palette).textSizeTheAppIsMadeFor()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(tr("How it works"), systemImage: "info.circle") {
                    guide = Guides.guide(.page, place: nil, data: data)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(tr("Appearance"), selection: $theme) {
                        Label(tr("Light"), systemImage: "sun.max").tag("light")
                        Label(tr("Dark"), systemImage: "moon").tag("dark")
                        Label(tr("Like my phone"), systemImage: "circle.lefthalf.filled").tag("system")
                    }
                    Menu {
                        Picker(tr("Language"), selection: Binding(get: { language }, set: { Lang.use($0); language = $0 })) {
                            Text(tr("Like my phone")).tag("")
                            ForEach(Lang.all, id: \.code) { one in
                                Text(verbatim: one.name).tag(one.code)
                            }
                        }
                    } label: {
                        Label(tr("Language"), systemImage: "globe")
                    }
                    // a note at six: the best of the starred places today, and whether there is a window
                    Toggle(isOn: Binding(get: { morning }, set: { wanted in
                        guard wanted else { return morning = false }
                        Task { morning = await Morning.allow() }
                    })) {
                        Label(tr("Morning note at 06:00"), systemImage: "bell")
                    }
                    Section {
                        if let page = URL(string: data.feedBase + "privacy.html") { Link(destination: page) { Label(tr("Privacy"), systemImage: "hand.raised") } }
                        // the credit the data's licence (CC BY 4.0) asks for: every source, on one page
                        if let page = URL(string: data.feedBase + "terms.html#sources") { Link(destination: page) { Label(tr("Data sources"), systemImage: "square.stack.3d.up") } }
                        if let page = URL(string: data.feedBase + "terms.html") { Link(destination: page) { Label(tr("Terms of use"), systemImage: "doc.text") } }
                    }
                } label: {
                    Image(systemName: "circle.lefthalf.filled")
                }
                .accessibilityLabel(tr("Appearance"))
            }
        }
    }

    private func row(_ place: Place, showsCountry: Bool) -> some View {
        let starred = store.isFavourite(place.ref)
        let summary = store.summary(place)
        // a list for today or the weekend opens the day its line is about
        return NavigationLink(value: PlaceLink(place.ref, day: store.when == .all ? nil : summary?.day)) {
            PlaceRow(place: place, summary: summary, minScore: store.dataset(world)?.minScore ?? 5,
                     showsCountry: showsCountry, starred: starred && !showsCountry, away: store.away(place), own: store.ownRide(place).map { $0.name == $0.kind ? tr(word: $0.kind) : $0.name })
        }
        .listRowBackground(palette.surface)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            // In "My spots" the swipe takes the row away: as a destructive action the list itself slides it
            // out and closes the gap. An animation of our own on top of that made the row jump.
            Button(role: showsCountry && starred ? .destructive : nil) {
                if showsCountry { savedScope = "my" }      // stay on this list, also when its last row goes
                store.toggleFavourite(place.ref)
            } label: {
                Label(starred ? tr("Remove") : tr("Star"), systemImage: starred ? "star.slash.fill" : "star.fill")
            }
            .tint(palette.tint)
        }
        // a long press lifts the row, like the card at the top, and offers what can be done with the place
        .contextMenu {
            Button {
                withAnimation { store.toggleFavourite(place.ref) }
            } label: {
                Label(starred ? (world == .ski ? tr("Remove from my resorts") : tr("Remove from my spots")) : world == .ski ? tr("Add to my resorts") : tr("Add to my spots"),
                      systemImage: starred ? "star.slash" : "star")
            }
            let lists = store.lists.filter { $0.world == world }
            if !lists.isEmpty {
                Section(tr("Your lists")) {
                    ForEach(lists) { list in
                        let inside = list.places.contains(place.id)
                        Button {
                            withAnimation { store.toggle(place.id, in: list.id) }
                        } label: {
                            Label(inside ? tr("Take out of \(list.name)") : tr("Put in \(list.name)"), systemImage: inside ? "minus.circle" : "plus.circle")
                        }
                    }
                }
            }
            Section(tr("The card at the top")) {
                let fixed = store.lead(world) == "place:\(place.id)"
                Button {
                    withAnimation { store.setLead(fixed ? "best" : "place:\(place.id)", for: world) }
                } label: {
                    Label(fixed ? tr("Back to the best there is") : tr("Always about \(place.name)"), systemImage: fixed ? "trophy" : "pin")
                }
            }
            Section {
                if let webcam = place.webcam {
                    Link(destination: webcam) { Label(tr("Open its camera"), systemImage: "video") }
                }
                MapsLinks(place: place)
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
        .accessibilityLabel(tr("Loading the forecast"))
    }

    private func failure(_ message: String) -> some View {
        ContentUnavailableView {
            Label(tr("No forecast yet"), systemImage: "wifi.slash")
        } description: {
            Text(tr("\(message) The forecast is read from GitHub, where it is rebuilt every 3 hours."))
        } actions: {
            Button(tr("Try again")) {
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
    var lists: [PlaceList] = []
    let countries: [Dataset.Country]
    let selection: String
    var add: (() -> Void)?
    var remove: ((UUID) -> Void)?
    /// Says that the touch under way belongs to the trembling lists: it must not end the trembling.
    var keep: () -> Void = {}
    /// A long press on a list of your own sets them trembling, each with a button to throw it away, like the
    /// apps on the home screen.
    @Binding var trembling: Bool
    let pick: (String) -> Void
    @Environment(\.palette) private var palette
    @State private var tilt = false

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if let add {
                    Button(action: add) {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.ink)
                            .frame(width: 36, height: 36)
                            .background(palette.surface, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Make a list of your own"))
                }
                chip("my", world.mine, mine)
                ForEach(lists) { list in
                    chip("list:\(list.id)", list.name, list.places.count)
                        .rotationEffect(.degrees(trembling ? (tilt ? 1.8 : -1.8) : 0))
                        .overlay(alignment: .topLeading) {
                            if trembling {
                                Button {
                                    keep()
                                    remove?(list.id)
                                    if lists.count <= 1 { trembling = false }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title3)
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Signal.bad)
                                }
                                .buttonStyle(.plain)
                                .offset(x: -8, y: -8)
                                .accessibilityLabel(tr("Delete the list \(list.name)"))
                                .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                            keep()
                            withAnimation(.snappy(duration: 0.2)) { trembling = true }
                        })
                }
                ForEach(countries) { country in
                    chip(country.code, Lang.country(country.code, country.name), country.count)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sensoryFeedback(.impact(weight: .medium), trigger: trembling) { _, on in on }
        .onChange(of: trembling) {
            if trembling {
                withAnimation(.easeInOut(duration: 0.13).repeatForever(autoreverses: true)) { tilt = true }
            } else {
                withAnimation(.snappy(duration: 0.15)) { tilt = false }
            }
        }
    }

    /// The flag of a two-letter country code: its letters as regional indicator symbols.
    static func flag(_ code: String) -> String? {
        let letters = code.uppercased().unicodeScalars
        guard letters.count == 2, letters.allSatisfy({ ("A"..."Z").contains(Character($0)) }) else { return nil }
        return String(String.UnicodeScalarView(letters.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }))
    }

    private func chip(_ code: String, _ name: String, _ count: Int) -> some View {
        let on = code == selection
        return Button {
            pick(code)
        } label: {
            HStack(spacing: 6) {
                if code != "my", !code.hasPrefix("list:"), let flag = Self.flag(code) {
                    Text(verbatim: flag)
                        .font(.subheadline)
                        .accessibilityHidden(true)
                }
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
        .accessibilityLabel(world == .ski ? tr("\(name), \(count) resorts") : tr("\(name), \(count) spots"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The stretch the list is ranked for: today, the next three, five or seven days, this weekend, this week, or
/// the whole forecast. One row with a pill that slides to the chosen one, like the system's segmented control,
/// but every name gets the width of its own word: the system's control gives every name the same share of the
/// row, and with five at 375 points that already cut "Aujourd'hui" and "Wochenende" short. Seven do not fit a
/// phone in any language, so the row scrolls inside its track: the names fade out on the side that has more,
/// as the days do in a place's strip, and the chosen one is brought to the middle when the screen opens and
/// when it changes, which is also what a tap on a name half in view does. Where all of them fit they share
/// the row.
struct WhenPicker: View {
    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Namespace private var pill
    /// Whether names lie beyond the track's edge, before and after.
    @State private var more = [false, false]
    /// As high as a chip of the row above it.
    static let height: CGFloat = 36
    /// How far in from an edge the names fade when more lie beyond it.
    static let fade: CGFloat = 40

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(font: .footnote, inset: 10, filling: true)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    row(font: .footnote, inset: 12, filling: false)
                }
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: [Bool].self) { geometry in
                    [geometry.contentOffset.x > 6, geometry.contentOffset.x + geometry.containerSize.width < geometry.contentSize.width - 6]
                } action: { _, now in
                    withAnimation(.easeOut(duration: 0.2)) { more = now }
                }
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.black.opacity(more[0] ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing)
                            .frame(width: Self.fade)
                        Color.black
                        LinearGradient(colors: [.black, .black.opacity(more[1] ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: Self.fade)
                    }
                }
                .onAppear { proxy.scrollTo(store.when, anchor: .center) }
                .onChange(of: store.when) {
                    withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(store.when, anchor: .center) }
                }
            }
        }
        .frame(height: Self.height)
        .background(palette.ink.opacity(0.08), in: .capsule)
        .clipShape(.capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("When"))
        .accessibilityIdentifier("when-row")
    }

    private func row(font: Font.TextStyle, inset: CGFloat, filling: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(When.allCases) { when in
                let on = store.when == when
                Button {
                    withAnimation(.snappy(duration: 0.25)) { store.when = when }
                } label: {
                    Text(tr(word: when.title))
                        .font(.system(font, weight: .semibold))
                        .foregroundStyle(on ? palette.ink : palette.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, inset)
                        .frame(maxWidth: filling ? .infinity : nil)
                        .frame(height: Self.height - 6)
                        .background {
                            if on {
                                // on the dark ground the surface is nearly the track's own colour: a lighter pill there
                                Capsule().fill(scheme == .dark ? AnyShapeStyle(palette.ink.opacity(0.18)) : AnyShapeStyle(palette.surface))
                                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .id(when)
                .accessibilityIdentifier("when-\(when.rawValue)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .frame(height: Self.height)
    }
}

/// What the list is sorted by, as a button beside the stretch: the best first, or the nearest. The first time
/// someone sorts by distance the phone asks whether the app may know where it is.
private struct OrderButton: View {
    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @State private var refused = false

    var body: some View {
        let order = store.order
        Menu {
            Picker(tr("Sort by"), selection: Binding(get: { order }, set: { choose($0) })) {
                Label(tr("Best score first"), systemImage: "trophy").tag(Order.best)
                Label(tr("Nearest first"), systemImage: "location").tag(Order.nearest)
            }
            if store.here == nil {
                Button(tr("Show how far they are"), systemImage: "ruler") { ask() }      // without sorting by it
            }
        } label: {
            Image(systemName: order == .nearest ? "location.fill" : "arrow.up.arrow.down")
                .font(.footnote.weight(.bold))
                .foregroundStyle(order == .nearest ? palette.ground : palette.ink)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: WhenPicker.height, height: WhenPicker.height)
                .background(order == .nearest ? AnyShapeStyle(palette.ink) : AnyShapeStyle(palette.surface), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("Sort by"))
        .accessibilityValue(order == .nearest ? tr("Nearest first") : tr("Best score first"))
        .accessibilityIdentifier("order")
        .alert(tr("Location is switched off for Fish Forecast"), isPresented: $refused) {
            Button(tr("Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Allow it there and the lists can show how far each place is. Your position stays on the phone."))
        }
    }

    private func ask() {
        Task { if await !store.locate() { refused = true } }
    }

    private func choose(_ wanted: Order) {
        Task {
            // the position first, then the rows move, once
            if wanted == .nearest, store.here == nil {
                guard await store.locate() else { return refused = true }
            }
            withAnimation(.snappy(duration: 0.35)) { store.sort(by: wanted) }
        }
    }
}

/// The two map apps a place can be opened in, as entries of a menu.
struct MapsLinks: View {
    let place: Place

    var body: some View {
        if let apple = MapsLink.apple(place) {
            Link(destination: apple) { Label(tr("Open in Apple Maps"), systemImage: "map") }
        }
        if let google = MapsLink.google(place) {
            Link(destination: google) { Label(tr("Open in Google Maps"), systemImage: "mappin.and.ellipse") }
        }
    }
}

/// The head of a list: whose places these are and what they are ranked for. It is the card's title bar,
/// in the dark of the headline card above, so the list reads as one piece with its name on it.
struct ListLead: View {
    enum Mark: Equatable {
        case symbol(String)
        case flag(String)
    }

    let title: String
    let mark: Mark
    /// "in the next 2 weeks"
    let stretch: String
    /// "until Mon 28", "Sat 19 – Sun 20"
    let span: String
    /// Sorted by distance: the head then only says the stretch, because the first row is not the best of it.
    var nearest = false

    private var order: String { nearest ? stretch.prefix(1).uppercased(with: Locale(identifier: Lang.code)) + stretch.dropFirst() : tr("Best \(stretch)") }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle().fill(.white.opacity(0.14))
                switch mark {
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white)
                case .flag(let flag):
                    Text(verbatim: flag).font(.body)
                }
            }
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)
            // The stretch has the whole line: "Das Beste in den nächsten 3 Tagen" beside "Mo 21 – Mi 23" was cut
            // short at 375 points when the dates stood beside both lines. They stand beside the name now.
            VStack(alignment: .leading, spacing: 2) {
                Text(order)
                    .contentTransition(.opacity)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                HStack(alignment: .center, spacing: 8) {
                    Text(title)
                        .font(.display(.headline))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(span)
                        .monospacedDigit()
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .fixedSize()        // the dates are read whole; the name beside them gives way
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)     // and stay small enough to leave it room
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.white.opacity(0.16), in: .capsule)
                        .contentTransition(.opacity)
                }
            }
        }
        .padding(.vertical, 6)
        .animation(.easeInOut(duration: 0.25), value: span)
        .animation(.easeInOut(duration: 0.25), value: title)
        .animation(.easeInOut(duration: 0.25), value: nearest)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(nearest ? "\(title). \(order). \(span)" : "\(title). \(tr("Best \(stretch): \(span)"))")
        .accessibilityIdentifier("list-lead")
        .accessibilityAddTraits(.isHeader)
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
    /// How far the place is, "4 km", once the app knows where the phone is.
    var away: String?
    /// One of the reader's own boards, skis or snowboards that suits the day the row is about.
    var own: String?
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
                            .accessibilityLabel(place.world == .ski ? tr("In my resorts") : tr("In my spots"))
                    }
                }
                if let summary {
                    HStack(spacing: 6) {
                        if summary.hasWindow {
                            Circle()
                                .fill(palette.dot)
                                .frame(width: 7, height: 7)
                                .accessibilityLabel(place.world == .ski ? tr("Good stretch coming") : tr("Window coming"))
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
                if let own {
                    HStack(spacing: 4) {       // not a Label: a list gives a label's icon a column of its own
                        Image(systemName: place.world == .ski ? "skis.fill" : "surfboard.fill")
                            .accessibilityHidden(true)
                        Text(tr("A day for your \(own)"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.tint)
                }
            }
            .layoutPriority(1)          // the words get the room first; the gap takes what is left
            Spacer(minLength: 8)
            if let symbol = CameraKind(place).symbol {
                // a camera that plays here; a yellow one only plays on its own site
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundStyle(place.cam == nil ? Signal.sun : palette.muted)
                    .accessibilityLabel(place.cam == nil ? tr("Camera on its own site") : tr("Live camera"))
            }
            VStack(alignment: .trailing, spacing: 1) {
                if let score = summary?.score {
                    ScoreText(score: score, minScore: minScore)
                        .fixedSize()
                        .accessibilityLabel(tr("\(Num.short(score)) out of 10"))
                } else if summary != nil {
                    Text(verbatim: "–")
                        .font(.figure(.title2))
                        .foregroundStyle(palette.muted)
                        .accessibilityLabel(tr("No score"))
                }
                if let away {
                    Text(verbatim: away)
                        .font(.figure(.caption, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .fixedSize()
                        .accessibilityLabel(tr("\(away) away"))
                        .transition(.opacity)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// The places of one of the reader's own lists: every place of the side, to tick or untick, with a search;
/// and the list's name, and the way to throw it away.
private struct ListEditor: View {
    let id: UUID
    let world: World

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var name = ""

    var body: some View {
        let list = store.lists.first { $0.id == id }
        let key = Place.fold(search.trimmingCharacters(in: .whitespaces))
        let all = (store.dataset(world)?.places ?? [])
            .filter { key.isEmpty || $0.searchKey.contains(key) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        NavigationStack {
            List {
                Section(tr("Name")) {
                    TextField(tr("Its name"), text: $name)
                        .onSubmit { rename() }
                }
                .listRowBackground(palette.surface)
                Section(tr("In this list")) {
                    ForEach(all) { place in
                        let inside = list?.places.contains(place.id) ?? false
                        Button {
                            store.toggle(place.id, in: id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(place.name).font(.body.weight(.semibold)).foregroundStyle(palette.ink)
                                    Text([place.region, Lang.country(place.country, place.countryName)].filter { !$0.isEmpty }.joined(separator: ", "))
                                        .font(.footnote).foregroundStyle(palette.muted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: inside ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(inside ? palette.tint : palette.muted)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(inside ? .isSelected : [])
                    }
                }
                .listRowBackground(palette.surface)
                Section {
                    Button(tr("Delete this list"), role: .destructive) {
                        store.removeList(id)
                        dismiss()
                    }
                }
                .listRowBackground(palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(palette.ground.ignoresSafeArea())
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("Search a place"))
            .navigationTitle(list?.name ?? tr("List"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) {
                        rename()
                        dismiss()
                    }
                }
            }
            .onAppear { name = list?.name ?? "" }
            // the way out is at the thumb, not hidden in a corner: it says what is being saved
            .safeAreaInset(edge: .bottom) {
                Button {
                    rename()
                    dismiss()
                } label: {
                    let count = list?.places.count ?? 0
                    let words = count == 1 ? (world == .ski ? tr("Save the list with \(count) resort") : tr("Save the list with \(count) spot"))
                        : world == .ski ? tr("Save the list with \(count) resorts") : tr("Save the list with \(count) spots")
                    Text(count == 0 ? tr("Save the empty list") : words)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .tint(palette.tint)
    }

    private func rename() {
        let new = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !new.isEmpty { store.rename(id, to: new) }
    }
}

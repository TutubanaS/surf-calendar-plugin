import SwiftUI

/// The tour of the app: on the first day, and again from the `i` of a home screen. It says what the app does
/// (the score and its colours first, what is on a place's screen last) and asks, one thing a screen, how it
/// should look, which side, which places, how far ahead the card looks and which place it is about.
/// Everything asked here can be changed later where it lives in the app.
struct OnboardingView: View {
    let done: () -> Void

    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router
    /// (`-onboardingStep 1` as a launch argument opens on a later step, for a screenshot.)
    @State private var step = min(6, max(0, UserDefaults.standard.integer(forKey: "onboardingStep")))
    /// The sides the reader rides.
    @State private var sides: Set<World> = [.surf]
    @State private var search = ""
    @AppStorage("theme") private var theme = "system"
    @AppStorage("language") private var language = ""
    /// Choosing which one place the card is always about.
    @State private var choosing = false
    /// The countries picked, each as "side code".
    @State private var countries: Set<String> = Set(UserDefaults.standard.string(forKey: "onboardingCountries").map { [$0] } ?? [])

    private var palette: Palette { .of(sides == [.ski] ? .ski : .surf) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("\(step + 1) of 7"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 24)
                .padding(.top, 24)
            Group {
                switch step {
                case 0: welcome
                case 1: look
                case 2: ride
                case 3: places
                case 4: ahead
                case 5: about
                default: inside
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.opacity)

            // arrows on glass, not words on a filled button: white on the tint read badly
            HStack {
                if step > 0 {
                    arrow("chevron.left", tr("Back")) { withAnimation(.snappy(duration: 0.25)) { step -= 1 } }
                }
                Spacer()
                arrow(step == 6 ? "checkmark" : "arrow.right", step == 6 ? tr("Show me the forecast") : tr("Next")) {
                    if step < 6 {
                        withAnimation(.snappy(duration: 0.25)) { step += 1 }
                    } else {
                        // "the best there is" is the answer shown as chosen: it is the answer unless another was tapped
                        for world in World.allCases where store.lead(world) == "soonest" { store.setLead("best", for: world) }
                        router.tab = sides == [.ski] ? .ski : .surf
                        router.tabChanged()
                        done()
                    }
                }
            }
            .padding(24)
        }
        .background(palette.ground.ignoresSafeArea())
        .tint(palette.tint)
        .environment(\.palette, palette)
        .onAppear { sides = [router.lastWorld] }
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.ink)
                .frame(width: 60, height: 60)
                .glassEffect(.regular.tint(palette.tint.opacity(0.22)).interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// A question with its answers under it. With the phone's text turned up, or in a language of longer
    /// words, they can be more than the screen is high: then the page scrolls, and otherwise it lies still.
    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0, content: content)
                .padding(.bottom, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func title(_ words: String, _ more: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(words)
                .font(.display(.title))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(more)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 18)
    }

    // MARK: what the app is

    /// One thing the app does, with a picture word for it.
    private func point(_ symbol: String, _ name: String, _ more: String, tint: Color? = nil) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint ?? palette.ink)
                .frame(width: 40, height: 40)
                .background((tint ?? palette.ink).opacity(0.1), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline).foregroundStyle(palette.ink)
                Text(more).font(.subheadline).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A score as the app shows it, with what it means.
    private func sample(_ score: Double, _ word: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: Num.short(score))
                .font(.figure(.largeTitle, weight: .score(score)))
                .foregroundStyle(palette.band(Band(score: score, minScore: 5)))
            Text(word)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(palette.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(tr("Know when it is worth the trip."), tr("Fish Forecast reads the forecast for surf spots and ski resorts hour by hour, and gives every hour a score from 0 to 10."))
                HStack(spacing: 10) {
                    sample(3, tr("Another day"))
                    sample(6.5, tr("Good"))
                    sample(8.5, tr("The best"))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
                VStack(spacing: 18) {
                    point("sparkles", tr("Orange is the best there is"), tr("A score of 8 or more. Wherever you see orange, it is worth a look."), tint: palette.band(.fire))
                    point("clock.badge.checkmark", tr("Good hours in a row are a window"), tr("Windows are what the app looks for at your places, and what it can put in your calendar."))
                    point("arrow.triangle.2.circlepath", tr("Fresh every three hours"), tr("From five wave models and the best local weather model, for every place."))
                }
                .padding(.horizontal, 24)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: what is on a place's screen

    private var inside: some View {
        let ski = sides == [.ski]
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(tr("Open a place and the whole day is there."), tr("From top to bottom:"))
                VStack(spacing: 16) {
                    point("calendar.day.timeline.left", tr("The days, as a wheel"), tr("Turn it, swipe the charts or swipe the screen itself: everything goes to that day together."))
                    point("text.quote", tr("The day in words"), tr("What it will be like, in a sentence you can act on."))
                    point("video.fill", tr("The live camera"), tr("Where its owner offers one, it plays right there."))
                    point(ski ? "skis.fill" : "surfboard.fill", tr("What to take"), ski ? tr("Skis or board, goggles and layers for the day. List your own under My gear and it names them.")
                          : tr("Board, wetsuit and wax for the day. List your own under My gear and it names them."))
                    point("wind", ski ? tr("On the mountain") : tr("Wind and swell"), tr("On a map, with a dot for each: green is good, blue-grey so-so, red not today."), tint: Signal.good)
                    point("tablecells", tr("Hour by hour"), tr("As a table or as charts. Hold a finger on a chart to move along the hours."))
                    point("calendar.badge.plus", tr("In your calendar"), tr("A place's windows as events that keep themselves up to date."))
                    point("hand.tap.fill", tr("Hold a finger down"), tr("On the card at the top, on a place or on one of your lists: there is more under it."))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: how it looks

    private var look: some View {
        page {
            title(tr("How should it look?"), tr("You can change it any time from the button at the top of a home screen."))
            VStack(spacing: 12) {
                option(tr("Light"), tr("The pale page, day and night"), "sun.max.fill", on: theme == "light") { theme = "light" }
                option(tr("Dark"), tr("The deep sea, day and night"), "moon.fill", on: theme == "dark") { theme = "dark" }
                option(tr("Like my phone"), tr("Light or dark with the phone's own setting"), "circle.lefthalf.filled", on: theme == "system") { theme = "system" }
                languageRow
            }
            .padding(.horizontal, 24)
        }
    }

    /// The language, as one row under the looks: a menu with every language under its own name.
    private var languageRow: some View {
        Menu {
            Picker(tr("Language"), selection: Binding(get: { language }, set: { Lang.use($0); language = $0 })) {
                Text(tr("Like my phone")).tag("")
                ForEach(Lang.all, id: \.code) { one in
                    Text(verbatim: one.name).tag(one.code)
                }
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "globe")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(palette.ink.opacity(0.08), in: .circle)
                Text(tr("Language"))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                Text(verbatim: Lang.all.first { $0.code == language }?.name ?? tr("Like my phone"))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.muted)
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: which side

    private var ride: some View {
        page {
            title(tr("What do you ride?"), tr("The app has two sides, each on its own tab: surf spots and ski resorts. It opens on yours."))
            VStack(spacing: 12) {
                choice(tr("Waves"), tr("Surf spots, with the hours worth paddling out"), "water.waves", [.surf])
                choice(tr("Snow"), tr("Ski resorts, with the days worth the lift pass"), "mountain.2.fill", [.ski])
                choice(tr("Both"), tr("Surf and ski, each on its own tab"), "sparkles", [.surf, .ski])
            }
            .padding(.horizontal, 24)
        }
    }

    private func choice(_ name: String, _ about: String, _ symbol: String, _ value: Set<World>) -> some View {
        let on = sides == value
        return Button {
            sides = value
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .background(palette.ink.opacity(0.08), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline)
                    Text(about).font(.footnote).foregroundStyle(palette.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? palette.tint : palette.muted)
            }
            .foregroundStyle(palette.ink)
            .padding(16)
            .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                if on { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(palette.tint.opacity(0.6), lineWidth: 1.5) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: which places

    private var places: some View {
        let worlds = World.allCases.filter(sides.contains)
        let key = Place.fold(search.trimmingCharacters(in: .whitespaces))
        // the places of the countries picked, by name; a search looks through every country
        let found = worlds.flatMap { world in
            (store.dataset(world)?.places ?? []).filter { place in
                key.isEmpty ? countries.contains("\(world.rawValue) \(place.country)") : place.searchKey.contains(key)
            }
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 0) {
            title(tr("Which are yours?"), tr("Starred places become your own list: the card at the top and the first list are about them. Pick the countries you go to, then star your places there."))
            if worlds.allSatisfy({ store.dataset($0) == nil }) {
                ProgressView(tr("Reading the forecast"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(worlds, id: \.self) { world in
                    if let data = store.dataset(world) {
                        if worlds.count > 1 {
                            Text(world == .ski ? tr("Snow") : tr("Waves"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.muted)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 4)
                        }
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(data.countries) { country in
                                    let id = "\(world.rawValue) \(country.code)", on = countries.contains(id)
                                    Button {
                                        if on { countries.remove(id) } else { countries.insert(id) }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Text(verbatim: Self.flag(country.code))
                                            Text(Lang.country(country.code, country.name)).font(.subheadline.weight(.semibold))
                                        }
                                        .foregroundStyle(on ? palette.ground : palette.ink)
                                        .padding(.horizontal, 14)
                                        .frame(height: 38)
                                        .background(on ? palette.ink : palette.surface, in: .capsule)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, 24)
                        }
                        .scrollIndicators(.hidden)
                        .padding(.bottom, 10)
                    }
                }
                // the search stays where it is, whatever is picked above it
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.muted)
                    TextField(tr("Search every place"), text: $search)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(palette.muted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Clear the search"))
                    }
                }
                .font(.body)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)

                if found.isEmpty {
                    Text(key.isEmpty ? tr("Pick a country above, or search for a place.") : tr("No place by that name."))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    List(found) { place in
                        let starred = store.isFavourite(place.ref)
                        Button {
                            store.toggleFavourite(place.ref)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(place.name).font(.body.weight(.semibold)).foregroundStyle(palette.ink)
                                    Text([place.region, Lang.country(place.country, place.countryName)].filter { !$0.isEmpty }.joined(separator: ", "))
                                        .font(.footnote).foregroundStyle(palette.muted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: starred ? "star.fill" : "star")
                                    .foregroundStyle(starred ? palette.tint : palette.muted)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(palette.surface)
                        .accessibilityAddTraits(starred ? .isSelected : [])
                    }
                    .scrollContentBackground(.hidden)
                    .contentMargins(.top, 4, for: .scrollContent)
                    .scrollDismissesKeyboard(.immediately)
                }
            }
        }
    }

    // MARK: which place leads

    private var about: some View {
        let worlds = World.allCases.filter(sides.contains)
        let lead = store.lead(worlds.first ?? .surf)
        let mine = worlds.flatMap { store.mine($0) }
        func set(_ value: String) { for world in worlds { store.setLead(value, for: world) } }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(tr("Which place should that card be about?"), tr("It names the next time worth going, with a small drawing of the days ahead. Hold a finger on it to change this later."))
                VStack(spacing: 12) {
                    option(tr("The best there is"), tr("The best window at your places in that time"), "trophy.fill", on: !choosing && (lead == "best" || lead == "soonest")) {
                        choosing = false
                        set("best")
                    }
                    option(tr("The nearest to me"), tr("Asks once where you are; your position stays on the phone"), "location.fill", on: !choosing && lead == "nearest") {
                        choosing = false
                        set("nearest")
                        Task { if await !store.locate() { set("best") } }
                    }
                    if !mine.isEmpty {
                        let chosen = mine.first { store.lead($0.world) == "place:\($0.id)" }
                        option(sides == [.ski] ? tr("Always a specific resort") : tr("Always a specific spot"), chosen.map { tr("Always \($0.name)") } ?? tr("One of your own, whatever the others do"),
                               "pin.fill", on: chosen != nil || choosing) {
                            withAnimation(.snappy(duration: 0.25)) { choosing = true }
                        }
                        if choosing || chosen != nil {
                            // which one: a tap picks it
                            VStack(spacing: 0) {
                                ForEach(mine) { place in
                                    let on = chosen?.id == place.id
                                    Button {
                                        store.setLead("place:\(place.id)", for: place.world)
                                    } label: {
                                        HStack {
                                            Text(place.name).font(.body.weight(.semibold))
                                            Spacer(minLength: 8)
                                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(on ? palette.tint : palette.muted)
                                        }
                                        .foregroundStyle(palette.ink)
                                        .padding(.horizontal, 16)
                                        .frame(height: 46)
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .background(palette.surface, in: .rect(cornerRadius: 18, style: .continuous))
                            .padding(.leading, 28)
                            .transition(.opacity)
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

    private func option(_ name: String, _ more: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(palette.ink.opacity(0.08), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline)
                    Text(more).font(.footnote).foregroundStyle(palette.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? palette.tint : palette.muted)
            }
            .foregroundStyle(palette.ink)
            .padding(16)
            .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// A country code as its flag.
    private static func flag(_ code: String) -> String {
        String(String.UnicodeScalarView(code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }))
    }

    // MARK: how far ahead

    private var ahead: some View {
        let whole = store.dataset(sides == [.ski] ? .ski : .surf)?.forecastDays ?? 14
        return page {
            title(tr("What do you mainly want to see in your feed?"), tr("The card at the top tells you when it is worth the trip. The nearer the day, the more accurate the forecast: say how far ahead it should look."))
            VStack(spacing: 12) {
                ForEach([3, 5, 7, whole], id: \.self) { days in
                    let on = (store.horizon == 0 ? whole : store.horizon) == days
                    Button {
                        store.horizon = days >= whole ? 0 : days
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(days >= whole ? tr("The whole forecast") : tr("The next \(days) days")).font(.headline)
                                Text(days >= whole ? tr("\(whole) days: the earliest heads-up") : days <= 3 ? tr("The most accurate") : days == 5 ? tr("Very reliable") : tr("A good balance"))
                                    .font(.footnote).foregroundStyle(palette.muted)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? palette.tint : palette.muted)
                        }
                        .foregroundStyle(palette.ink)
                        .padding(16)
                        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 24)
        }
    }
}

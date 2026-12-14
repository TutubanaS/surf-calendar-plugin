import SwiftUI

/// Every spot and resort by name, region or country. Until something is typed it shows
/// what the forecast likes best on each side.
struct SearchView: View {
    @Binding var path: [PlaceLink]

    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router

    private var palette: Palette { .of(router.lastWorld) }
    private var query: String { router.searchQuery }
    /// The sheet about asking for a place that is not in the forecast.
    @State private var suggesting = false

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $path) {
            List {
                let folded = Place.fold(query.trimmingCharacters(in: .whitespaces))
                ForEach(World.allCases, id: \.self) { world in
                    if let data = store.dataset(world) {
                        let found = folded.isEmpty
                            ? Array(store.ranked(data.places, in: world).prefix(5))
                            : store.ranked(data.places.filter { $0.searchKey.contains(folded) }, in: world)
                        if !found.isEmpty {
                            Section(title(world, searching: !folded.isEmpty)) {
                                ForEach(found) { place in
                                    NavigationLink(value: PlaceLink(place.ref, day: store.when == .all ? nil : store.summary(place)?.day)) {
                                        PlaceRow(place: place, summary: store.summary(place), minScore: data.minScore,
                                                 showsCountry: true, starred: store.isFavourite(place.ref), showsWorld: true)
                                            .environment(\.palette, .of(world))
                                    }
                                    .listRowBackground(palette.surface)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(palette.ground.ignoresSafeArea())
            .overlay {
                if store.dataset(.surf) == nil, store.dataset(.ski) == nil {
                    ProgressView("Loading the forecast")
                } else if !query.trimmingCharacters(in: .whitespaces).isEmpty, !hasMatch {
                    // not in the forecast: it can be asked for
                    ContentUnavailableView {
                        Label("\u{201C}\(query.trimmingCharacters(in: .whitespaces))\u{201D} is not in the forecast yet", systemImage: "mappin.slash")
                    } description: {
                        Text("Check the spelling, or ask for it to be added.")
                    } actions: {
                        Button {
                            suggesting = true
                        } label: {
                            Label("Suggest a spot", systemImage: "plus.bubble")
                                .font(.headline)
                                .foregroundStyle(palette.ink)
                                .padding(.horizontal, 22)
                                .frame(height: 50)
                                .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .sheet(isPresented: $suggesting) {
                SuggestSheet(name: query.trimmingCharacters(in: .whitespaces)).environment(\.palette, palette)
            }
            .navigationTitle("Search")
            .navigationDestination(for: PlaceLink.self) { PlaceScreen(link: $0) }
            .searchable(text: $router.searchQuery, prompt: "Spots and resorts")
            .autocorrectionDisabled()
        }
        .environment(\.palette, palette)
        .tint(palette.tint)
    }

    private var hasMatch: Bool {
        let folded = Place.fold(query.trimmingCharacters(in: .whitespaces))
        return World.allCases.contains { world in
            store.dataset(world)?.places.contains { $0.searchKey.contains(folded) } ?? false
        }
    }

    private func title(_ world: World, searching: Bool) -> String {
        switch (world, searching) {
        case (.surf, true): "Surf spots"
        case (.ski, true): "Ski resorts"
        case (.surf, false): "Best surf in the forecast"
        case (.ski, false): "Best skiing in the forecast"
        }
    }
}

/// How to ask for a spot or a resort the forecast does not cover: the project is open, and its list of
/// places is kept on GitHub, where anyone can ask for another.
struct SuggestSheet: View {
    /// What was searched for.
    let name: String
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    private var request: URL? {
        let body = """
        **Name and where it is** (country, region, a map link if you have one):
        \(name)

        **Surf or ski:**

        **What you know about it** (which way the beach faces and which swell it likes; or the lifts' base and top; a webcam link):
        """
        var parts = URLComponents(string: "https://github.com/\(ForecastSource.owner)/\(ForecastSource.repository)/issues/new")
        parts?.queryItems = [URLQueryItem(name: "title", value: "Add a spot: \(name)"), URLQueryItem(name: "labels", value: "enhancement"),
                             URLQueryItem(name: "body", value: body)]
        return parts?.url
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Suggest a spot")
                            .font(.display(.title2))
                            .foregroundStyle(palette.ink)
                        Text("Fish Forecast is open source and free of ads. Its spots and resorts are a list on GitHub, and you can make suggestions on the GitHub page.")
                            .font(.body)
                            .foregroundStyle(palette.muted)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        step("1", "Open a feature request.", "The button below starts one, with \u{201C}\(name)\u{201D} already filled in. You need a GitHub account, which is free.")
                        step("2", "Say where it is.", "The country and region, and a map link if you have one. Which way the beach faces, or where the lifts run, helps a lot.")
                        step("3", "It shows up by itself.", "Once it is on the list, the app reads it with the next forecast. No update needed.")
                    }
                    if let request {
                        Link(destination: request) {
                            Label("Suggest it on GitHub", systemImage: "arrow.up.right")
                                .font(.headline)
                                .foregroundStyle(palette.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(palette.ground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(palette.tint)
        .presentationDetents([.medium, .large])
    }

    private func step(_ number: String, _ what: String, _ more: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: number)
                .font(.figure(.title3))
                .foregroundStyle(palette.tint)
                .frame(minWidth: 16, alignment: .leading)
            Text("\(Text(verbatim: what).fontWeight(.semibold)) \(Text(verbatim: more).foregroundStyle(palette.muted))")
                .foregroundStyle(palette.ink)
        }
    }
}

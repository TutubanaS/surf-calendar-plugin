import SwiftUI

/// Every spot and resort by name, region or country. Until something is typed it shows
/// what the forecast likes best on each side.
struct SearchView: View {
    @Binding var path: [PlaceLink]

    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router

    private var palette: Palette { .of(router.lastWorld) }
    private var query: String { router.searchQuery }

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
                    ContentUnavailableView.search(text: query)
                }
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

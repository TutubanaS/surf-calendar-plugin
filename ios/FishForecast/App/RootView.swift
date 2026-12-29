import SwiftUI

/// The three tabs. The bar is the system's own, so it is Liquid Glass, shrinks while a forecast
/// is scrolled, and keeps search as the separate button beside it.
struct RootView: View {
    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("morning") private var morning = false
    /// Whether the first questions have been answered.
    @AppStorage("onboarded") private var onboarded = false
    /// "light", "dark", or "system" to follow the phone: asked on the first run, changed from a home screen.
    @AppStorage("theme") private var theme = "system"
    /// A language code, or empty to follow the phone: changed from a home screen or the first questions.
    @AppStorage("language") private var language = ""
    /// The language everything on screen was made in: it changes once the new one is in use, and remakes the tabs.
    @State private var spoken = UserDefaults.standard.string(forKey: "language") ?? ""
    /// The two seconds of the fish: only for an app started afresh, which is when this view is made.
    @State private var intro = !UserDefaults.standard.bool(forKey: "nointro")

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab(tr("Surf"), systemImage: "water.waves", value: AppTab.surf) {
                HomeView(world: .surf, path: $router.surfPath)
            }
            Tab(tr("Ski"), systemImage: "mountain.2.fill", value: AppTab.ski) {
                HomeView(world: .ski, path: $router.skiPath)
            }
            Tab(tr("My gear"), systemImage: "surfboard.fill", value: AppTab.gear) {
                InventoryView(worlds: World.allCases, closable: false)
                    .environment(\.palette, Palette.of(router.lastWorld))
            }
            Tab(tr("Search"), systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView(path: $router.searchPath)
            }
        }
        .id(spoken)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(Palette.of(router.lastWorld).tint)
        .task {
            #if DEBUG || TRACE
            // `-link fishforecast://spot/<id>?…` as a launch argument opens a screen without the system's
            // "Open in Fish Forecast?" question: for screenshots and tests
            if let link = UserDefaults.standard.string(forKey: "link"), let url = URL(string: link) {
                router.handle(url, store: store)
            }
            #endif
            Task { await store.follow() }
            await store.start()
            #if DEBUG || TRACE
            // `-morningNow 8`: today's morning note in eight seconds, to see one arrive (see `Morning.showNow`);
            // with `-morning YES` the week's notes are then planned with the permission it has just asked for
            let soon = UserDefaults.standard.double(forKey: "morningNow")
            if soon > 0 {
                await Morning.showNow(store, in: soon)
                await Morning.plan(store)
            }
            #endif
            await store.keepTime()
        }
        .onChange(of: router.tab) { router.tabChanged() }
        .onChange(of: language) {
            Lang.use(language)
            store.languageChanged()
            spoken = language
        }
        // the morning notes are written again whenever what they say could have changed
        .task(id: "\(morning) \(spoken) \(store.dataset(.surf)?.generated ?? .distantPast) \(store.dataset(.ski)?.generated ?? .distantPast) \(store.favourites.values.map(\.count))") {
            // at a start the two sides and their stars come one after another: the week is written once, for all of them
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await Morning.plan(store)
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                Task { await store.catchUp() }
                Task { await store.follow() }
            }
            if scenePhase == .background { FishForecastApp.askForRefresh() }
        }
        .onChange(of: store.phase(.surf)) { router.resolve(store: store) }
        .onChange(of: store.phase(.ski)) { router.resolve(store: store) }
        .onOpenURL { router.handle($0, store: store) }
        .overlay {
            // an app too old for the forecast it reads shows the way to the new one, and nothing else
            if let asked = store.outdated { UpdateWall(requirement: asked).id(spoken) }
        }
        .overlay {
            if intro {
                IntroView(world: router.lastWorld) { intro = false }       // it has left the screen by itself: nothing to fade
            }
        }
        .fullScreenCover(isPresented: Binding(get: { !onboarded || router.showsTour }, set: { if !$0 { onboarded = true; router.showsTour = false } })) {
            OnboardingView {
                onboarded = true
                router.showsTour = false
            }
                .environment(store)
                .environment(router)
                .environment(\.layoutDirection, .leftToRight)
                .preferredColorScheme(theme == "light" ? .light : theme == "dark" ? .dark : nil)
                .textSizeTheAppIsMadeFor()
        }
        .preferredColorScheme(theme == "light" ? .light : theme == "dark" ? .dark : nil)
        .environment(\.layoutDirection, .leftToRight)
        .textSizeTheAppIsMadeFor()
    }
}

import SwiftUI

/// The three tabs. The bar is the system's own, so it is Liquid Glass, shrinks while a forecast
/// is scrolled, and keeps search as the separate button beside it.
struct RootView: View {
    @Environment(ForecastStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    /// Whether the first questions have been answered.
    @AppStorage("onboarded") private var onboarded = false
    /// "light", "dark", or "system" to follow the phone: asked on the first run, changed from a home screen.
    @AppStorage("theme") private var theme = "system"
    /// The two seconds of the fish: only for an app started afresh, which is when this view is made.
    @State private var intro = !UserDefaults.standard.bool(forKey: "nointro")

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Surf", systemImage: "water.waves", value: AppTab.surf) {
                HomeView(world: .surf, path: $router.surfPath)
            }
            Tab("Ski", systemImage: "mountain.2.fill", value: AppTab.ski) {
                HomeView(world: .ski, path: $router.skiPath)
            }
            Tab("My gear", systemImage: "surfboard.fill", value: AppTab.gear) {
                InventoryView(worlds: World.allCases, closable: false)
                    .environment(\.palette, Palette.of(router.lastWorld))
            }
            Tab(value: AppTab.search, role: .search) {
                SearchView(path: $router.searchPath)
            }
        }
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
            await store.start()
            await store.keepTime()
        }
        .onChange(of: router.tab) { router.tabChanged() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await store.catchUp() } }
        }
        .onChange(of: store.phase(.surf)) { router.resolve(store: store) }
        .onChange(of: store.phase(.ski)) { router.resolve(store: store) }
        .onOpenURL { router.handle($0, store: store) }
        .overlay {
            // an app too old for the forecast it reads shows the way to the new one, and nothing else
            if let asked = store.outdated { UpdateWall(requirement: asked) }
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
                .preferredColorScheme(theme == "light" ? .light : theme == "dark" ? .dark : nil)
        }
        .preferredColorScheme(theme == "light" ? .light : theme == "dark" ? .dark : nil)
    }
}

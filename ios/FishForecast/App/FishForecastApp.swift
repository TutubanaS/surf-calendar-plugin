import SwiftUI

@main
struct FishForecastApp: App {
    @State private var store = ForecastStore()
    @State private var router = Router()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
        }
    }
}

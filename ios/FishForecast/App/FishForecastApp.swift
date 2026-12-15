import BackgroundTasks
import SwiftUI

@main
struct FishForecastApp: App {
    @State private var store = ForecastStore()
    @State private var router = Router()

    init() {
        Lang.use(UserDefaults.standard.string(forKey: "language") ?? "")
        Trace.begin()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
        }
        // Now and then the system wakes the app for a moment: it fetches the newest forecast and writes the
        // morning notes from it, so the note at six is not as old as the last time the app was open.
        .backgroundTask(.appRefresh(Morning.refreshTask)) {
            await refreshInBackground()
        }
    }

    @MainActor
    private func refreshInBackground() async {
        Trace.log("background refresh: woken")
        Self.askForRefresh()
        guard Morning.isOn else { return }
        if store.dataset(.surf) == nil { await store.start() } else { await store.refresh() }
        await Morning.plan(store)
        Trace.log("background refresh: done")
    }

    /// Asks the system for the next wake, early enough for the note at six. It decides when, and whether.
    static func askForRefresh() {
        guard Morning.isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Morning.refreshTask)
        let calendar = Calendar.current, now = Date()
        let five = calendar.nextDate(after: now, matching: DateComponents(hour: Morning.hour - 1), matchingPolicy: .nextTime) ?? now.addingTimeInterval(6 * 3_600)
        request.earliestBeginDate = min(five, now.addingTimeInterval(6 * 3_600))
        do {
            try BGTaskScheduler.shared.submit(request)
            Trace.log("background refresh: asked for")
        } catch {
            Trace.log("background refresh: refused, \(error)")       // a simulator has no background refresh
        }
    }
}

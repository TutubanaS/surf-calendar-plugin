import SwiftUI
import WidgetKit

@main
struct FishForecastWidgetBundle: WidgetBundle {
    var body: some Widget {
        BestTodayWidget()
    }
}

/// "Which of my places is best today, and is there a window?": the question of the app's morning note,
/// on the home screen and the lock screen.
struct BestTodayWidget: Widget {
    static let kind = "BestToday"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: BestTodayIntent.self, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Best today")
        .description("Which of your places is best today, and when.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

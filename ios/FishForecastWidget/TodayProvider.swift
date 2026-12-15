import SwiftUI
import WidgetKit

/// One drawing of the widget.
struct TodayEntry: TimelineEntry {
    let date: Date
    /// "surf" or "ski": the side whose colours it wears.
    let world: String
    /// Nil while there is no forecast for the day.
    let pick: TodayPick?
    let words: WidgetWords

    /// A made-up day for the gallery of widgets and the first moment on the screen.
    static func sample(_ world: String) -> TodayEntry {
        let day = 86_400.0, start = 1_797_375_600.0          // 2026-12-16 00:00 in Amsterdam
        let scores: [(Double, Bool)] = [(7.0, true), (5.5, true), (3.0, false), (6.5, true)]
        let days = scores.enumerated().map { offset, score in
            let midnight = start + Double(offset) * day
            return TodayDay(d: "2026-12-\(16 + offset)", best: score.0, at: midnight + 10 * 3600,
                            win: score.1 ? [midnight + 9 * 3600, midnight + 12 * 3600, score.0] : nil,
                            say: world == "ski" ? "20 cm new snow, sunny, -6°C" : "1.4m 8s NW, 7kn ESE")
        }
        let place = TodayPlace(id: world == "ski" ? "st-anton" : "scheveningen", name: world == "ski" ? "St. Anton" : "Scheveningen",
                               world: world, tz: "Europe/Amsterdam", days: days)
        return TodayEntry(date: Date(), world: world, pick: TodayPick(place: place, index: 0, minScore: 5), words: .phone)
    }
}

struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { .sample("surf") }

    func snapshot(for configuration: BestTodayIntent, in context: Context) async -> TodayEntry {
        let world = configuration.side.rawValue
        // the gallery wants a picture at once: the copy on disk, else the made-up day
        let file = context.isPreview ? TodayStore.cached() : await TodayStore.fresh()
        guard let pick = file?.pick(world: world, chosen: chosen(configuration), at: Date()) else {
            return context.isPreview ? .sample(world) : TodayEntry(date: Date(), world: world, pick: nil, words: .phone)
        }
        return TodayEntry(date: Date(), world: world, pick: pick, words: .phone)
    }

    /// Fetches the file, plans one drawing for now and one for every day that begins in the next three days
    /// (so the widget turns to tomorrow by itself), and asks to be called again when the bot has published
    /// its next forecast. Without any forecast it asks again sooner.
    func timeline(for configuration: BestTodayIntent, in context: Context) async -> Timeline<TodayEntry> {
        let world = configuration.side.rawValue, words = WidgetWords.phone, now = Date()
        guard let file = await TodayStore.fresh() else {
            return Timeline(entries: [TodayEntry(date: now, world: world, pick: nil, words: words)], policy: .after(now.addingTimeInterval(15 * 60)))
        }
        let entries = file.frames(world: world, chosen: chosen(configuration), from: now).map {
            TodayEntry(date: $0.date, world: world, pick: $0.pick, words: words)
        }
        // a copy too old to know today is as good as none
        let wait: TimeInterval = entries.first?.pick == nil ? 15 * 60 : 3 * 3600
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(wait)))
    }

    private func chosen(_ configuration: BestTodayIntent) -> [String] {
        (configuration.places ?? []).map(\.id)
    }
}

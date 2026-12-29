import SwiftUI
import WidgetKit

/// The widget in each of its sizes.
struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var look: WidgetLook { .of(entry.world, dark: scheme == .dark) }

    var body: some View {
        content
            .environment(\.layoutDirection, .leftToRight)        // like the app: times and scores read left to right in Arabic too
            .widgetURL(entry.pick?.link())
            .containerBackground(for: .widget) { look.ground }
    }

    @ViewBuilder private var content: some View {
        if let pick = entry.pick {
            switch family {
            case .systemMedium: MediumDay(pick: pick, words: entry.words, look: look)
            case .accessoryRectangular: LockDay(pick: pick, words: entry.words)
            // beside the date there is room for some thirty letters: the hours in their short form, and the name
            // last, so that a long one costs its own end and not the score
            case .accessoryInline: Text(verbatim: "\(oneDecimal(pick.score)) · \(pick.windowShort ?? pick.bestHour ?? "") · \(pick.place.name)")
            default: DayColumn(pick: pick, words: entry.words, look: look)
            }
        } else {
            switch family {
            case .accessoryInline: Text(verbatim: "Fish Forecast")
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Text(verbatim: "Fish Forecast").font(.headline)
                    Text(verbatim: entry.words.waiting).font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default: Waiting(words: entry.words, look: look)
            }
        }
    }
}

extension TodayPick {
    /// "09:00–12:00", or "around 13:00" on a day without a window.
    func when(_ words: WidgetWords) -> String {
        window ?? bestHour.map(words.around) ?? ""
    }

    /// The short line under the day. The mountain's is written in English words, so it is only shown
    /// to a phone that reads English; a day without a window says so.
    func line(_ words: WidgetWords, short: Bool = false) -> String {
        let say = place.world == "ski" && words.code != "en" ? nil : today.say
        let quiet = today.window == nil ? words.quiet : nil
        if short { return say ?? quiet ?? "" }
        return [quiet, say].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The name, the day's score and its window: the small widget, and the left half of the medium one.
private struct DayColumn: View {
    let pick: TodayPick
    let words: WidgetWords
    let look: WidgetLook
    /// The medium widget has a line under this column: a smaller figure, and less height for the name.
    var figure: CGFloat = 46
    var nameRoom: CGFloat = 38

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: words.today)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(look.muted)
            PlaceName(name: pick.place.name, room: nameRoom)
                .foregroundStyle(look.ink)
                .padding(.top, 2)
            Spacer(minLength: 0)
            ScoreFigure(score: pick.score, minScore: pick.minScore, look: look, size: figure)
            HStack(spacing: 5) {
                if pick.window != nil {
                    Circle().fill(look.dot).frame(width: 7, height: 7)
                }
                Text(verbatim: pick.when(words))
                    .font(.figure(16, weight: pick.window != nil ? .bold : .medium))
                    .foregroundStyle(pick.window != nil ? look.ink : look.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A text (the first view) that says it does not fit where one of its words (the others) is wider than the room: by
/// itself it breaks such a word in two, "Scheveninge / n", and takes that for a fit.
private struct WholeWords: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let size = text.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard let width = proposal.width, subviews.dropFirst().contains(where: { $0.sizeThatFits(.unspecified).width > width }) else { return size }
        return CGSize(width: size.width, height: 10_000)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: view == subviews.first ? bounds.height : nil)) }
    }
}

/// A place's name in the display voice, as large as fits into `room`: on one line or two, whole words.
/// ("Terschelling (Midsland aan Zee)" is the longest of the forecast; a scale factor alone cut it short.)
private struct PlaceName: View {
    let name: String
    let room: CGFloat
    private static let sizes: [CGFloat] = [15, 13.5, 12, 11, 10, 9.5]

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Self.sizes, id: \.self) { size in
                WholeWords {
                    Text(verbatim: name)
                    ForEach(Array(name.split(separator: " ").enumerated()), id: \.offset) { _, word in
                        Text(verbatim: String(word)).lineLimit(1).hidden().accessibilityHidden(true)
                    }
                }
                .font(.display(size))
            }
            Text(verbatim: name)
                .font(.display(9.5))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: room, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// "7.0" with "/10", as on the app's day card.
private struct ScoreFigure: View {
    let score: Double
    let minScore: Double
    let look: WidgetLook
    var size: CGFloat = 46

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: oneDecimal(score))
                .font(.figure(size, weight: .score(score)))
                .foregroundStyle(look.band(score, minScore: minScore))
                .widgetAccentable()
            Text(verbatim: "/10")
                .font(.figure(17, weight: .semibold))
                .foregroundStyle(look.muted)
        }
        .fixedSize()
        .padding(.vertical, -5)           // a line of large figures is higher than its digits
    }
}

/// Today on the left, the next three days on the right, the conditions underneath.
private struct MediumDay: View {
    let pick: TodayPick
    let words: WidgetWords
    let look: WidgetLook

    var body: some View {
        let line = pick.line(words)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 14) {
                DayColumn(pick: pick, words: words, look: look, figure: 42, nameRoom: line.isEmpty ? 38 : 31)
                Rectangle().fill(look.line).frame(width: 1)
                VStack(spacing: 0) {
                    ForEach(Array(pick.next.enumerated()), id: \.offset) { offset, day in
                        if offset > 0 { Spacer(minLength: 0) }
                        NextDay(pick: pick, day: day, offset: offset + 1, words: words, look: look)
                    }
                }
                .frame(width: 124)
                .frame(maxHeight: .infinity)
            }
            if !line.isEmpty {
                Text(verbatim: line)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(look.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

/// One of the days after today: its name, a dot when it has a window, its score. A tap opens that day.
private struct NextDay: View {
    let pick: TodayPick
    let day: TodayDay
    let offset: Int
    let words: WidgetWords
    let look: WidgetLook

    var body: some View {
        let score = day.score ?? 0
        let row = HStack(spacing: 6) {
            Text(verbatim: words.name(of: day, after: pick.today))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(look.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if day.window != nil {
                Circle().fill(look.dot).frame(width: 6, height: 6)
            }
            Text(verbatim: oneDecimal(score))
                .font(.figure(20, weight: .score(score)))
                .foregroundStyle(look.band(score, minScore: pick.minScore))
        }
        if let link = pick.link(day: offset) {
            Link(destination: link) { row }
        } else {
            row
        }
    }
}

/// The lock screen, in the system's own one-colour style.
private struct LockDay: View {
    let pick: TodayPick
    let words: WidgetWords

    var body: some View {
        // three short lines: the conditions when the file has them (the second line already says "around"), else "A quiet day"
        let line = pick.line(words, short: true)
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: pick.place.name)
                .font(.headline)
                .minimumScaleFactor(0.75)
                .widgetAccentable()
            Text(verbatim: "\(oneDecimal(pick.score))/10 · \(pick.when(words))")
                .font(.body.monospacedDigit())
            if !line.isEmpty {
                Text(verbatim: line)
                    .font(.caption)
                    .opacity(0.8)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Before the first forecast has arrived.
private struct Waiting: View {
    let words: WidgetWords
    let look: WidgetLook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Fish Forecast")
                .font(.display(15))
                .foregroundStyle(look.ink)
            Text(verbatim: words.waiting)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(look.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

import SwiftUI
import UIKit

/// The days of the forecast as one glass strip under the title, each with its best score. It works like a
/// wheel: the chosen day is the one in the middle, the days slide under it, and every day that passes ticks.
/// It stays at the top while the forecast scrolls beneath it.
///
/// Where the strip is scrolled to is the `DayTrack`'s number times the width of a day, so the strip and the
/// charts move as one piece whichever of them the finger is on.
struct DayBar: View {
    let place: Place
    let minScore: Double
    let now: Date
    /// The day in the middle right now. Read here, so that a day passing redraws the strip and nothing else.
    let marker: DayMarker
    let track: DayTrack
    /// Which row of the track this is: the strip in the bar, or the one under a photograph.
    var row = DayTrack.Row.strip
    /// A day was tapped.
    let tap: (ForecastDay) -> Void
    /// Another day came to the middle under the finger. `rested` is true once the strip has stopped on it.
    let pass: (ForecastDay, _ rested: Bool) -> Void

    /// The room it takes in the bar, with the air above and under it.
    static let height: CGFloat = 64

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .caption2) private var chipWidth: CGFloat = 60

    /// The day in the middle, by its id.
    private var selected: Int {
        place.days.indices.contains(marker.index) ? place.days[marker.index].id : place.days.first?.id ?? 0
    }

    var body: some View {
        // what each day shows is worked out here, when the day or the forecast changes; the wheel below is
        // asked for its body on every frame it moves and only hands these on
        let chips = chips
        GeometryReader { box in
            DayWheel(chips: chips, step: chipWidth, width: box.size.width, track: track, row: row, tint: palette.tint,
                     tap: { index in if place.days.indices.contains(index) { tap(place.days[index]) } },
                     pass: { index, rested in if place.days.indices.contains(index) { pass(place.days[index], rested) } })
        }
        .frame(height: 54)
        .overlay(alignment: todayIndex < selectedIndex ? .leading : .trailing) {
            // today stays within reach at the end of the strip it lies towards: a tap goes back to it
            if let today = place.day(place.clock.dayNumber(now)), today.id != selected {
                Button {
                    tap(today)
                } label: {
                    HStack(spacing: 3) {
                        if todayIndex < selectedIndex { Image(systemName: "chevron.left") }
                        Text(tr("Today"))
                        if todayIndex > selectedIndex { Image(systemName: "chevron.right") }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 11)
                    .frame(height: 34)
                    .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                    .padding(.horizontal, 7)
                    .frame(height: 54)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("backToToday")
                .accessibilityLabel(tr("Back to today"))
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .animation(.snappy(duration: 0.25), value: selected == place.clock.dayNumber(now))
        .clipShape(.capsule)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .sensoryFeedback(.selection, trigger: marker.index) { _, _ in row == .strip }       // a tick for every day that passes, from one of them
    }

    private var selectedIndex: Int { marker.index }
    private var todayIndex: Int { place.days.firstIndex { $0.id == place.clock.dayNumber(now) } ?? 0 }

    private var chips: [DayChip.Model] {
        let clock = place.clock, hours = place.hours
        let today = clock.dayNumber(now)
        return place.days.enumerated().map { index, day in
            let first = hours[day.all.lowerBound].time
            let isToday = day.id == today
            let best = hours[place.bestHour(of: day)].score
            let dayWord = tr(word: clock.dayName(first, now: now))
            return DayChip.Model(index: index, offset: day.id - today, title: isToday ? tr("Today") : clock.dayLabel(first),
                                 isToday: isToday, best: best, minScore: minScore, on: day.id == selected,
                                 gone: hours[day.all.upperBound - 1].time < now && !isToday,
                                 spoken: tr("\(dayWord), best score \(Num.short(best)) out of 10"))
        }
    }
}

/// The strip itself: a row of days that scrolls sideways under a lens. It owns where it is scrolled to, so
/// moving it redraws nothing but itself, and it starts at the track's place from its very first frame.
private struct DayWheel: View {
    let chips: [DayChip.Model]
    /// The width of a day.
    let step: CGFloat
    let width: CGFloat
    let track: DayTrack
    let row: DayTrack.Row
    let tint: Color
    let tap: (Int) -> Void
    let pass: (Int, Bool) -> Void

    @State private var position: ScrollPosition

    init(chips: [DayChip.Model], step: CGFloat, width: CGFloat, track: DayTrack, row: DayTrack.Row, tint: Color,
         tap: @escaping (Int) -> Void, pass: @escaping (Int, Bool) -> Void) {
        self.chips = chips
        self.step = step
        self.width = width
        self.track = track
        self.row = row
        self.tint = tint
        self.tap = tap
        self.pass = pass
        _position = State(initialValue: ScrollPosition(x: track.progress * step))
    }

    var body: some View {
        // room on both sides, so the first and the last day can come to the middle too
        let margin = max(0, (width - step) / 2)
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(chips) { chip in
                    DayChip(model: chip, width: step, tap: tap)
                        .equatable()
                }
            }
            .padding(.horizontal, margin)
        }
        .scrollPosition($position)
        .scrollTargetBehavior(DayStops(row: row, lead: track.lead, step: step))
        .scrollIndicators(.hidden)
        .background {
            // the lens the days pass under: glass on the glass of the strip
            Color.clear
                .frame(width: step + 10)
                .padding(.vertical, 4)
                .glassEffect(.regular.tint(tint.opacity(0.22)), in: .capsule)
        }
        .mask {     // days fade out at the ends of the strip instead of being cut by it
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.09),
                                   .init(color: .black, location: 0.91), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .gesture(TouchWatch { track.touched(row) })
        .onScrollPhaseChange { _, phase in
            if let index = track.phase(row, phase) { pass(index, true) }
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
            Trace.log("\(row) x=\(Trace.n(x)) p=\(Trace.p(x / step))")
            if let index = track.moved(row, to: x / step) { pass(index, false) }
        }
        .onAppear { attach() }
        .onChange(of: step) { attach() }
        .onDisappear { track.detach(row) }
    }

    /// The strip takes its place from the track: a day is one step.
    private func attach() {
        let step = step
        track.attach(row) { position.scrollTo(x: $0 * step) }
    }
}

/// Says that a finger is on a view, from the moment it lands, and never takes it: it recognises nothing. A SwiftUI
/// drag without a distance said the same, but the page's own scroll waited for it, so a stroke up the page that
/// began on the strip under a photograph went nowhere.
private struct TouchWatch: UIGestureRecognizerRepresentable {
    let touched: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> Watcher {
        let watcher = Watcher()
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = context.coordinator
        watcher.touched = touched
        return watcher
    }

    func updateUIGestureRecognizer(_ watcher: Watcher, context: Context) { watcher.touched = touched }

    final class Watcher: UIGestureRecognizer {
        var touched: () -> Void = {}

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { touched() }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { touched() }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// One day of the strip. It is drawn again only when what it shows has changed, not while the strip moves:
/// growing under the lens is done to the drawing it already has.
private struct DayChip: View, Equatable {
    struct Model: Identifiable, Equatable {
        /// Its place in the row of days.
        let index: Int
        /// Days from today, for finding it in a test.
        let offset: Int
        let title: String
        let isToday: Bool
        let best: Double
        let minScore: Double
        let on: Bool
        let gone: Bool
        let spoken: String

        var id: Int { index }
    }

    let model: Model
    let width: CGFloat
    let tap: (Int) -> Void
    @Environment(\.palette) private var palette

    nonisolated static func == (a: DayChip, b: DayChip) -> Bool {
        a.model == b.model && a.width == b.width
    }

    var body: some View {
        Button {
            tap(model.index)        // a tap is a decision: the strip, the table and the charts set off at once
        } label: {
            VStack(spacing: 1) {
                Text(model.title)
                    .font(.caption2.weight(model.isToday ? .bold : .medium))
                    .foregroundStyle(palette.ink)
                Text(verbatim: Num.one(model.best))
                    .font(.figure(.callout, weight: .score(model.best)))
                    .foregroundStyle(palette.band(Band(score: model.best, minScore: model.minScore)))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: width, height: 54)
            .opacity(model.gone && !model.on ? 0.62 : 1)
            // a day grows as it comes under the lens and shrinks as it leaves: no step, so nothing jumps
            .visualEffect { content, proxy in
                // both in the chip's own coordinates: the middle of the strip as seen from here, and the chip's own middle
                let middle = proxy.bounds(of: .scrollView)?.midX ?? proxy.size.width / 2
                let away = abs(middle - proxy.size.width / 2)
                let near = max(0, 1 - away / (proxy.size.width * 1.2))
                return content
                    .scaleEffect(0.86 + 0.3 * near)
                    .opacity(0.55 + 0.45 * near)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day\(model.offset)")
        .accessibilityLabel(model.spoken)
        .accessibilityAddTraits(model.on ? .isSelected : [])
    }
}

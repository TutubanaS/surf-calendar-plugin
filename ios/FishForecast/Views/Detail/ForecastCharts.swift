import SwiftUI
import UIKit

/// What is behind the score, one day at a time: one small chart per thing, all on the same time axis.
/// Each day is a page as wide as the screen; a swipe, or a day picked on the strip, slides to the next.
///
/// Where the pages are scrolled to is the `DayTrack`'s number times the width of a page: the same number the
/// strip of days is placed from, so the two move as one piece.
struct ForecastCharts: View {
    let place: Place
    let data: Dataset
    let now: Date
    let selectedHour: Int
    let track: DayTrack
    /// Whether the charts are drawn yet: until then they are their own height of empty room (see `PlaceDetail`).
    var live = true
    /// Another day came to the middle under the finger. `rested` is true once the charts have stopped on it.
    let pass: (ForecastDay, _ rested: Bool) -> Void
    let pick: (Int) -> Void
    /// Opens the card about a chart, with the chart's own small print.
    let info: (Guide.Key, String?) -> Void

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .subheadline) private var titleHeight: CGFloat = 30

    var body: some View {
        // one scale for every day: a page that rescaled to its own day made the curves and the axis numbers
        // jump while sliding from one day to the next
        let model = ChartModel(place: place, data: data)
        let layout = ChartLayout(panels: model.panels, titleHeight: titleHeight)
        GeometryReader { box in
            if live, box.size.width > 0 {
                ChartPager(place: place, model: model, layout: layout, now: now, selectedHour: selectedHour,
                           width: box.size.width, palette: palette, track: track, pass: pass, pick: pick)
            }
        }
        .frame(height: layout.height)
        .overlay(alignment: .topLeading) { if live { ticks(model, layout) } }
        .overlay(alignment: .topLeading) { if live { titles(model, layout) } }
    }

    /// The names of the charts, with the value of the picked hour. They stay put while the charts scroll.
    private func titles(_ model: ChartModel, _ layout: ChartLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: ChartLayout.dayHeader)
            ForEach(model.panels) { panel in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Button {
                            info(panel.key, panel.note)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(panel.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                Image(systemName: "info.circle")
                                    .font(.footnote)
                                    .foregroundStyle(palette.muted)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .layoutPriority(1)
                        .accessibilityLabel(tr("\(panel.title), how to read it"))
                        Spacer(minLength: 8)
                        Text(panel.readout(selectedHour))
                            .font(.figure(.subheadline))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)      // large text: the reading gives way, the chart's name stays whole
                            .contentTransition(.numericText())
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: titleHeight, alignment: .bottom)
                Color.clear.frame(height: panel.height + panel.footer + ChartLayout.gap)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// The numbers on the left of each chart.
    private func ticks(_ model: ChartModel, _ layout: ChartLayout) -> some View {
        Canvas { context, _ in
            for (n, panel) in model.panels.enumerated() {
                let frame = layout.plot(n)
                for tick in panel.ticks {
                    let y = frame.minY + frame.height * CGFloat(1 - (tick - panel.bottom) / (panel.top - panel.bottom))
                    let text = context.resolve(Text(verbatim: Num.tick(tick)).font(.caption2.weight(.medium)).foregroundStyle(palette.muted))
                    let size = text.measure(in: CGSize(width: 80, height: 40))
                    let box = CGRect(x: 4, y: y - size.height / 2, width: size.width + 8, height: size.height)
                    context.fill(Path(roundedRect: box, cornerRadius: size.height / 2), with: .color(palette.ground.opacity(0.72)))
                    context.draw(text, at: CGPoint(x: 8, y: y), anchor: .leading)
                }
            }
        }
        .frame(width: 60, height: layout.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - what to draw

/// One chart of the stack.
struct ChartPanel: Identifiable {
    enum Kind {
        case height, tide, score, period, energy, wind
        case snow, depth, temp, cloud, skiWind, freeze
    }

    let kind: Kind
    let key: Guide.Key
    let title: String
    let note: String
    let height: CGFloat
    /// Room under the plot, for the wind arrows.
    var footer: CGFloat = 0
    let top: Double
    var bottom: Double = 0
    let ticks: [Double]
    let readout: (Int) -> String

    var id: Guide.Key { key }
}

/// Where each chart sits in the stack.
struct ChartLayout {
    static let dayHeader: CGFloat = 24
    static let gap: CGFloat = 10
    static let hourAxis: CGFloat = 18

    private let frames: [CGRect]
    let height: CGFloat

    init(panels: [ChartPanel], titleHeight: CGFloat) {
        var y = Self.dayHeader
        var frames: [CGRect] = []
        for panel in panels {
            y += titleHeight + 6
            frames.append(CGRect(x: 0, y: y, width: 0, height: panel.height))
            y += panel.height + panel.footer + Self.gap - 6
        }
        self.frames = frames
        height = y + Self.hourAxis
    }

    /// The vertical band of a chart; its width is the slice's.
    func plot(_ index: Int) -> CGRect { frames[index] }
}

/// The charts of a place and the numbers they draw, worked out once per screen.
struct ChartModel {
    let panels: [ChartPanel]
    /// Stretches without daylight (or with the lifts closed), merged.
    let nights: [(start: Date, end: Date)]
    /// The calendar line of the score chart.
    let minScore: Double
    /// The place and the forecast these charts are of: the same stamp, the same charts.
    let stamp: String

    static func stamp(_ place: Place, _ data: Dataset, _ span: Range<Int>) -> String {
        "\(place.id) \(data.generated.timeIntervalSince1970) \(span.lowerBound) \(span.upperBound)"
    }

    /// `span` is the day the charts are scaled to; without it, the whole forecast.
    init(place: Place, data: Dataset, span: Range<Int>? = nil) {
        let core = place.hours
        let span = span ?? core.indices
        var nights: [(Date, Date)] = []
        var from: Date?
        for (i, hour) in core.enumerated() {
            if !hour.isDay, from == nil { from = hour.time }
            if let start = from, hour.isDay || i == core.count - 1 {
                nights.append((start, hour.isDay ? hour.time : hour.end))
                from = nil
            }
        }
        self.nights = nights
        self.minScore = data.minScore
        stamp = Self.stamp(place, data, span)

        let minScore = Num.short(data.minScore)
        let scoreText: (Int) -> String = { core[$0].isDay ? Num.short(core[$0].score) : "–" }
        func upTo(_ top: Double, step: Double, from start: Double? = nil) -> [Double] {
            Array(stride(from: start ?? step, to: top, by: step))
        }

        switch place.kind {
        case .surf(let info):
            let sea = info.hours
            let topHeight = max(2, ((sea[span].map { max($0.high, $0.surf) }.max() ?? 0) * 1.15).rounded(.up))
            let topPeriod = max(12, ((sea[span].map(\.period).max() ?? 0) * 1.15).rounded(.up))
            let topEnergy = max(10, ((sea[span].map(\.energy).max() ?? 0) * 1.15 / 5).rounded(.up) * 5)
            let topWind = max(25, (Double(sea[span].map { max($0.wind, $0.gust) }.max() ?? 0) * 1.1).rounded(.up))
            var panels = [
                ChartPanel(kind: .height, key: .height, title: tr("Wave height"),
                           note: tr("Metres. Filled: at the beach. Line: at sea. Dashed: flat below \(Num.one(info.profile.flat))"), height: 132,
                           top: topHeight, ticks: upTo(topHeight, step: topHeight <= 4 ? 1 : 2),
                           readout: { i in tr("\(Num.one(sea[i].surf)) m at the beach, \(Num.one(sea[i].height)) at sea") }),
            ]
            if info.tidal {
                let levels = sea.compactMap(\.tide)
                let high = (((levels.max() ?? 1) * 2 + 0.2).rounded(.up)) / 2, low = (((levels.min() ?? -1) * 2 - 0.2).rounded(.down)) / 2
                panels.append(ChartPanel(kind: .tide, key: .tide, title: tr("Tide"), note: tr("Metres above or below mean sea level"), height: 78,
                                         top: high, bottom: low, ticks: upTo(high, step: 1, from: (low + 0.01).rounded(.up)),
                                         readout: { i in sea[i].tide.map { "\($0 > 0 ? "+" : "")\(Num.one($0)) m" } ?? "–" }))
            }
            panels += [
                ChartPanel(kind: .score, key: .score, title: tr("Score"), note: tr("0 to 10. Dashed: in the calendar from \(minScore)"),
                           height: 88, top: 10.5, ticks: [5, 10], readout: scoreText),
                ChartPanel(kind: .period, key: .period, title: tr("Wave period"),
                           note: tr("Seconds. Dashed: real swell from \(Num.short(info.profile.swellPeriod)) s"), height: 88,
                           top: topPeriod, ticks: topPeriod > 16 ? [5, 10, 15] : [5, 10], readout: { "\(Num.int(sea[$0].period)) s" }),
                ChartPanel(kind: .energy, key: .energy, title: tr("Wave energy"), note: tr("Kilowatts per metre of wave"), height: 88,
                           // a big Atlantic swell carries hundreds of kilowatts: at a step of 50 its numbers lay on each other
                           top: topEnergy, ticks: upTo(topEnergy, step: topEnergy <= 20 ? 5 : topEnergy <= 100 ? 20 : topEnergy <= 250 ? 50
                                                       : topEnergy <= 500 ? 100 : topEnergy <= 1_000 ? 200 : 500),
                           readout: { "\(Num.int(sea[$0].energy)) kW/m" }),
                ChartPanel(kind: .wind, key: .wind, title: tr("Wind"), note: tr("Knots. Thin line: gusts"), height: 88, footer: 22,
                           top: topWind, ticks: topWind > 32 ? [10, 20, 30] : [10, 20],
                           readout: { tr("\(sea[$0].wind) kn \(Geo.compass(sea[$0].windDir)), gusts \(sea[$0].gust)") }),
            ]
            self.panels = panels

        case .ski(let info):
            let snow = info.hours
            let rates = core.indices.map { DaySummary.snowRate(snow[$0], core[$0]) }
            let topSnow = max(2, ((rates[span].max() ?? 0) * 1.2).rounded(.up))
            let depths = snow.map { Double($0.depth ?? 0) }
            let topDepth = max(50, ((depths[span].max() ?? 0) * 1.15 / 50).rounded(.up) * 50)
            let temps = snow[span].map(\.temp) + snow[span].map { Double($0.feels) }
            let topTemp = max(5, (((temps.max() ?? 0) + 2) / 5).rounded(.up) * 5)
            let lowTemp = min(-5, (((temps.min() ?? 0) - 2) / 5).rounded(.down) * 5)
            let topWind = max(40, (Double(snow[span].map { max($0.wind, $0.gust) }.max() ?? 0) * 1.1 / 10).rounded(.up) * 10)
            let levels = snow.map { Double($0.freezing ?? 0) }
            let topLevel = max(Double(info.top) + 500, ((levels[span].max() ?? 0) / 500).rounded(.up) * 500 + 500)
            self.panels = [
                ChartPanel(kind: .snow, key: .snow, title: tr("New snow"), note: tr("Centimetres per hour. Pink: a good stretch"), height: 104,
                           top: topSnow, ticks: topSnow <= 3 ? [1, 2].filter { $0 < topSnow } : [(topSnow / 2).rounded()],
                           readout: { i in snow[i].snow >= 0.05 ? tr("\(Num.one(rates[i])) cm/h, \(snow[i].fresh) cm in 24 h") : tr("\(snow[i].fresh) cm in 24 h") }),
                ChartPanel(kind: .score, key: .score, title: tr("Score"), note: tr("Lift hours only. Dashed: in the calendar from \(minScore)"),
                           height: 88, top: 10.5, ticks: [5, 10], readout: scoreText),
                ChartPanel(kind: .depth, key: .depth, title: tr("Snow on the ground"), note: tr("Centimetres, estimated. Dashed: thin below 10"), height: 78,
                           top: topDepth, ticks: upTo(topDepth, step: topDepth <= 100 ? 25 : topDepth <= 200 ? 50 : 100),
                           readout: { snow[$0].depth.map { "\($0) cm" } ?? "–" }),
                ChartPanel(kind: .temp, key: .temp, title: tr("Temperature"), note: tr("°C at \(info.elevation) m. Thin line: feels like"), height: 84,
                           top: topTemp, bottom: lowTemp, ticks: upTo(topTemp, step: topTemp - lowTemp > 30 ? 10 : 5, from: lowTemp + 5),
                           readout: { tr("\(Num.minus(snow[$0].temp))°, feels \(Num.minus(snow[$0].feels))°") }),
                ChartPanel(kind: .cloud, key: .cloud, title: tr("Cloud"), note: tr("Share of the sky covered"), height: 62,
                           top: 100, ticks: [50], readout: { snow[$0].cloud.map { "\($0)%" } ?? "–" }),
                ChartPanel(kind: .skiWind, key: .wind, title: tr("Wind"), note: tr("km/h. Thin: gusts. Dashed: top lifts stop"), height: 84, footer: 22,
                           top: topWind, ticks: topWind > 80 ? [30, 60] : [20, 40].filter { $0 < topWind },
                           readout: { tr("\(snow[$0].wind) km/h \(Geo.compass(snow[$0].windDir)), gusts \(snow[$0].gust)") }),
                ChartPanel(kind: .freeze, key: .freeze, title: tr("Freezing level"), note: tr("Metres. Dashed: bottom and top lift"), height: 78,
                           top: topLevel, ticks: upTo(topLevel, step: topLevel > 4_000 ? 2_000 : 1_000),
                           readout: { snow[$0].freezing.map { "\($0) m" } ?? "–" }),
            ]
        }
    }
}

// MARK: - the pages

/// The pages of the charts, one day each, scrolling sideways. It owns where it is scrolled to, so moving it
/// redraws nothing but itself (the titles and the axis numbers laid over it stay as they are), and it starts
/// at the track's place from its very first frame.
private struct ChartPager: View {
    let place: Place
    let model: ChartModel
    let layout: ChartLayout
    let now: Date
    let selectedHour: Int
    let width: CGFloat
    let palette: Palette
    let track: DayTrack
    let pass: (ForecastDay, Bool) -> Void
    let pick: (Int) -> Void

    @State private var position: ScrollPosition
    /// The page in the middle. Only it and its two neighbours are drawn: the others are empty pages of the same size.
    @State private var near: Int
    /// A finger is held on a page and moves the hour: the pages stay where they are meanwhile.
    @State private var scrubbing = false

    init(place: Place, model: ChartModel, layout: ChartLayout, now: Date, selectedHour: Int, width: CGFloat, palette: Palette,
         track: DayTrack, pass: @escaping (ForecastDay, Bool) -> Void, pick: @escaping (Int) -> Void) {
        self.place = place
        self.model = model
        self.layout = layout
        self.now = now
        self.selectedHour = selectedHour
        self.width = width
        self.palette = palette
        self.track = track
        self.pass = pass
        self.pick = pick
        _position = State(initialValue: ScrollPosition(x: track.progress * width))
        _near = State(initialValue: track.middle)
    }

    var body: some View {
        let days = place.days
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(days.indices, id: \.self) { index in
                    if abs(index - near) <= 1 {
                        let day = days[index]
                        DaySlice(place: place, model: model, stamp: model.stamp, layout: layout, day: day, now: now,
                                 selectedHour: day.all.contains(selectedHour) ? selectedHour : nil,
                                 pageWidth: width, palette: palette, pick: pick, scrub: { scrubbing = $0 })
                            .equatable()
                    } else {
                        Color.clear.frame(width: width, height: layout.height)
                    }
                }
            }
        }
        .scrollPosition($position)
        // The pages are never dragged by the scroll view itself. Inside the screen's own up-and-down scroll it
        // took every stroke that leaned a little sideways, which is most strokes of a thumb: with the charts
        // filling the screen the page could no longer be moved up or down. The days are turned by a pan that
        // begins only for a clearly sideways move, and these pages follow the track like the strip does.
        .scrollDisabled(true)
        .scrollIndicators(.hidden)
        .gesture(DaySwipe(track: track, pass: { index, rested in
            if days.indices.contains(index) { pass(days[index], rested) }
        }, flick: true, enabled: !scrubbing))
        .onScrollPhaseChange { _, phase in
            if let index = track.phase(.charts, phase), days.indices.contains(index) { pass(days[index], true) }
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
            Trace.log("charts x=\(Trace.n(x)) p=\(Trace.p(x / width))")
            let page = Int((x / width).rounded())
            if page != near { near = page }
            if let index = track.moved(.charts, to: x / width), days.indices.contains(index) { pass(days[index], false) }
        }
        .onAppear { attach() }
        .onChange(of: width) { attach() }
        .onDisappear { track.detach(.charts) }
    }

    /// The charts take their place from the track: a day is one page. The pages around the new place are drawn
    /// in the same step, so a fast move never shows an empty one.
    private func attach() {
        let width = width
        track.attach(.charts) { at in
            position.scrollTo(x: at * width)
            let page = Int(at.rounded())
            if page != near { near = page }
        }
    }
}

// MARK: - one day of the charts

private struct DaySlice: View, Equatable {
    let place: Place
    let model: ChartModel
    /// The place and the forecast the model is of.
    let stamp: String
    let layout: ChartLayout
    let day: ForecastDay
    let now: Date
    /// The picked hour, when it is one of this day's.
    let selectedHour: Int?
    /// The day fills the screen from midnight to midnight.
    let pageWidth: CGFloat
    let palette: Palette
    let pick: (Int) -> Void
    /// A finger is held on the page, or has let go.
    var scrub: (Bool) -> Void = { _ in }

    /// A page is drawn again only when something it shows has changed: not for an hour picked on another day.
    nonisolated static func == (a: DaySlice, b: DaySlice) -> Bool {
        a.day == b.day && a.selectedHour == b.selectedHour && a.pageWidth == b.pageWidth && a.now == b.now
            && a.stamp == b.stamp && a.layout.height == b.layout.height && a.palette.world == b.palette.world
    }

    var body: some View {
        let clock = place.clock
        let start = clock.start(ofDay: day.id), end = clock.start(ofDay: day.id + 1)
        let width = pageWidth, hourWidth = pageWidth / CGFloat(max(1, end.timeIntervalSince(start) / 3_600))
        let dayWord = tr(word: clock.dayName(place.hours[day.all.lowerBound].time, now: now))
        Canvas { context, size in
            var pen = ChartPen(context: context, place: place, palette: palette, start: start, hourWidth: hourWidth,
                               width: size.width, indices: day.all, now: now, minScore: model.minScore)
            pen.header(day: day, height: size.height)
            for (n, panel) in model.panels.enumerated() {
                pen.draw(panel, in: layout.plot(n), nights: model.nights, selected: selectedHour ?? -1)
            }
            pen.hourAxis(y: size.height - ChartLayout.hourAxis)
            if let selectedHour { pen.hourMark(selectedHour) }
        }
        .frame(width: width, height: layout.height)
        .contentShape(.rect)
        .onTapGesture { location in
            pick(at: location.x, start: start, hourWidth: hourWidth)
        }
        // a finger held down takes the line along: every hour it passes is read out above the charts
        .gesture(HoldScrub { x, holding in
            scrub(holding)
            if holding { pick(at: x, start: start, hourWidth: hourWidth) }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("charts\(day.id - clock.dayNumber(now))")
        .accessibilityLabel(tr("Charts for \(dayWord)"))
        .accessibilityHint(tr("The forecast table shows the same hours as numbers."))
    }
}

extension DaySlice {
    /// The hour under a point of the page becomes the picked one.
    fileprivate func pick(at x: CGFloat, start: Date, hourWidth: CGFloat) {
        let time = start.addingTimeInterval(Double(x / hourWidth) * 3_600)
        let hours = place.hours
        let hit = day.all.first { hours[$0].time <= time && time < hours[$0].end }
            ?? day.all.min { abs(hours[$0].time.timeIntervalSince(time)) < abs(hours[$1].time.timeIntervalSince(time)) }
        if let hit, hit != selectedHour { pick(hit) }
    }
}

/// A finger held still for a moment, then moved: UIKit's long press, which leaves a swipe to the pages
/// (a SwiftUI long press on a page took the swipes for itself, and the charts no longer turned).
private struct HoldScrub: UIGestureRecognizerRepresentable {
    /// Where the finger is across the page, and whether it is still down.
    let moved: (CGFloat, Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.25
        return hold
    }

    func handleUIGestureRecognizerAction(_ hold: UILongPressGestureRecognizer, context: Context) {
        let x = context.converter.localLocation.x
        switch hold.state {
        case .began, .changed: moved(x, true)
        case .ended, .cancelled, .failed: moved(x, false)
        default: break
        }
    }
}

/// Draws one day's slice of every chart. Curves are built from the day's hours and two more on
/// each side, which is all a point of the curve depends on, then clipped to the slice.
private struct ChartPen {
    var context: GraphicsContext
    let place: Place
    let palette: Palette
    let start: Date
    let hourWidth: CGFloat
    let width: CGFloat
    /// The day's hours.
    let indices: Range<Int>
    let now: Date
    let minScore: Double

    private var core: [HourCore] { place.hours }
    /// The day's hours with two neighbours on each side.
    private var reach: Range<Int> { max(0, indices.lowerBound - 2)..<min(core.count, indices.upperBound + 2) }

    private func x(_ date: Date) -> CGFloat { CGFloat(date.timeIntervalSince(start) / 3_600) * hourWidth }
    private func mid(_ i: Int) -> CGFloat { x(core[i].time) + hourWidth / 2 }

    // MARK: frame

    /// The day's name, and the line where it starts.
    mutating func header(day: ForecastDay, height totalHeight: CGFloat) {
        let clock = place.clock
        let first = core[day.all.lowerBound].time
        let isToday = day.id == clock.dayNumber(now)
        let label = context.resolve(Text(verbatim: isToday ? tr("Today") : clock.dayLabel(first))
            .font(.caption.weight(.bold)).foregroundStyle(palette.ink))
        context.draw(label, at: CGPoint(x: 6, y: ChartLayout.dayHeader / 2), anchor: .leading)
        context.stroke(Path { $0.move(to: CGPoint(x: 0.5, y: 4)); $0.addLine(to: CGPoint(x: 0.5, y: totalHeight - 4)) },
                       with: .color(palette.ink.opacity(0.22)), lineWidth: 1)
    }

    /// The picked hour, written at the top of its line: the time the numbers beside the titles are for.
    mutating func hourMark(_ index: Int) {
        guard indices.contains(index) else { return }
        let label = context.resolve(Text(verbatim: place.clock.hhmm(core[index].time))
            .font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(palette.ground))
        let size = label.measure(in: CGSize(width: 100, height: 40))
        let box = CGSize(width: size.width + 14, height: size.height + 4)
        let x = max(box.width / 2 + 2, min(mid(index), width - box.width / 2 - 2))
        let rect = CGRect(x: x - box.width / 2, y: (ChartLayout.dayHeader - box.height) / 2, width: box.width, height: box.height)
        context.fill(Path(roundedRect: rect, cornerRadius: box.height / 2), with: .color(palette.ink))
        context.draw(label, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }

    mutating func hourAxis(y: CGFloat) {
        for hour in stride(from: 3, through: 21, by: 3) {
            let at = CGFloat(hour) * hourWidth
            let label = context.resolve(Text(verbatim: hour < 10 ? "0\(hour)" : "\(hour)")
                .font(.caption2.weight(.medium).monospacedDigit()).foregroundStyle(palette.muted))
            context.draw(label, at: CGPoint(x: at, y: y + ChartLayout.hourAxis / 2), anchor: .center)
        }
    }

    // MARK: one chart

    mutating func draw(_ panel: ChartPanel, in band: CGRect, nights: [(start: Date, end: Date)], selected: Int) {
        let frame = CGRect(x: 0, y: band.minY, width: width, height: band.height)
        let span = panel.top - panel.bottom
        func y(_ value: Double) -> CGFloat { frame.maxY - frame.height * CGFloat((value - panel.bottom) / span) }
        var plot = context
        plot.clip(to: Path(frame))

        // backdrop: nights, what is behind us, the grid
        for night in nights where x(night.end) > 0 && x(night.start) < width {
            plot.fill(Path(CGRect(x: x(night.start), y: frame.minY, width: x(night.end) - x(night.start), height: frame.height)),
                      with: .color(palette.chartNight))
        }
        if let first = core.first, now > first.time, x(first.time) < width {
            let from = max(0, x(first.time)), to = min(width, x(now))
            if to > from {
                plot.fill(Path(CGRect(x: from, y: frame.minY, width: to - from, height: frame.height)), with: .color(palette.chartPast))
            }
        }
        for tick in panel.ticks {
            plot.stroke(line(y(tick)), with: .color(palette.chartLine.opacity(0.12)), lineWidth: 1)
        }

        series(panel, &plot, frame: frame, y: y)

        let nowX = x(now)
        if nowX >= 0 && nowX <= width, let first = core.first, let last = core.last, now >= first.time, now <= last.end {
            plot.stroke(Path { $0.move(to: CGPoint(x: nowX, y: frame.minY)); $0.addLine(to: CGPoint(x: nowX, y: frame.maxY)) },
                        with: .color(palette.chartLine.opacity(0.75)), lineWidth: 1)
        }
        if indices.contains(selected) {
            let at = mid(selected)
            plot.stroke(Path { $0.move(to: CGPoint(x: at, y: frame.minY)); $0.addLine(to: CGPoint(x: at, y: frame.maxY)) },
                        with: .color(palette.chartLine), style: StrokeStyle(lineWidth: 1.5))
        }
        if panel.footer > 0 { arrows(panel, y: frame.maxY + panel.footer / 2 + 2) }
    }

    private func line(_ y: CGFloat) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: width, y: y)) }
    }

    private func dashed(_ plot: inout GraphicsContext, _ y: CGFloat) {
        plot.stroke(line(y), with: .color(palette.chartLine.opacity(0.65)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
    }

    /// The curve through one value per hour, flat out to the ends of the forecast.
    private func points(_ value: (Int) -> Double, y: (Double) -> CGFloat) -> [CGPoint] {
        let range = reach
        var points = range.map { CGPoint(x: mid($0), y: y(value($0))) }
        if range.lowerBound == 0, let first = points.first { points.insert(CGPoint(x: x(core[0].time), y: first.y), at: 0) }
        if range.upperBound == core.count, let last = points.last, let end = core.last?.end { points.append(CGPoint(x: x(end), y: last.y)) }
        return points
    }

    private func area(_ points: [CGPoint], floor: CGFloat) -> Path {
        var path = Path.smooth(points)
        if let first = points.first, let last = points.last {
            path.addLine(to: CGPoint(x: last.x, y: floor))
            path.addLine(to: CGPoint(x: first.x, y: floor))
            path.closeSubpath()
        }
        return path
    }

    private func windowRects(_ frame: CGRect) -> Path {
        var path = Path()
        for window in place.windows where x(window.end) > 0 && x(window.start) < width {
            path.addRect(CGRect(x: x(window.start), y: frame.minY, width: x(window.end) - x(window.start), height: frame.height))
        }
        return path
    }

    // MARK: the series of each chart

    private func series(_ panel: ChartPanel, _ plot: inout GraphicsContext, frame: CGRect, y: (Double) -> CGFloat) {
        let ink = palette.chartLine
        func curve(_ value: (Int) -> Double, width lineWidth: CGFloat = 2, opacity: Double = 1) {
            plot.stroke(Path.smooth(points(value, y: y)), with: .color(ink.opacity(opacity)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        func filled(_ value: (Int) -> Double, opacity: Double) {
            plot.fill(area(points(value, y: y), floor: frame.maxY), with: .color(palette.chartFill.opacity(opacity)))
        }

        switch (panel.kind, place.kind) {
        case (.height, .surf(let info)):
            let sea = info.hours
            let top = points({ sea[$0].height }, y: y)                       // the line: out at sea
            let shape = area(points({ sea[$0].surf }, y: y), floor: frame.maxY)   // the fill: what breaks at the beach
            plot.fill(shape, with: .color(palette.chartFill))
            var lit = plot                                  // orange where a window sits
            lit.clip(to: windowRects(frame))
            lit.fill(shape, with: .color(palette.fireFill))
            if info.hasBand {                               // the spread of the wave models
                var band = Path.smooth(reach.map { CGPoint(x: mid($0), y: y(sea[$0].high)) })
                for i in reach.reversed() { band.addLine(to: CGPoint(x: mid(i), y: y(sea[i].low))) }
                band.closeSubpath()
                plot.fill(band, with: .color(palette.chartBand))
            }
            plot.stroke(Path.smooth(top), with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if info.profile.flat < panel.top { dashed(&plot, y(info.profile.flat)) }

        case (.tide, .surf(let info)):
            let sea = info.hours
            let known = reach.filter { sea[$0].tide != nil }
            guard known.count > 1 else { return }
            let pts = known.map { CGPoint(x: mid($0), y: y(sea[$0].tide ?? 0)) }
            plot.fill(area(pts, floor: frame.maxY), with: .color(palette.chartFill.opacity(0.6)))
            plot.stroke(Path.smooth(pts), with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

        case (.score, _):
            // one hump per run of scored hours, lit where it clears the calendar line
            var humps = Path(), tops = Path()
            var run: [Int] = []
            func close() {
                guard let first = run.first, let last = run.last else { return }
                let a = x(core[first].time), b = x(core[last].end)
                var pts = run.map { CGPoint(x: mid($0), y: y(core[$0].score)) }
                pts.insert(CGPoint(x: a, y: pts[0].y), at: 0)
                pts.append(CGPoint(x: b, y: pts[pts.count - 1].y))
                humps.addPath(area(pts, floor: frame.maxY))
                tops.addPath(Path.smooth(pts))
                run = []
            }
            for i in reach {
                if core[i].isDay, let last = run.last, core[i].time != core[last].end { close() }
                if core[i].isDay { run.append(i) } else { close() }
            }
            close()
            let minimum = minScore
            plot.fill(humps, with: .color(palette.chartFill))
            var lit = plot
            lit.clip(to: Path(CGRect(x: 0, y: frame.minY, width: width, height: y(minimum) - frame.minY)))
            lit.fill(humps, with: .color(palette.fireFill))
            plot.stroke(tops, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            dashed(&plot, y(minimum))

        case (.period, .surf(let info)):
            curve { info.hours[$0].period }
            dashed(&plot, y(info.profile.swellPeriod))

        case (.energy, .surf(let info)):
            filled({ info.hours[$0].energy }, opacity: 0.6)
            curve { info.hours[$0].energy }

        case (.wind, .surf(let info)):
            curve({ Double(info.hours[$0].gust) }, width: 1, opacity: 0.45)
            curve { Double(info.hours[$0].wind) }

        case (.snow, .ski(let info)):
            // good stretches: a strip along the bottom, like the line under the hours in the table
            for window in place.windows where x(window.end) > 0 && x(window.start) < width {
                plot.fill(Path(CGRect(x: x(window.start), y: frame.maxY - 4, width: x(window.end) - x(window.start), height: 4)),
                          with: .color(palette.fireFill))
            }
            for i in indices where info.hours[i].snow >= 0.05 {
                let a = x(core[i].time), b = x(core[i].end), top = y(DaySummary.snowRate(info.hours[i], core[i]))
                plot.fill(Path(CGRect(x: a + 0.4, y: top, width: max(0.8, b - a - 0.8), height: frame.maxY - top)),
                          with: .color(palette.chartBars))
            }

        case (.depth, .ski(let info)):
            filled({ Double(info.hours[$0].depth ?? 0) }, opacity: 0.7)
            curve { Double(info.hours[$0].depth ?? 0) }
            dashed(&plot, y(10))

        case (.temp, .ski(let info)):
            curve({ Double(info.hours[$0].feels) }, width: 1, opacity: 0.45)
            curve { info.hours[$0].temp }
            dashed(&plot, y(0))

        case (.cloud, .ski(let info)):
            filled({ Double(info.hours[$0].cloud ?? 50) }, opacity: 0.7)
            curve({ Double(info.hours[$0].cloud ?? 50) }, width: 1.5)

        case (.skiWind, .ski(let info)):
            curve({ Double(info.hours[$0].gust) }, width: 1, opacity: 0.45)
            curve { Double(info.hours[$0].wind) }
            if panel.top > 70 { dashed(&plot, y(70)) }

        case (.freeze, .ski(let info)):
            curve { Double(info.hours[$0].freezing ?? 0) }
            dashed(&plot, y(Double(info.base)))
            dashed(&plot, y(Double(info.top)))

        default:
            break
        }
    }

    /// Where the wind blows to, every three hours, coloured by what it does to the day.
    private mutating func arrows(_ panel: ChartPanel, y: CGFloat) {
        for i in indices where core[i].localHour % 3 == 0 {
            let bearing: Double, color: Color
            switch place.kind {
            case .surf(let info):
                bearing = info.hours[i].windDir
                color = Signal.wind(info.hours[i].kind)
            case .ski(let info):
                bearing = info.hours[i].windDir
                color = Signal.skiWind(SkiWindLevel(kmh: info.hours[i].wind))
            }
            let size: CGFloat = 11
            let shape = DirectionArrow().path(in: CGRect(x: -size / 2, y: -size / 2, width: size, height: size))
            var turned = context
            turned.translateBy(x: mid(i), y: y)
            turned.rotate(by: .degrees(Geo.mod360(bearing + 180)))
            turned.fill(shape, with: .color(color))
        }
    }
}

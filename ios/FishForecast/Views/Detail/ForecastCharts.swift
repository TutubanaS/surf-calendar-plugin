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
    /// The hour under a finger held on a chart, while it moves.
    let marker: HourMarker
    let track: DayTrack
    /// Which day's page is on a scale of its own.
    let fit: ChartFit
    /// Whether the charts are drawn yet: until then they are their own height of empty room (see `PlaceDetail`).
    var live = true
    /// Another day came to the middle under the finger. `rested` is true once the charts have stopped on it.
    let pass: (ForecastDay, _ rested: Bool) -> Void
    let pick: (Int) -> Void
    /// Opens the card about a chart, with the chart's own small print, and whether it is one that goes to
    /// the scale of the day in view.
    let info: (Guide.Key, String?, _ fitted: Bool) -> Void

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .subheadline) private var titleHeight: CGFloat = 30

    var body: some View {
        // One scale for every day while the days move: a page that slid in on its own day's scale made the
        // curves and the axis numbers jump from one day to the next. The page the days rest on goes to its
        // own scale a moment later (`ChartFit`).
        let model = ChartModel(place: place, data: data)
        let layout = ChartLayout(panels: model.panels, titleHeight: titleHeight)
        GeometryReader { box in
            if live, box.size.width > 0 {
                ChartPager(place: place, model: model, layout: layout, now: now, selectedHour: selectedHour, marker: marker,
                           width: box.size.width, palette: palette, track: track, fit: fit, pass: pass, pick: pick)
            }
        }
        .frame(height: layout.height)
        .overlay(alignment: .topLeading) {
            if live { ChartTicks(place: place, model: model, layout: layout, fit: fit, palette: palette) }
        }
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
                            info(panel.key, panel.note, panel.fit != nil)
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
                        ChartReading(panel: panel, selectedHour: selectedHour, marker: marker, ink: palette.ink)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: titleHeight, alignment: .bottom)
                Color.clear.frame(height: panel.height + panel.footer + ChartLayout.gap)
            }
        }
        .accessibilityElement(children: .contain)
        .background { ScrubTick(marker: marker) }
    }
}

/// What a chart says for the picked hour, beside its title. Under a held finger it is the hour the finger
/// is on: it reads that itself, so only these few words are drawn again as the finger moves.
private struct ChartReading: View {
    let panel: ChartPanel
    let selectedHour: Int
    let marker: HourMarker
    let ink: Color

    var body: some View {
        Text(panel.readout(marker.live ?? selectedHour))
            .font(.figure(.subheadline))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)      // large text: the reading gives way, the chart's name stays whole
            .contentTransition(.numericText())
    }
}

/// A tick for every hour that passes under a held finger.
private struct ScrubTick: View {
    let marker: HourMarker

    var body: some View {
        Color.clear
            .sensoryFeedback(.selection, trigger: marker.live) { _, hour in hour != nil }
    }
}

// MARK: - the numbers on the left

/// The numbers on the left of each chart. They are laid over the row of pages and stay put while the days
/// slide; they go to the scale of the day the pages rest on in the same ease as that day's page.
private struct ChartTicks: View {
    let place: Place
    let model: ChartModel
    let layout: ChartLayout
    let fit: ChartFit
    let palette: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // read here, so that a change of scale draws these numbers again and not the charts around them
        let own = fit.day != nil
        let hours = place.days.indices.contains(fit.last) ? place.days[fit.last].all : nil
        AxisNumbers(stretch: own ? 1 : 0, model: model, layout: layout, hours: hours, palette: palette)
            .animation(reduceMotion ? nil : own ? ChartFit.settle : ChartFit.release, value: own)
            .frame(width: 60, height: layout.height)
            .allowsHitTesting(false)
            // what the axes run to, in words: the numbers themselves are a drawing
            .accessibilityElement()
            .accessibilityIdentifier("chart-axis")
            .accessibilityLabel(tr("Scale of the charts"))
            .accessibilityValue(model.scaleWords(over: own ? hours : nil))
    }
}

/// The axis numbers at one instant of the way from the common scale (`stretch` 0) to a day's own (1). A
/// number rides up or down with its grid line; one that only one of the two scales has fades in or out.
private struct AxisNumbers: View, @preconcurrency Animatable {
    var stretch: Double
    let model: ChartModel
    let layout: ChartLayout
    /// The hours of the day whose scale this is, or was last.
    let hours: Range<Int>?
    let palette: Palette

    var animatableData: Double {
        get { stretch }
        set { stretch = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            for (n, panel) in model.panels.enumerated() {
                let frame = layout.plot(n)
                let axis = panel.axis(over: hours, stretch: stretch)
                for mark in axis.marks {
                    let y = frame.minY + frame.height * CGFloat(1 - (mark.value - axis.bottom) / (axis.top - axis.bottom))
                    // a number whose line leaves through the top of its chart goes out at the edge, not over the title
                    let show = mark.strength * Double(min(1, max(0, (y - frame.minY + 2) / 6)))
                    guard show > 0.01 else { continue }
                    var faded = context
                    faded.opacity = show
                    let text = faded.resolve(Text(verbatim: Num.tick(mark.value)).font(.caption2.weight(.medium)).foregroundStyle(palette.muted))
                    let size = text.measure(in: CGSize(width: 80, height: 40))
                    let box = CGRect(x: 4, y: y - size.height / 2, width: size.width + 8, height: size.height)
                    faded.fill(Path(roundedRect: box, cornerRadius: size.height / 2), with: .color(palette.ground.opacity(0.72)))
                    faded.draw(text, at: CGPoint(x: 8, y: y), anchor: .leading)
                }
            }
        }
    }
}

// MARK: - the scale of a day

/// Which day's charts are on a scale of their own. While the days move, every page is drawn to the top of
/// the whole forecast, so neighbours meet at their edges. Half a second after they have come to rest, the
/// page they rest on eases to that day's own scale, where a day of small waves is not a flat line under
/// the room a big day needs. As soon as they set off again it goes back, before the next page is far in.
@MainActor
@Observable
final class ChartFit {
    /// The ease to a day's own scale, and the quick way back when the days set off.
    static let settle = Animation.easeInOut(duration: 0.45)
    static let release = Animation.easeOut(duration: 0.18)

    /// The day, by its place in the row, whose page is on its own scale; nil while the days move and for
    /// the half second after.
    private(set) var day: Int?
    /// The day that last was: the axis numbers come back from its scale.
    private(set) var last: Int
    @ObservationIgnored private var wait: Task<Void, Never>?

    /// A place opens at rest on a day: its charts are on that day's scale from the first frame.
    init(day: Int) {
        self.day = day
        last = day
    }

    /// The days have come to rest on a day.
    func rest(on index: Int) {
        wait?.cancel()
        guard day != index else { return }
        wait = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            Trace.log("fit day=\(index)")
            self.last = index
            self.day = index
        }
    }

    /// The days have set off.
    func leave() {
        wait?.cancel()
        wait = nil
        guard day != nil else { return }
        Trace.log("fit off")
        day = nil
    }

    /// The days themselves are other days (a newer forecast): on the chosen one at once, without a move.
    func reset(to index: Int) {
        wait?.cancel()
        wait = nil
        last = index
        day = index
    }
}

/// The scale one chart is drawn to at an instant: its top, and the marks of its axis with how strongly each shows.
struct ChartAxis {
    struct Mark {
        let value: Double
        /// 1 is a mark in full; one that is coming or going is in between.
        let strength: Double
    }

    let top: Double
    let bottom: Double
    let marks: [Mark]
}

extension ChartPanel {
    /// What a chart is fitted to a day by: its value in an hour, and the tightest top it ever gets. The
    /// floors of the surf side are those of the page's `rescale()`.
    struct Fit {
        let value: (Int) -> Double
        let floor: Double
    }

    /// The top of this chart on a day of its own: the day's highest value with a fifth of air above it,
    /// never tighter than the chart's floor and never looser than the scale of the whole forecast.
    func top(over hours: Range<Int>) -> Double {
        guard let fit else { return top }
        return min(top, max(fit.floor, (hours.map(fit.value).max() ?? 0) * 1.2))
    }

    /// The marks of the axis when it ends at a day's `top`. The common ones stay while two of them still
    /// fit under it: the numbers then only ride up. Otherwise the page's steps: at most four and a half to the top.
    private func marks(to own: Double) -> [Double] {
        let kept = ticks.filter { $0 < own * 0.95 }
        if kept.count >= 2 { return kept }
        let step = [0.25, 0.5, 1, 2, 5, 10, 20, 50, 100].first { own / $0 <= 4.5 } ?? 200
        return Array(stride(from: step, to: own * 0.95, by: step))
    }

    /// The scale at `stretch` of the way from the common one (0) to the own one of the day with these hours (1).
    func axis(over hours: Range<Int>?, stretch: Double) -> ChartAxis {
        let common = ChartAxis(top: top, bottom: bottom, marks: ticks.map { ChartAxis.Mark(value: $0, strength: 1) })
        guard let hours, stretch > 0, fit != nil else { return common }
        let own = top(over: hours)
        guard own < top else { return common }
        // even steps of the picture, not of the number at the top: the curves rise at one speed all the way
        let now = 1 / ((1 - stretch) / top + stretch / own)
        let to = marks(to: own)
        var marks = ticks.map { ChartAxis.Mark(value: $0, strength: to.contains($0) ? 1 : 1 - stretch) }
        marks += to.filter { !ticks.contains($0) }.map { ChartAxis.Mark(value: $0, strength: stretch) }
        return ChartAxis(top: now, bottom: bottom, marks: marks)
    }
}

extension ChartModel {
    /// What the charts that follow the day run to, in words: over one day's hours, or over the whole forecast.
    func scaleWords(over hours: Range<Int>?) -> String {
        panels.filter { $0.fit != nil }
            .map { panel in tr("\(panel.title) up to \(Num.tick(hours.map { panel.top(over: $0) } ?? panel.top))") }
            .joined(separator: ", ")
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
    /// Set for a chart that goes to the scale of the day in view. One that does not start at zero, or has
    /// marks at fixed heights in it (the tide, the score, a share of the sky, the strip under the new snow),
    /// keeps the scale of the whole forecast.
    var fit: Fit?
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
                           fit: ChartPanel.Fit(value: { max(sea[$0].high, sea[$0].surf) }, floor: 1.2),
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
                           top: topPeriod, ticks: topPeriod > 16 ? [5, 10, 15] : [5, 10],
                           fit: ChartPanel.Fit(value: { sea[$0].period }, floor: 9), readout: { "\(Num.int(sea[$0].period)) s" }),
                ChartPanel(kind: .energy, key: .energy, title: tr("Wave energy"), note: tr("Kilowatts per metre of wave"), height: 88,
                           // a big Atlantic swell carries hundreds of kilowatts: at a step of 50 its numbers lay on each other
                           top: topEnergy, ticks: upTo(topEnergy, step: topEnergy <= 20 ? 5 : topEnergy <= 100 ? 20 : topEnergy <= 250 ? 50
                                                       : topEnergy <= 500 ? 100 : topEnergy <= 1_000 ? 200 : 500),
                           fit: ChartPanel.Fit(value: { sea[$0].energy }, floor: 6), readout: { "\(Num.int(sea[$0].energy)) kW/m" }),
                ChartPanel(kind: .wind, key: .wind, title: tr("Wind"), note: tr("Knots. Thin line: gusts"), height: 88, footer: 22,
                           top: topWind, ticks: topWind > 32 ? [10, 20, 30] : [10, 20],
                           fit: ChartPanel.Fit(value: { Double(max(sea[$0].wind, sea[$0].gust)) }, floor: 14),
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
                           fit: ChartPanel.Fit(value: { depths[$0] }, floor: 50), readout: { snow[$0].depth.map { "\($0) cm" } ?? "–" }),
                ChartPanel(kind: .temp, key: .temp, title: tr("Temperature"), note: tr("°C at \(info.elevation) m. Thin line: feels like"), height: 84,
                           top: topTemp, bottom: lowTemp, ticks: upTo(topTemp, step: topTemp - lowTemp > 30 ? 10 : 5, from: lowTemp + 5),
                           readout: { tr("\(Num.minus(snow[$0].temp))°, feels \(Num.minus(snow[$0].feels))°") }),
                ChartPanel(kind: .cloud, key: .cloud, title: tr("Cloud"), note: tr("Share of the sky covered"), height: 62,
                           top: 100, ticks: [50], readout: { snow[$0].cloud.map { "\($0)%" } ?? "–" }),
                ChartPanel(kind: .skiWind, key: .wind, title: tr("Wind"), note: tr("km/h. Thin: gusts. Dashed: top lifts stop"), height: 84, footer: 22,
                           top: topWind, ticks: topWind > 80 ? [30, 60] : [20, 40].filter { $0 < topWind },
                           fit: ChartPanel.Fit(value: { Double(max(snow[$0].wind, snow[$0].gust)) }, floor: 30),
                           readout: { tr("\(snow[$0].wind) km/h \(Geo.compass(snow[$0].windDir)), gusts \(snow[$0].gust)") }),
                ChartPanel(kind: .freeze, key: .freeze, title: tr("Freezing level"), note: tr("Metres. Dashed: bottom and top lift"), height: 78,
                           top: topLevel, ticks: upTo(topLevel, step: topLevel > 4_000 ? 2_000 : 1_000),
                           // never tighter than the lifts: their two lines are what the curve is read against
                           fit: ChartPanel.Fit(value: { levels[$0] }, floor: Double(info.top) + 500),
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
    let marker: HourMarker
    let width: CGFloat
    let palette: Palette
    let track: DayTrack
    let fit: ChartFit
    let pass: (ForecastDay, Bool) -> Void
    let pick: (Int) -> Void

    @State private var position: ScrollPosition
    /// The page in the middle. Only it and its two neighbours are drawn: the others are empty pages of the same size.
    @State private var near: Int
    /// A finger is held on a page and moves the hour: the pages stay where they are meanwhile.
    @State private var scrubbing = false

    init(place: Place, model: ChartModel, layout: ChartLayout, now: Date, selectedHour: Int, marker: HourMarker, width: CGFloat,
         palette: Palette, track: DayTrack, fit: ChartFit, pass: @escaping (ForecastDay, Bool) -> Void, pick: @escaping (Int) -> Void) {
        self.place = place
        self.model = model
        self.layout = layout
        self.now = now
        self.selectedHour = selectedHour
        self.marker = marker
        self.width = width
        self.palette = palette
        self.track = track
        self.fit = fit
        self.pass = pass
        self.pick = pick
        _position = State(initialValue: ScrollPosition(x: track.progress * width))
        _near = State(initialValue: track.middle)
    }

    var body: some View {
        let days = place.days
        // read here and handed to the pages as a yes or no: only the page whose answer changes is drawn again
        let fitted = fit.day
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(days.indices, id: \.self) { index in
                    if abs(index - near) <= 1 {
                        let day = days[index]
                        DaySlice(place: place, model: model, stamp: model.stamp, layout: layout, day: day, now: now,
                                 own: index == fitted, marker: marker,
                                 pageWidth: width, palette: palette, pick: pick, scrub: { scrubbing = $0 })
                            .equatable()
                            // the picked hour is a layer of its own over the page: the charts under it stay as drawn
                            .overlay {
                                HourLine(place: place, layout: layout, panels: model.panels.count, day: day, now: now,
                                         selectedHour: day.all.contains(selectedHour) ? selectedHour : nil, marker: marker,
                                         pageWidth: width, palette: palette)
                            }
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
    /// Whether the page is on its own day's scale: the days rest on it. Else on that of the whole forecast.
    let own: Bool
    /// Where the hour under a held finger is put, for whatever follows the finger.
    let marker: HourMarker
    /// The day fills the screen from midnight to midnight.
    let pageWidth: CGFloat
    let palette: Palette
    let pick: (Int) -> Void
    /// A finger is held on the page, or has let go.
    var scrub: (Bool) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A page is drawn again only when something it shows has changed: not for an hour that is picked.
    nonisolated static func == (a: DaySlice, b: DaySlice) -> Bool {
        a.day == b.day && a.own == b.own && a.pageWidth == b.pageWidth && a.now == b.now
            && a.stamp == b.stamp && a.layout.height == b.layout.height && a.palette.world == b.palette.world
    }

    var body: some View {
        let clock = place.clock
        let start = clock.start(ofDay: day.id), end = clock.start(ofDay: day.id + 1)
        let width = pageWidth, hourWidth = pageWidth / CGFloat(max(1, end.timeIntervalSince(start) / 3_600))
        let dayWord = tr(word: clock.dayName(place.hours[day.all.lowerBound].time, now: now))
        SliceDrawing(stretch: own ? 1 : 0, place: place, model: model, layout: layout, day: day, now: now,
                     start: start, hourWidth: hourWidth, palette: palette)
            // the curves, the fills, the window's colour and the grid go to the day's scale in one ease, and
            // back in a shorter one when the days set off
            .animation(reduceMotion ? nil : own ? ChartFit.settle : ChartFit.release, value: own)
            .frame(width: width, height: layout.height)
            .contentShape(.rect)
            .onTapGesture { location in
                if let hit = hour(at: location.x, start: start, hourWidth: hourWidth) { pick(hit) }
            }
            // A finger held down takes the line along: every hour it passes is read out above the charts and
            // shown on the maps. Those read the marker themselves; the screen is told the hour once, when
            // the finger lifts, so it is not drawn again for every hour on the way.
            .gesture(HoldScrub { x, holding in
                scrub(holding)
                if holding {
                    if let hit = hour(at: x, start: start, hourWidth: hourWidth), hit != marker.live {
                        Trace.log("scrub hour=\(hit)")
                        marker.live = hit
                    }
                } else if let last = marker.live {
                    Trace.log("scrub lifted")
                    pick(last)
                    marker.live = nil
                }
            })
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("charts\(day.id - clock.dayNumber(now))")
            .accessibilityLabel(tr("Charts for \(dayWord)"))
            .accessibilityValue(model.scaleWords(over: day.all))        // what this day's own scale runs to
            .accessibilityHint(tr("The forecast table shows the same hours as numbers."))
    }
}

/// One day's page at one instant of the way from the common scale (`stretch` 0) to the day's own (1).
/// SwiftUI moves `stretch` and asks for the picture again on every frame of the ease; nothing else on the
/// screen is drawn for it.
private struct SliceDrawing: View, @preconcurrency Animatable {
    var stretch: Double
    let place: Place
    let model: ChartModel
    let layout: ChartLayout
    let day: ForecastDay
    let now: Date
    let start: Date
    let hourWidth: CGFloat
    let palette: Palette

    var animatableData: Double {
        get { stretch }
        set { stretch = newValue }
    }

    var body: some View {
        Canvas { context, size in
            Trace.time("draw day=\(day.id - place.clock.dayNumber(now)) stretch=\(Trace.p(stretch))") {
                var pen = ChartPen(context: context, place: place, palette: palette, start: start, hourWidth: hourWidth,
                                   width: size.width, indices: day.all, now: now, minScore: model.minScore)
                pen.header(day: day, height: size.height)
                for (n, panel) in model.panels.enumerated() {
                    pen.draw(panel, to: panel.axis(over: day.all, stretch: stretch), in: layout.plot(n), nights: model.nights)
                }
                pen.hourAxis(y: size.height - ChartLayout.hourAxis)
            }
        }
    }
}

extension DaySlice {
    /// The hour under a point of the page.
    fileprivate func hour(at x: CGFloat, start: Date, hourWidth: CGFloat) -> Int? {
        let time = start.addingTimeInterval(Double(x / hourWidth) * 3_600)
        let hours = place.hours
        return day.all.first { hours[$0].time <= time && time < hours[$0].end }
            ?? day.all.min { abs(hours[$0].time.timeIntervalSince(time)) < abs(hours[$1].time.timeIntervalSince(time)) }
    }
}

/// The picked hour on a day's page: a line through every chart, and the time at its top. It lies over the
/// page as a layer of its own and reads the hour under a held finger itself, so a finger moving along a
/// chart draws this again, a few strokes, and leaves the charts under it as they are.
private struct HourLine: View {
    let place: Place
    let layout: ChartLayout
    /// How many charts the page has.
    let panels: Int
    let day: ForecastDay
    let now: Date
    /// The hour the screen is on, when it is one of this day's.
    let selectedHour: Int?
    let marker: HourMarker
    let pageWidth: CGFloat
    let palette: Palette

    var body: some View {
        let hour = marker.live ?? selectedHour
        let clock = place.clock
        let start = clock.start(ofDay: day.id), end = clock.start(ofDay: day.id + 1)
        let hourWidth = pageWidth / CGFloat(max(1, end.timeIntervalSince(start) / 3_600))
        Canvas { context, size in
            guard let hour, day.all.contains(hour) else { return }
            var pen = ChartPen(context: context, place: place, palette: palette, start: start, hourWidth: hourWidth,
                               width: size.width, indices: day.all, now: now, minScore: 0)
            for n in 0..<panels { pen.hourLine(hour, in: layout.plot(n)) }
            pen.hourMark(hour)
        }
        .frame(width: pageWidth, height: layout.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

    /// The line of the picked hour through one chart.
    mutating func hourLine(_ index: Int, in band: CGRect) {
        guard indices.contains(index) else { return }
        let at = mid(index)
        context.stroke(Path { $0.move(to: CGPoint(x: at, y: band.minY)); $0.addLine(to: CGPoint(x: at, y: band.maxY)) },
                       with: .color(palette.chartLine), style: StrokeStyle(lineWidth: 1.5))
    }

    /// `axis` is the scale the chart is drawn to at this instant: the common one, a day's own, or on the way.
    mutating func draw(_ panel: ChartPanel, to axis: ChartAxis, in band: CGRect, nights: [(start: Date, end: Date)]) {
        let frame = CGRect(x: 0, y: band.minY, width: width, height: band.height)
        let span = axis.top - axis.bottom
        func y(_ value: Double) -> CGFloat { frame.maxY - frame.height * CGFloat((value - axis.bottom) / span) }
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
        for mark in axis.marks {
            plot.stroke(line(y(mark.value)), with: .color(palette.chartLine.opacity(0.12 * mark.strength)), lineWidth: 1)
        }

        series(panel, &plot, frame: frame, y: y)

        let nowX = x(now)
        if nowX >= 0 && nowX <= width, let first = core.first, let last = core.last, now >= first.time, now <= last.end {
            plot.stroke(Path { $0.move(to: CGPoint(x: nowX, y: frame.minY)); $0.addLine(to: CGPoint(x: nowX, y: frame.maxY)) },
                        with: .color(palette.chartLine.opacity(0.75)), lineWidth: 1)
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
            dashed(&plot, y(info.profile.flat))        // above the top of the scale it is outside the plot, and cut off with it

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
            dashed(&plot, y(70))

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

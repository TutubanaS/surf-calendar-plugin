import SwiftUI

/// The headline about your own places, with the place it names drawn under it: the waves of
/// the coming days with the windows marked, or the snow day by day.
struct HeroCard: View {
    let headline: Headline
    let place: Place?
    let data: Dataset
    let now: Date
    let open: () -> Void
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .caption2) private var chartHeight: CGFloat = 84

    var body: some View {
        if headline.target == nil {
            card
        } else {
            Button(action: open) { card }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the forecast")
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(headline.titleLines, id: \.self) { line in
                        // the hours of a window stay together: no break at the dash
                        Text(verbatim: line.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.display((headline.titleLines.first?.count ?? 0) > 18 ? .title3 : .title2))
                .foregroundStyle(palette.heroInk)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(headline.title)
                sub
                    .font(.subheadline)
                    .foregroundStyle(palette.heroMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, place == nil ? 20 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)

            if let place {
                Text(caption(place))
                    .font(.caption)
                    .foregroundStyle(palette.heroMuted)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                MiniForecast(place: place, now: now)
                    .frame(height: chartHeight)
                    .accessibilityHidden(true)
            }
        }
        .background(LinearGradient(colors: [palette.heroTop, palette.heroBottom], startPoint: .top, endPoint: .bottom))
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
    }

    private var sub: Text {
        guard let score = headline.score else { return Text(headline.lead) }
        let band = Band(score: score, minScore: data.minScore)
        let points = Text(verbatim: "\(Num.short(score))/10")
            .font(.figure(.subheadline))
            .foregroundStyle(palette.heroBand(band))
        return Text("\(Text(verbatim: headline.lead))\(points)\(Text(verbatim: headline.trail))")
    }

    private func caption(_ place: Place) -> String {
        place.world == .ski
            ? "New snow at \(place.name), day by day"
            : "Waves at \(place.name) over the next \(data.forecastDays) days"
    }
}

/// A place's forecast at a glance, drawn for the headline card.
struct MiniForecast: View {
    let place: Place
    let now: Date
    @Environment(\.palette) private var palette

    var body: some View {
        Canvas { context, size in
            switch place.kind {
            case .surf(let info): sea(&context, size, info)
            case .ski(let info): snow(&context, size, info)
            }
        }
    }

    private func resolve(_ context: GraphicsContext, _ text: String, bold: Bool = false) -> GraphicsContext.ResolvedText {
        context.resolve(Text(verbatim: text).font(.caption2.weight(bold ? .semibold : .medium)).foregroundStyle(palette.heroInk))
    }

    /// The height of a label at the reader's text size: the room the drawing leaves for the words in it.
    private func labelHeight(_ context: GraphicsContext) -> CGFloat {
        resolve(context, "Today").measure(in: CGSize(width: 200, height: 100)).height
    }

    /// Draws a day label on the bottom strip unless it would run into the one before it or off the card.
    private func dayLabel(_ context: inout GraphicsContext, _ text: String, x: CGFloat, size: CGSize, lastEnd: inout CGFloat) {
        let resolved = resolve(context, text)
        let width = resolved.measure(in: CGSize(width: 200, height: 100)).width
        guard x >= lastEnd + 8, x + width <= size.width - 6 else { return }
        context.draw(resolved, at: CGPoint(x: x, y: size.height - 5), anchor: .bottomLeading)
        lastEnd = x + width
    }

    /// Draws "now" or "today" at the top, kept inside the card.
    private func topLabel(_ context: inout GraphicsContext, _ text: String, x: CGFloat, size: CGSize) {
        let resolved = resolve(context, text, bold: true)
        let width = resolved.measure(in: CGSize(width: 200, height: 100)).width
        context.draw(resolved, at: CGPoint(x: max(4, min(x, size.width - width - 6)), y: 0), anchor: .topLeading)
    }

    /// Wave height over the whole forecast; the crest is lit where a window sits.
    private func sea(_ context: inout GraphicsContext, _ size: CGSize, _ info: SurfInfo) {
        let hours = place.hours
        guard let first = hours.first, let last = hours.last else { return }
        let t0 = first.time.timeIntervalSince1970
        let span = max(last.time.timeIntervalSince1970 - t0, 3_600)
        let text = labelHeight(context)
        let base = text + 10, pad = text + 4
        let top = max(3, (info.hours.map(\.height).max() ?? 0) * 1.25)
        func x(_ date: Date) -> CGFloat { CGFloat((date.timeIntervalSince1970 - t0) / span) * size.width }
        func y(_ metres: Double) -> CGFloat { size.height - base - CGFloat(min(metres, top) / top) * (size.height - base - pad) }

        let points = hours.indices.map { CGPoint(x: x(hours[$0].time), y: y(info.hours[$0].height)) }
        var outline = [CGPoint(x: 0, y: points[0].y)] + points
        outline.append(CGPoint(x: size.width, y: points[points.count - 1].y))
        var area = Path.smooth(outline)
        area.addLine(to: CGPoint(x: size.width, y: size.height))
        area.addLine(to: CGPoint(x: 0, y: size.height))
        area.closeSubpath()
        context.fill(area, with: .color(palette.heroFill))

        var lastEnd = -CGFloat.infinity
        for (n, day) in place.days.enumerated() {
            let start = x(place.clock.start(ofDay: day.id))
            if start > 0 {
                context.stroke(Path { $0.move(to: CGPoint(x: start, y: pad)); $0.addLine(to: CGPoint(x: start, y: size.height)) },
                               with: .color(palette.heroInk.opacity(0.14)), lineWidth: 1)
            }
            if n % 3 == 0 {
                dayLabel(&context, place.clock.dayLabel(hours[day.all.lowerBound].time), x: max(start, 0) + 6, size: size, lastEnd: &lastEnd)
            }
        }

        for window in place.windows {
            let crest = hours.indices.filter { hours[$0].time >= window.start && hours[$0].time <= window.end }.map { points[$0] }
            if crest.count > 1 {
                context.stroke(Path.smooth(crest), with: .color(palette.fireFill),
                               style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            }
        }

        if now >= first.time && now <= last.time {
            let at = x(now)
            context.stroke(Path { $0.move(to: CGPoint(x: at, y: 2)); $0.addLine(to: CGPoint(x: at, y: size.height - base)) },
                           with: .color(palette.heroInk.opacity(0.8)), lineWidth: 1)
            topLabel(&context, "now", x: at + 4, size: size)
        }
    }

    /// New snow per day; a day with a good stretch on the lifts is lit.
    private func snow(_ context: inout GraphicsContext, _ size: CGSize, _ info: SkiInfo) {
        let days = place.days
        guard !days.isEmpty else { return }
        let text = labelHeight(context)
        let base = text + 10, pad = text + 4
        let daily = days.map { day in day.all.reduce(0.0) { $0 + info.hours[$1].snow } }
        let top = max(10, (daily.max() ?? 0) * 1.2)
        let width = size.width / CGFloat(days.count)
        let today = place.clock.dayNumber(now)

        context.fill(Path(CGRect(x: 0, y: size.height - base, width: size.width, height: base)), with: .color(palette.heroFill))
        var lastEnd = -CGFloat.infinity
        for (n, day) in days.enumerated() {
            let height = CGFloat(daily[n] / top) * (size.height - base - pad)
            let x = CGFloat(n) * width
            let first = place.hours[day.all.lowerBound].time, last = place.hours[day.all.upperBound - 1].end
            let good = place.windows.contains { $0.end > first && $0.start < last }
            if height > 0.5 {
                let bar = CGRect(x: x + width * 0.18, y: size.height - base - height, width: width * 0.64, height: height + 3)
                context.fill(Path(roundedRect: bar, cornerRadius: 3), with: .color(good ? palette.fireFill : palette.heroInk.opacity(0.55)))
            } else if good {
                let mark = CGRect(x: x + width * 0.18, y: size.height - base - 3, width: width * 0.64, height: 3)
                context.fill(Path(mark), with: .color(palette.fireFill))
            }
            if day.id == today { topLabel(&context, "today", x: x + 2, size: size) }
            if n % 3 == 0 { dayLabel(&context, place.clock.dayLabel(first), x: x + 6, size: size, lastEnd: &lastEnd) }
        }
    }
}

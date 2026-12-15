import SwiftUI

/// The headline about your own places, with the place it names drawn under it: the waves of
/// the coming days with the windows marked, or the snow day by day.
struct HeroCard: View {
    let headline: Headline
    let place: Place?
    let data: Dataset
    let now: Date
    /// How many days ahead the card looks; 0 is the whole forecast.
    var horizon = 0
    var setHorizon: ((Int) -> Void)?
    /// What the card is about ("soonest", "best", "nearest", "place:<id>"), the places it can be about, and the way to change it.
    var lead = "soonest"
    var choices: [Place] = []
    var setLead: ((String) -> Void)?
    let open: () -> Void
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .caption2) private var chartHeight: CGFloat = 84
    /// The face on the card, the one it is fading away from, and how far the fade has come.
    @State private var shown: Face?
    @State private var leaving: Face?
    @State private var mix = 1.0

    /// The days the card covers.
    private var days: Int { horizon > 0 && horizon < data.forecastDays ? horizon : data.forecastDays }

    var body: some View {
        Group {
            if headline.target == nil {
                card
            } else {
                Button(action: open) { card }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(tr("Opens the forecast"))
            }
        }
        // A long press lifts the card, like an app on the home screen, and offers what it can be about and
        // how far ahead it looks: the end of a long forecast is the earliest heads-up, not the surest.
        .contextMenu {
            if let setHorizon {
                    Picker(tr("Look ahead"), selection: Binding(get: { days }, set: { setHorizon($0 >= data.forecastDays ? 0 : $0) })) {
                        ForEach([3, 5, 7, data.forecastDays].filter { $0 <= data.forecastDays }, id: \.self) { count in
                            Text(count >= data.forecastDays ? tr("The whole forecast (\(count) days)") : tr("The next \(count) days")).tag(count)
                        }
                    }
                    if let setLead {
                        Picker(tr("About"), selection: Binding(get: { lead }, set: setLead)) {
                            Text(tr("The best in that time")).tag("best")
                            Text(tr("The next window")).tag("soonest")
                            Text(data.world == .ski ? tr("The resort nearest to me") : tr("The spot nearest to me")).tag("nearest")
                        }
                        if !choices.isEmpty {
                            // one place of the reader's own, chosen from their places
                            Menu {
                                ForEach(choices) { place in
                                    Button {
                                        setLead("place:\(place.id)")
                                    } label: {
                                        if lead == "place:\(place.id)" { Label(place.name, systemImage: "checkmark") } else { Text(place.name) }
                                    }
                                }
                            } label: {
                                Label(data.world == .ski ? tr("Always a specific resort") : tr("Always a specific spot"), systemImage: lead.hasPrefix("place:") ? "checkmark" : "pin")
                            }
                        }
                    }
            }
        }
    }

    /// What the card says and draws at one moment.
    private struct Face {
        let key: String
        let headline: Headline
        let place: Place?
        let days: Int
    }

    private var face: Face {
        Face(key: "\(headline.title)|\(headline.lead)|\(headline.trail)|\(place?.id ?? "")|\(days)", headline: headline, place: place, days: days)
    }

    private var card: some View {
        // Everything the card says and draws is one face. When it is about another place, the face that was
        // there fades away over the new one, in the same spot and at the same height. The fade is driven here,
        // by hand: left to the list the card sits in, a change of its row is not animated at all.
        let face = face
        return ZStack(alignment: .topLeading) {
            content(face)
                .opacity(leaving == nil ? 1 : mix)
            if let leaving {
                content(leaving)
                    .opacity(1 - mix)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background(LinearGradient(colors: [palette.heroTop, palette.heroBottom], startPoint: .top, endPoint: .bottom))
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .onChange(of: face.key, initial: true) {
            if let shown, shown.key != face.key {
                leaving = shown
                mix = 0
                Trace.log("island fade begins")
                // One frame with the old face in full over the new, and only then the fade. Set and animated
                // in one go, the old face would be put on screen already faded out, and nothing would move.
                let turn = face.key
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(20))
                    guard self.face.key == turn || leaving != nil else { return }
                    withAnimation(.easeInOut(duration: 0.55)) {
                        mix = 1
                    } completion: {
                        Trace.log("island fade ends")
                        if mix == 1 { leaving = nil }
                    }
                }
            }
            shown = face
        }
    }

    private func content(_ face: Face) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                // room for two lines of title and three of text, whatever is said: the card keeps one height
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: "A\nA").font(.display(.title2))
                    Text(verbatim: "A\nA\nA").font(.subheadline)
                }
                .hidden()
                .accessibilityHidden(true)
                words(face.headline)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, face.place == nil ? 20 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)

            if let place = face.place {
                Text(caption(place, days: face.days))
                    .font(.caption)
                    .foregroundStyle(palette.heroMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                MiniForecast(place: place, now: now, until: face.days < data.forecastDays ? now.addingTimeInterval(Double(face.days) * 86_400) : nil)
                    .frame(height: chartHeight)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The headline and the line under it.
    private func words(_ headline: Headline) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(headline.titleLines, id: \.self) { line in
                    // the hours of a window stay together: no break at the dash
                    Text(verbatim: line.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .font(.display((headline.titleLines.first?.count ?? 0) > 18 ? .title3 : .title2))
            .foregroundStyle(palette.heroInk)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headline.title)
            sub(headline)
                .font(.subheadline)
                .foregroundStyle(palette.heroMuted)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
        }
    }

    private func sub(_ headline: Headline) -> Text {
        guard let score = headline.score else { return Text(headline.lead) }
        let band = Band(score: score, minScore: data.minScore)
        let points = Text(verbatim: "\(Num.short(score))/10")
            .font(.figure(.subheadline, weight: .score(score)))
            .foregroundStyle(palette.heroBand(band))
        return Text("\(Text(verbatim: headline.lead))\(points)\(Text(verbatim: headline.trail))")
    }

    private func caption(_ place: Place, days: Int) -> String {
        place.world == .ski
            ? tr("Snow on the ground at \(place.name); + is new snow, in cm")
            : tr("Waves at \(place.name) over the next \(days) days")
    }
}

/// A place's forecast at a glance, drawn for the headline card.
struct MiniForecast: View {
    let place: Place
    let now: Date
    /// Where the drawing ends, when not at the end of the forecast.
    var until: Date?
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

    /// A day begins here: a faint dotted line over the drawing, and a firmer tick where the day's name stands.
    private func dayLine(_ context: inout GraphicsContext, x: CGFloat, from top: CGFloat, size: CGSize, base: CGFloat) {
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: top)); $0.addLine(to: CGPoint(x: x, y: size.height - base)) },
                       with: .color(palette.heroInk.opacity(0.16)), style: StrokeStyle(lineWidth: 1, dash: [1.5, 3.5]))
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: size.height - base)); $0.addLine(to: CGPoint(x: x, y: size.height - base + 5)) },
                       with: .color(palette.heroInk.opacity(0.35)), lineWidth: 1)
    }

    /// Now: a line down to the drawing, a dot where it meets it, and the word on a small plate at the top.
    /// Returns where the plate is, for what is written near it.
    @discardableResult
    private func nowMark(_ context: inout GraphicsContext, x: CGFloat, crest: CGFloat, words: String, size: CGSize) -> CGRect {
        let resolved = resolve(context, words, bold: true)
        let measured = resolved.measure(in: CGSize(width: 200, height: 100))
        let plate = CGRect(x: max(4, min(x - measured.width / 2 - 7, size.width - measured.width - 18)), y: 0,
                           width: measured.width + 14, height: measured.height + 4)
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: plate.maxY)); $0.addLine(to: CGPoint(x: x, y: crest)) },
                       with: .color(palette.heroInk.opacity(0.85)), lineWidth: 1.5)
        context.fill(Path(ellipseIn: CGRect(x: x - 4.5, y: crest - 4.5, width: 9, height: 9)), with: .color(palette.heroBottom))
        context.fill(Path(ellipseIn: CGRect(x: x - 3, y: crest - 3, width: 6, height: 6)), with: .color(palette.heroInk))
        context.fill(Path(roundedRect: plate, cornerRadius: plate.height / 2), with: .color(palette.heroInk.opacity(0.18)))
        context.draw(resolved, at: CGPoint(x: plate.midX, y: plate.midY), anchor: .center)
        return plate
    }

    /// Draws "now" or "today" at the top, kept inside the card.
    private func topLabel(_ context: inout GraphicsContext, _ text: String, x: CGFloat, size: CGSize) {
        let resolved = resolve(context, text, bold: true)
        let width = resolved.measure(in: CGSize(width: 200, height: 100)).width
        context.draw(resolved, at: CGPoint(x: max(4, min(x, size.width - width - 6)), y: 0), anchor: .topLeading)
    }

    /// Wave height over the whole forecast; the crest is lit where a window sits.
    private func sea(_ context: inout GraphicsContext, _ size: CGSize, _ info: SurfInfo) {
        let hours = until.map { end in Array(place.hours.prefix { $0.time <= end }) } ?? place.hours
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
        for (n, day) in place.days.enumerated() where day.all.lowerBound < hours.count {     // the days the drawing reaches
            let start = x(place.clock.start(ofDay: day.id))
            if start > 0 {
                dayLine(&context, x: start, from: pad, size: size, base: base)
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
            let crest = hours.indices.last { hours[$0].time <= now }.map { points[$0].y } ?? size.height - base
            nowMark(&context, x: at, crest: crest, words: tr("now"), size: size)
        }
    }

    /// The snow on the ground over the forecast, like the sea on the surf side: it rises where snow falls,
    /// each day that brings new snow says how many centimetres, and its crest is lit where a good stretch sits.
    private func snow(_ context: inout GraphicsContext, _ size: CGSize, _ info: SkiInfo) {
        let hours = until.map { end in Array(place.hours.prefix { $0.time <= end }) } ?? place.hours
        guard let first = hours.first, let last = hours.last else { return }
        let t0 = first.time.timeIntervalSince1970
        let span = max(last.time.timeIntervalSince1970 - t0, 3_600)
        let text = labelHeight(context)
        let base = text + 10, pad = text + 4

        // the depth hour by hour; an hour without one keeps the last, and a forecast without any counts what falls
        var depths: [Double] = []
        var known = info.hours.first { $0.depth != nil }?.depth.map(Double.init)
        var fallen = 0.0
        for index in hours.indices {
            fallen += info.hours[index].snow
            if let depth = info.hours[index].depth { known = Double(depth) }
            depths.append(known ?? fallen)
        }
        // room above the snow for the numbers of the days
        let top = max(30, (depths.max() ?? 0) * 1.5)
        func x(_ date: Date) -> CGFloat { CGFloat((date.timeIntervalSince1970 - t0) / span) * size.width }
        func y(_ cm: Double) -> CGFloat { size.height - base - CGFloat(min(cm, top) / top) * (size.height - base - pad) }

        let points = hours.indices.map { CGPoint(x: x(hours[$0].time), y: y(depths[$0])) }
        var outline = [CGPoint(x: 0, y: points[0].y)] + points
        outline.append(CGPoint(x: size.width, y: points[points.count - 1].y))
        var area = Path.smooth(outline)
        area.addLine(to: CGPoint(x: size.width, y: size.height))
        area.addLine(to: CGPoint(x: 0, y: size.height))
        area.closeSubpath()
        context.fill(area, with: .color(palette.heroFill))

        var lastEnd = -CGFloat.infinity
        for (n, day) in place.days.enumerated() where day.all.lowerBound < hours.count {
            let start = x(place.clock.start(ofDay: day.id))
            if start > 0 {
                dayLine(&context, x: start, from: pad, size: size, base: base)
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

        var nowLabel: CGRect?
        if now >= first.time && now <= last.time {
            let at = x(now)
            // the depth right now gives the drawing its scale
            let index = hours.indices.last { hours[$0].time <= now }
            let words = tr("now, \(Int((index.map { depths[$0] } ?? 0).rounded())) cm")
            nowLabel = nowMark(&context, x: at, crest: index.map { points[$0].y } ?? size.height - base, words: words, size: size)
        }

        // What each day adds, above the snow on that day: the biggest falls first, and a number that would
        // run into one already written is left out.
        var marks: [(cm: Double, x: CGFloat, y: CGFloat)] = []
        for day in place.days {
            let range = day.all.clamped(to: hours.indices)
            guard !range.isEmpty else { continue }
            let cm = range.reduce(0.0) { $0 + info.hours[$1].snow }
            guard cm >= 0.5 else { continue }
            let crest = range.map { points[$0].y }.min() ?? size.height
            marks.append((cm, (points[range.lowerBound].x + points[range.upperBound - 1].x) / 2, crest))
        }
        var written = nowLabel.map { [$0] } ?? []
        for mark in marks.sorted(by: { $0.cm > $1.cm }) {
            let words = resolve(context, "+\(max(1, Int(mark.cm.rounded())))", bold: true)
            let measured = words.measure(in: CGSize(width: 200, height: 100))
            let rect = CGRect(x: max(2, min(mark.x - measured.width / 2, size.width - measured.width - 2)),
                              y: max(2, mark.y - measured.height - 3), width: measured.width, height: measured.height)
            if written.contains(where: { $0.insetBy(dx: -3, dy: -1).intersects(rect) }) { continue }
            written.append(rect)
            context.draw(words, at: rect.origin, anchor: .topLeading)
        }
    }
}

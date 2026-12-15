import SwiftUI

/// Every daylight (or lift) hour as one column, the way a Windguru table reads.
/// Scrolls sideways through the days; the row labels stay put.
struct ForecastTable: View {
    let place: Place
    /// When the forecast was made: with the place, what the numbers in the table are.
    let stamp: Date
    let minScore: Double
    let now: Date
    let selectedHour: Int
    /// The chosen day: where the table starts.
    let shown: Int
    /// The day last asked for by a tap on the strip of days, or by the strip coming to rest.
    let jump: DayJump
    /// Whether the table is drawn yet: until then it is its own height of empty room (see `PlaceDetail`).
    var live = true
    /// The day at the table's leading edge, while a hand moves the table: looking along it chooses the day.
    /// `rested` is true once the hand is off and the table has stopped.
    var leading: ((ForecastDay, _ rested: Bool) -> Void)?
    let pick: (Int) -> Void

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .caption) private var rowHeight: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 38
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 74
    @ScaledMetric(relativeTo: .caption) private var headerHeight: CGFloat = 28
    /// Whether a hand is moving the table, and the day at its leading edge.
    @State private var byHand = false
    @State private var atEdge: Int?

    var body: some View {
        let rows = TableRows.rows(for: place, minScore: minScore)
        if live {
            table(rows)
        } else {
            Color.clear.frame(height: headerHeight + rowHeight * CGFloat(rows.count + 1))
        }
    }

    private func table(_ rows: [TableRows.Row]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(place.days) { day in
                        dayColumns(day, rows: rows)
                            .id(day.id)
                            // the day that lies across the edge of the labels is the one being read
                            .onGeometryChange(for: Bool.self) { proxy in
                                let frame = proxy.frame(in: .scrollView), edge = labelWidth + columnWidth / 2
                                return frame.minX <= edge && frame.maxX > edge
                            } action: { across in
                                guard across else { return }
                                atEdge = day.id
                                if byHand { leading?(day, false) }
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.leading, labelWidth, for: .scrollContent)
            .contentMargins(.trailing, 16, for: .scrollContent)
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { old, new in
                // moved by a hand, not by a tap on the strip of days (that one is "animating")
                byHand = new == .tracking || new == .interacting || new == .decelerating
                if new == .idle, old != .animating, let day = atEdge.flatMap({ place.day($0) }) { leading?(day, true) }
            }
            .follows(jump, from: shown, with: proxy)
        }
        .frame(height: headerHeight + rowHeight * CGFloat(rows.count + 1))
        .overlay(alignment: .topLeading) { labels(rows) }
        .accessibilityLabel(tr("Forecast table. Scroll sideways for other days."))
    }

    private func labels(_ rows: [TableRows.Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: headerHeight)
            label(tr("Hour"))
            ForEach(rows) { row in
                label(tr(word: row.label))
            }
        }
        .frame(width: labelWidth, alignment: .leading)
        .background(palette.rail)
        .overlay(alignment: .trailing) { palette.line.frame(width: 1) }
        .accessibilityHidden(true)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(palette.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.leading, 16)
            .frame(height: rowHeight)
    }

    private func dayColumns(_ day: ForecastDay, rows: [TableRows.Row]) -> some View {
        let clock = place.clock
        let first = place.hours[day.all.lowerBound].time
        let title = day.id == clock.dayNumber(now) ? tr("Today") : clock.dayLabel(first)
        return VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 7)
                .frame(height: headerHeight)
            HStack(spacing: 0) {
                ForEach(TableRows.hours(of: day, in: place), id: \.self) { index in
                    HourColumn(place: place, stamp: stamp, minScore: minScore, index: index, rows: rows, now: now,
                               selected: index == selectedHour, width: columnWidth, rowHeight: rowHeight, pick: pick)
                        .equatable()
                }
            }
        }
        .frame(minWidth: columnWidth * 2, alignment: .leading)
        .overlay(alignment: .leading) { palette.ink.opacity(0.35).frame(width: 2) }
    }
}

/// One hour of the table: its label, then one cell per row. The screen around the table is redrawn for
/// every day and hour that is picked; a column only is when its own numbers, size or mark have changed.
private struct HourColumn: View, Equatable {
    let place: Place
    let stamp: Date
    let minScore: Double
    let index: Int
    let rows: [TableRows.Row]
    let now: Date
    let selected: Bool
    let width: CGFloat
    let rowHeight: CGFloat
    let pick: (Int) -> Void
    @Environment(\.palette) private var palette

    /// The rows follow from the place, the forecast and the calendar score, so those stand for them.
    nonisolated static func == (a: HourColumn, b: HourColumn) -> Bool {
        a.index == b.index && a.selected == b.selected && a.now == b.now && a.width == b.width && a.rowHeight == b.rowHeight
            && a.minScore == b.minScore && a.stamp == b.stamp && a.place.id == b.place.id && a.place.world == b.place.world
    }

    var body: some View {
        let hour = place.hours[index]
        let isNow = now >= hour.time && now < hour.end
        let gone = hour.end <= now
        Button {
            pick(index)
        } label: {
            VStack(spacing: 0) {
                Text(verbatim: hour.localHour < 10 ? "0\(hour.localHour)" : "\(hour.localHour)")
                    .font(.caption.weight(isNow ? .bold : .medium).monospacedDigit())
                    .foregroundStyle(isNow ? palette.ground : place.inWindow(hour.time) ? palette.ink : palette.muted)
                    .frame(width: width, height: rowHeight)
                    .background(isNow ? palette.ink : .clear)
                    .overlay(alignment: .bottom) {
                        if place.inWindow(hour.time) { palette.fireFill.frame(height: 3) }
                    }
                ForEach(rows) { row in
                    cell(row.cell(index))
                        .frame(width: width, height: rowHeight)
                        .overlay(alignment: .bottom) { palette.line.opacity(0.45).frame(height: 0.5) }
                }
            }
            .opacity(gone && !selected ? 0.5 : 1)
            // an hour without daylight (or with the lifts closed) is a shade darker: shown, not scored
            .background(selected ? palette.ink.opacity(0.1) : hour.isDay ? .clear : palette.chartNight)
            .overlay {
                if selected { Rectangle().strokeBorder(palette.ink, lineWidth: 1.5) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(hour))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func cell(_ cell: TableRows.Cell) -> some View {
        ZStack {
            if let band = cell.band {
                palette.fill(band)
            } else if let tint = cell.tint {
                tint
            }
            switch cell.content {
            case .text(let text):
                Text(verbatim: text)
                    .font(.figure(.caption, weight: cell.weight ?? (cell.dim ? .medium : .semibold)))
                    .foregroundStyle(cell.band.map { $0 == .flat ? palette.muted : palette.onFill } ?? (cell.dim ? palette.muted : palette.ink))
            case .arrow(let bearing):
                DirectionArrow()
                    .fill(palette.ink)
                    .frame(width: 13, height: 13)
                    .travelling(from: bearing)
            case .glyph(let glyph):
                Image(systemName: glyph.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.footnote)
            case .none:
                EmptyView()
            }
        }
    }

    private func spoken(_ hour: HourCore) -> String {
        let clock = place.clock
        let dayWord = tr(word: clock.dayName(hour.time, now: now))
        var parts = ["\(dayWord) \(clock.hhmm(hour.time))", tr("score \(Num.short(hour.score))")]
        switch place.kind {
        case .surf(let info):
            let h = info.hours[index]
            let kind = tr(word: h.kind.word)
            parts.append(tr("surf \(Num.one(h.surf)) metres every \(Num.int(h.period)) seconds"))
            parts.append(tr("wind \(h.wind) knots \(kind)"))
        case .ski(let info):
            let h = info.hours[index]
            parts.append(tr("\(h.fresh) centimetres of new snow"))
            parts.append(tr("\(Num.int(h.temp)) degrees, wind \(h.wind) kilometres per hour"))
        }
        return parts.joined(separator: ", ")
    }
}

/// What the table's rows are on each side, and what each cell shows.
enum TableRows {
    struct Cell {
        enum Content {
            case text(String)
            case arrow(Double)
            case glyph(SkyGlyph)
            case none
        }

        var content: Content
        /// A wash behind the number that grows with it.
        var tint: Color?
        var dim = false
        /// Set for score cells: the fill of the band.
        var band: Band?
        /// Set for score cells: the better the score, the heavier its number.
        var weight: Font.Weight?
    }

    struct Row: Identifiable {
        let label: String
        let cell: (Int) -> Cell
        var id: String { label }
    }

    private static func wash(light: UInt32, dark: UInt32, _ strength: Double) -> Color? {
        let alpha = max(0, min(0.85, strength))
        return alpha < 0.02 ? nil : Color(light: light, dark: dark, lightOpacity: alpha, darkOpacity: alpha)
    }

    /// The hours of a day the table shows: every hour the forecast has from two hours before first light
    /// to two hours after the last, the time someone is on the way, in the water or packing up.
    static func hours(of day: ForecastDay, in place: Place) -> [Int] {
        let core = place.hours
        guard let first = day.light.first, let last = day.light.last else { return Array(day.all) }
        let from = core[first].time.addingTimeInterval(-2 * 3_600), to = core[last].time.addingTimeInterval(2 * 3_600)
        return day.all.filter { core[$0].time >= from && core[$0].time <= to }
    }

    static func rows(for place: Place, minScore: Double) -> [Row] {
        let core = place.hours
        let score = Row(label: key("Score")) { i in
            // an hour in the dark (or with the lifts closed) is shown but not scored
            core[i].isDay ? Cell(content: .text(Num.short(core[i].score)), band: Band(score: core[i].score, minScore: minScore), weight: .score(core[i].score))
                : Cell(content: .text("–"), dim: true)
        }
        switch place.kind {
        case .surf(let info):
            let sea = info.hours
            var rows = [
                score,
                Row(label: key("Surf m")) { i in
                    Cell(content: .text(Num.one(sea[i].surf)), tint: wash(light: 0x5FB3A1, dark: 0x5FB3A1, sea[i].surf / 2.5 * 0.8))
                },
                Row(label: key("Sea m")) { i in Cell(content: .text(Num.one(sea[i].height)), dim: true) },
                Row(label: key("Period s")) { i in
                    Cell(content: .text("\(Num.int(sea[i].period))"), tint: wash(light: 0x63A6C8, dark: 0x63A6C8, (sea[i].period - 4) / 10 * 0.8))
                },
                Row(label: key("Swell")) { i in Cell(content: .arrow(sea[i].swellDir)) },
                Row(label: key("Wind kn")) { i in
                    let strength = 0.2 + Double(sea[i].wind) / 25 * 0.6
                    let tint: Color? = switch sea[i].kind {
                    case .offshore, .glassy: wash(light: 0x5FB3A1, dark: 0x5FB3A1, strength)
                    case .cross: wash(light: 0x9BB3B4, dark: 0x9BB3B4, strength)
                    case .onshore: wash(light: 0xD98B73, dark: 0xD98B73, strength)
                    }
                    return Cell(content: .text("\(sea[i].wind)"), tint: tint)
                },
                Row(label: key("Gust kn")) { i in Cell(content: .text("\(sea[i].gust)"), dim: true) },
                Row(label: key("Wind")) { i in Cell(content: .arrow(sea[i].windDir)) },
            ]
            if info.tidal {
                rows.append(Row(label: key("Tide m")) { i in
                    guard let tide = sea[i].tide else { return Cell(content: .none) }
                    let turn = sea[i].rising.map { $0 ? "↑" : "↓" } ?? ""
                    return Cell(content: .text(Num.one(tide) + turn), dim: true)
                })
            }
            rows += [
                Row(label: key("Energy")) { i in
                    Cell(content: .text("\(Num.int(sea[i].energy))"), tint: wash(light: 0x6FBFB4, dark: 0xA6D8D2, sea[i].energy / 40 * 0.7))
                },
                Row(label: key("Sky")) { i in Cell(content: SkyGlyph(weatherCode: sea[i].weather).map { .glyph($0) } ?? .none) },
                Row(label: key("Air °C")) { i in Cell(content: sea[i].air.map { .text(Num.short($0)) } ?? .none, dim: true) },
            ]
            if sea.contains(where: { $0.sea != nil }) {
                rows.append(Row(label: key("Water °C")) { i in
                    Cell(content: sea[i].sea.map { .text("\(Num.int($0))") } ?? .none,
                         tint: sea[i].sea.flatMap { wash(light: 0x63A6C8, dark: 0x63A6C8, ($0 - 8) / 16 * 0.6) })
                })
            }
            return rows
        case .ski(let info):
            let snow = info.hours
            return [
                score,
                Row(label: key("Snow cm")) { i in
                    Cell(content: snow[i].snow >= 0.05 ? .text(Num.one(snow[i].snow)) : .none,
                         tint: wash(light: 0x79A6E3, dark: 0xDCE8FF, snow[i].snow / 3 * 0.8))
                },
                Row(label: key("24 h cm")) { i in
                    Cell(content: snow[i].fresh > 0 ? .text("\(snow[i].fresh)") : .none,
                         tint: wash(light: 0x79A6E3, dark: 0xDCE8FF, Double(snow[i].fresh) / 30 * 0.8))
                },
                Row(label: key("Base cm")) { i in Cell(content: snow[i].depth.map { .text("\($0)") } ?? .none, dim: true) },
                Row(label: key("Sky")) { i in Cell(content: SkyGlyph(ski: snow[i], core: core[i]).map { .glyph($0) } ?? .none) },
                Row(label: key("Temp °C")) { i in
                    Cell(content: .text(Num.minus(snow[i].temp)),
                         tint: snow[i].temp >= 2 ? wash(light: 0xE58872, dark: 0xE58872, 0.15 + snow[i].temp / 12 * 0.5) : nil)
                },
                Row(label: key("Feels")) { i in Cell(content: .text(Num.minus(snow[i].feels)), dim: true) },
                Row(label: key("Wind km/h")) { i in
                    let strength = 0.2 + Double(snow[i].wind) / 50 * 0.55
                    let tint: Color? = switch SkiWindLevel(kmh: snow[i].wind) {
                    case .strong: wash(light: 0xE58872, dark: 0xE58872, strength)
                    case .light: wash(light: 0x79A6E3, dark: 0x79A6E3, strength)
                    case .breezy: wash(light: 0xA1AECB, dark: 0xA1AECB, strength)
                    }
                    return Cell(content: .text("\(snow[i].wind)"), tint: tint)
                },
                Row(label: key("Gusts")) { i in Cell(content: .text("\(snow[i].gust)"), dim: true) },
                Row(label: key("Wind")) { i in Cell(content: .arrow(snow[i].windDir)) },
                Row(label: key("0 °C at m")) { i in
                    Cell(content: snow[i].freezing.map { .text("\(Num.int(Double($0) / 100) * 100)") } ?? .none, dim: true)
                },
            ]
        }
    }
}

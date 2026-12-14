import SwiftUI

/// The notes under the map: what the wind, the swell and the rest are doing in the picked hour.
struct FactsView: View {
    let report: HourReport
    /// Every line these notes can show at the place, with the longest each gets (`HourFacts.room`). With
    /// it the notes keep one height whatever the hour says, so what is below them never moves.
    var room: [FactRoom] = []
    let minScore: Double
    let info: (Guide.Key) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let rows = room.isEmpty ? report.facts.map { FactRoom(label: $0.label, longest: []) } : room
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(report.when)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .contentTransition(.numericText())
                }
                .lineLimit(1)
                InfoButton(key: .wind, about: "wind and swell", action: info)
                Spacer(minLength: 0)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 9) {
                ForEach(rows) { row in
                    // an hour without a reading for this line still shows the line
                    let fact = report.facts.first { $0.label == row.label }
                        ?? Fact(tone: .noScore, label: row.label, text: "No reading for this hour.", note: "")
                    GridRow {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle()
                                .fill(color(fact.tone))
                                .frame(width: 9, height: 9)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            Text(fact.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.ink)
                        }
                        ZStack(alignment: .topLeading) {
                            ForEach(row.longest.indices, id: \.self) { index in       // room for the longest this line gets
                                line(row.longest[index])
                                    .fixedSize(horizontal: false, vertical: true)
                                    .hidden()
                                    .accessibilityHidden(true)
                            }
                            line(fact)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline)
                        .foregroundStyle(palette.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        // exactly as wide as the room given: a line that wraps a hair wider than that must not widen the
        // whole screen by a pixel, which is what moved everything sideways from one day to the next
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    /// The numbers, then the explanation in a quieter voice.
    private func line(_ fact: Fact) -> Text {
        guard !fact.note.isEmpty else { return Text(verbatim: fact.text) }
        return Text("\(Text(verbatim: fact.text)) \(Text(verbatim: fact.note).foregroundStyle(palette.muted))")
    }

    private func color(_ tone: Fact.Tone) -> Color {
        switch tone {
        case .wind(let kind): Signal.wind(kind)
        case .swell: palette.ink
        case .energy: palette.chartBars
        case .water: Signal.water
        case .tide: palette.chartFill
        case .snow: palette.chartBars
        case .sky: Signal.sun
        case .skiWind(let level): Signal.skiWind(level)
        case .cold: Signal.cold
        case .freezing: Signal.freezing
        case .score(let score): palette.fill(Band(score: score, minScore: minScore))
        case .noScore: palette.flatFill
        }
    }
}

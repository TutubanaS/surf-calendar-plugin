import SwiftUI

/// The notes under the map: what the wind, the swell and the rest are doing in the picked hour.
struct FactsView: View {
    let report: HourReport
    let minScore: Double
    let info: (Guide.Key) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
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
                InfoButton(key: .wind, about: "wind and swell", action: info)
                Spacer(minLength: 0)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 9) {
                ForEach(report.facts) { fact in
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
                        line(fact)
                            .font(.subheadline)
                            .foregroundStyle(palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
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

import SwiftUI

/// The notes under the map: what the wind, the swell and the rest are doing in the picked hour.
struct FactsView: View {
    let report: HourReport
    /// Every line these notes can show at the place, with the longest each gets (`HourFacts.room`). With
    /// it the notes keep one height whatever the hour says, so what is below them never moves.
    var room: [FactRoom] = []
    let minScore: Double
    let info: (Guide.Key) -> Void
    /// A tap on the line with the score: how this hour's score came about.
    var explain: (() -> Void)?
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
                }
                .lineLimit(1)
                InfoButton(key: .wind, about: tr("wind and swell"), action: info)
                Spacer(minLength: 0)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 9) {
                ForEach(rows) { row in
                    // an hour without a reading for this line still shows the line
                    let fact = report.facts.first { $0.label == row.label }
                        ?? Fact(tone: .noScore, label: row.label, text: tr("No reading for this hour."), note: "")
                    GridRow {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle()
                                .fill(color(fact))
                                .frame(width: 9, height: 9)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            Text(tr(word: fact.label))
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
                    .modifier(Explains(action: fact.label == "Score" ? explain : nil))
                }
            }
        }
        // exactly as wide as the room given: a line that wraps a hair wider than that must not widen the
        // whole screen by a pixel, which is what moved everything sideways from one day to the next
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    /// The line with the score answers a tap with the sum behind it; the others are left as they are, so a
    /// drag across them still turns the days.
    private struct Explains: ViewModifier {
        let action: (() -> Void)?

        func body(content: Content) -> some View {
            if let action {
                content
                    .contentShape(.rect)
                    .onTapGesture(perform: action)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(tr("Shows how the score comes about"))
            } else {
                content
            }
        }
    }

    /// The numbers, then the explanation in a quieter voice.
    private func line(_ fact: Fact) -> Text {
        guard !fact.note.isEmpty else { return Text(verbatim: fact.text) }
        return Text("\(Text(verbatim: fact.text)) \(Text(verbatim: fact.note).foregroundStyle(palette.muted))")
    }

    /// The dot of a line: what the line means for the day. A score is judged against the calendar's own.
    private func color(_ fact: Fact) -> Color {
        var verdict = fact.verdict
        if case .score(let score) = fact.tone {
            if score >= 8 { return palette.band(.fire) }        // the best there is has the colour kept for the best
            verdict = score >= minScore ? .good : score >= minScore - 2 ? .fair : .bad
        }
        switch verdict {
        case .good: return Signal.good
        case .fair: return Signal.fair
        case .bad: return Signal.bad
        case .plain: return palette.muted.opacity(0.3)
        }
    }
}

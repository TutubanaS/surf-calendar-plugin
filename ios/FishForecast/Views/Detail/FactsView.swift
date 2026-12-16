import SwiftUI

/// The notes of the picked hour: what the wind, the swell and the rest are doing, each in a line that
/// begins with its name. They are shown on the map (`MapCard`), in the room the card has: a line takes the
/// lines its words need and no more, so most hours fit without scrolling.
struct FactsView: View {
    let report: HourReport
    /// Every line these notes can show at the place (`HourFacts.labels`): an hour without a reading for
    /// one of them still shows the line, in its place.
    var labels: [String] = []
    let minScore: Double
    /// A tap on the line with the score: how this hour's score came about.
    var explain: (() -> Void)?
    @Environment(\.palette) private var palette

    var body: some View {
        let rows = labels.isEmpty ? report.facts.map(\.label) : labels
        VStack(alignment: .leading, spacing: 9) {
            ForEach(rows, id: \.self) { label in
                let fact = report.facts.first { $0.label == label }
                    ?? Fact(tone: .noScore, label: label, text: tr("No reading for this hour."), note: "")
                let explains = label == "Score" ? explain : nil
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle()
                        .fill(color(fact))
                        .frame(width: 8, height: 8)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    line(fact)
                        .fixedSize(horizontal: false, vertical: true)
                    if explains != nil {
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")       // this line leads somewhere: to the sum behind the score
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.muted)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("fact-\(label)")
                .modifier(Explains(action: explains))
            }
        }
        .font(.footnote)
        .foregroundStyle(palette.ink)
        // exactly as wide as the room given: a line that wraps a hair wider than that must not widen what holds it
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    /// The line with the score answers a tap with the sum behind it; the others are left to what holds them.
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

    /// The name of the line, the numbers, then the explanation in a quieter voice.
    private func line(_ fact: Fact) -> Text {
        let name = Text(verbatim: tr(word: fact.label)).fontWeight(.semibold)
        guard !fact.note.isEmpty else { return Text("\(name) \(Text(verbatim: fact.text))") }
        return Text("\(name) \(Text(verbatim: fact.text)) \(Text(verbatim: fact.note).foregroundStyle(palette.muted))")
    }

    /// The dot of a line: what the line means for the day. A score is judged against the calendar's own.
    private func color(_ fact: Fact) -> Color {
        Self.color(fact, minScore: minScore, palette: palette)
    }

    static func color(_ fact: Fact, minScore: Double, palette: Palette) -> Color {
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

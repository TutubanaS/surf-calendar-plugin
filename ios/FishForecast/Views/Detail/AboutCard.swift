import SwiftUI

/// The card about a place without a photograph. Where there is one, the same words stand behind that (`PlaceBanner`).
///
/// Nothing in it follows the chosen day, so it is one height on all of them.
struct AboutCard: View, Equatable {
    let place: Place
    let entry: AboutEntry
    /// The facts, once their file has been read.
    let words: AboutWords

    @Environment(\.palette) private var palette

    nonisolated static func == (a: AboutCard, b: AboutCard) -> Bool {
        a.place === b.place && a.entry == b.entry && a.words === b.words
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("About \(place.spokenName.full)"))
                .font(.display(.title3))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("about-title")
            AboutText(place: place, entry: entry, words: words,
                      ink: AboutInk(words: palette.ink, quiet: palette.muted, best: palette.fire, bar: palette.ink.opacity(0.2)))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("about-card")
    }
}

/// The colours of the words about a place: on a card, or on the darkened photograph.
struct AboutInk: Equatable {
    let words: Color
    let quiet: Color
    /// The best months: the colour that is only ever the best.
    let best: Color
    let bar: Color
}

/// What there is to say about a place, whatever the day: two or three facts, its best and its busiest months, the
/// year month by month, and whose the photograph is. A part without data is left out.
struct AboutText: View, Equatable {
    let place: Place
    let entry: AboutEntry
    let words: AboutWords
    let ink: AboutInk

    @Environment(\.dynamicTypeSize) private var textSize

    nonisolated static func == (a: AboutText, b: AboutText) -> Bool {
        a.place === b.place && a.entry == b.entry && a.words === b.words && a.ink == b.ink
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let told = words.facts?.told(in: Lang.code), !told.facts.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(told.facts.indices, id: \.self) { index in
                        fact(told.facts[index], language: told.code)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("about-facts")
            }
            months
            if let year = entry.year, !year.good.isEmpty {
                YearBars(year: year, world: place.world, ink: ink)
            }
            if let photo = entry.photo, let credit = Self.credit(photo) {
                Text(credit)
                    .font(.caption)
                    .foregroundStyle(ink.quiet)
                    .tint(ink.quiet)        // links, but quiet ones: the underline says so
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("photo-credit")
            }
        }
        .foregroundStyle(ink.words)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fact(_ fact: AboutFacts.Fact, language: String) -> some View {
        var text = AttributedString(fact.head)
        text.font = .subheadline.bold()
        if !fact.body.isEmpty { text += AttributedString(" " + fact.body) }
        text.languageIdentifier = language          // hyphens and VoiceOver's voice
        return Text(text)
            .font(.subheadline)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: the months

    /// The best and the busiest months side by side; one under the other where the text is large.
    @ViewBuilder private var months: some View {
        let best = entry.year?.best ?? []
        if !best.isEmpty || !entry.busy.isEmpty {
            let layout = textSize <= .xLarge ? AnyLayout(HStackLayout(alignment: .top, spacing: 18)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            layout {
                if !best.isEmpty {
                    stretch(place.world == .ski ? tr("Best on snow") : tr("Best for surf"), Months.words(best), under: entry.year?.goodInTheBest.flatMap(Self.goodDays), color: ink.best)
                        .accessibilityIdentifier("about-best")
                }
                if !entry.busy.isEmpty {
                    stretch(tr("Busiest"), Months.words(entry.busy), under: place.world == .surf && entry.crowdIsOnTheBeach ? tr("On the beach, that is.") : nil, color: ink.words)
                        .accessibilityIdentifier("about-busy")
                }
            }
        }
    }

    private func stretch(_ title: String, _ months: String, under: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(ink.quiet)
            Text(months)
                .font(.headline)
                .foregroundStyle(color)
            if let under {
                Text(under)
                    .font(.footnote)
                    .foregroundStyle(ink.quiet)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    static func goodDays(_ days: Int) -> String? {
        switch days {
        case ..<1: nil
        case 1: tr("About one good day a month")
        default: tr("About \(days) good days a month")
        }
    }

    // MARK: whose the photograph is

    /// "Photo: Paul van de Velde, CC BY 2.0, cropped": the name leads to the picture, the licence to its text.
    static func credit(_ photo: AboutPhoto) -> AttributedString? {
        let text: String
        switch (photo.by, photo.licence) {
        case let (by?, licence?): text = tr("Photo: \(by), \(licence), cropped")
        case let (one?, nil), let (nil, one?): text = tr("Photo: \(one), cropped")
        case (nil, nil): return nil
        }
        var credit = AttributedString(text)
        func link(_ words: String?, _ address: URL?) {
            guard let words, let address, let range = credit.range(of: words) else { return }
            credit[range].link = address
            credit[range].underlineStyle = .single
        }
        link(photo.by ?? photo.licence, photo.source)
        if photo.by != nil { link(photo.licence, photo.licenceURL) }
        return credit
    }
}

/// The year as twelve bars: how many days of a month have good hours, the best months in the colour of the
/// best, and how warm the water is under each.
private struct YearBars: View {
    let year: AboutYear
    let world: World
    let ink: AboutInk

    private static let height: CGFloat = 84

    var body: some View {
        let most = max(year.good.max() ?? 0, 1)
        let top = year.good.firstIndex(of: most)
        let letters = Months.letters, warmth = year.water.count == 12
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { month in
                    let best = year.best.contains(month + 1), days = year.good[month]
                    VStack(spacing: 3) {
                        if month == top {
                            Text(verbatim: Num.short(days.rounded()))
                                .font(.figure(.footnote))
                                .foregroundStyle(best ? ink.best : ink.quiet)
                                .fixedSize()
                        }
                        UnevenRoundedRectangle(cornerRadii: .init(topLeading: 4, bottomLeading: 1, bottomTrailing: 1, topTrailing: 4), style: .continuous)
                            .fill(best ? ink.best : ink.bar)
                            .frame(height: max(2, Self.height * days / most))
                        Text(verbatim: letters.indices.contains(month) ? letters[month] : "")
                            .font(.caption.weight(best ? .bold : .medium))
                            .foregroundStyle(best ? ink.words : ink.quiet)
                            .padding(.top, 3)
                        if warmth {
                            Text(verbatim: year.water[month].map { "\(Num.short($0.rounded()))°" } ?? " ")
                                .font(.figure(.caption, weight: .regular))
                                .foregroundStyle(ink.quiet)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                }
            }
            // twelve columns in the width of a phone: like the strip of days they do not grow beyond the usual size
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityElement()
            .accessibilityLabel(caption)
            .accessibilityValue(spoken)
            .accessibilityIdentifier("about-year")
            Text(caption)
                .font(.caption)
                .foregroundStyle(ink.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
    }

    private var caption: String {
        let days = year.water.count == 12 ? tr("Days a month with good hours, water in °C, 2023 to 2025.")
            : tr("Days a month with good hours, 2023 to 2025.")
        return world == .ski ? days + " " + tr("Natural snow only, without what the snow cannons add.") : days
    }

    /// Every month with its number, for VoiceOver.
    private var spoken: String {
        let names = Months.names(Months.locale)
        return (0..<12).map { "\(names[$0]) \(Num.short(year.good[$0].rounded()))" }.joined(separator: ", ")
    }
}

/// The facts of a place on their way into its card. Their file is read when the place opens, and the first time
/// it comes over the network: a moment later the reader may be on the map or the charts, under the card, and
/// text coming in above them would move what they look at. The facts wait then, until the card is under the
/// top of what is seen again.
@MainActor
@Observable
final class AboutWords {
    private(set) var facts: AboutFacts?
    @ObservationIgnored private var waiting: AboutFacts?
    /// Where the card begins in the page, and what is seen of the page.
    @ObservationIgnored private var card: CGFloat = .infinity
    @ObservationIgnored private var view: ClosedRange<CGFloat> = 0...0

    func came(_ facts: AboutFacts?) {
        guard let facts, facts != self.facts else { return }
        waiting = facts
        show()
    }

    func card(at y: CGFloat) {
        card = y
        show()
    }

    func seen(_ part: ClosedRange<CGFloat>) {
        view = part
        if waiting != nil { show() }
    }

    private func show() {
        // (a page that was brought to the card stands at its top to within a third of a point, on either side)
        guard let waiting, card >= view.lowerBound - 4 else { return }
        self.waiting = nil
        // eased only where it is seen: under the screen it would cost the place that is sliding in its frames
        let calm = card > view.upperBound || UIAccessibility.isReduceMotionEnabled
        withAnimation(calm ? nil : .easeInOut(duration: 0.25)) { facts = waiting }
    }
}

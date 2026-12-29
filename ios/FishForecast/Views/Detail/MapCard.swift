import SwiftUI

/// The map of a place and, a tap away, the notes of its hour. Closed it is the map: where the wind and the
/// swell come from, and under it one line with the hour it is about and that hour's score. A tap on the map
/// or on that line brings the notes up over the map, inside the card: what each thing is doing in that hour,
/// in words. A second tap takes them away. Moving the map, pinching it and tapping it twice are the map's
/// own (`MapGround`) and bring up nothing; the line under the map always does.
///
/// The card is one height whether the notes are up or not, whatever the hour, the day and the language, so
/// the forecast under it never moves. Notes too long for it scroll inside it.
struct MapCard: View {
    let place: Place
    /// The hour the screen is on.
    let hour: Int
    /// The hour under a finger held on a chart, while it moves: the map follows it at once.
    let marker: HourMarker
    /// Whether the map itself is made yet (see `PlaceDetail`).
    var live = true
    let minScore: Double
    /// Whether the notes are up over the map.
    @Binding var open: Bool
    var suit: (([String: Double]) -> String?)?
    let info: (Guide.Key) -> Void
    /// What plays the sum behind an hour's score; nil for an hour that has none to tell.
    let explain: (Int) -> (() -> Void)?
    /// A sideways stroke on the line under the map turns the days, as it does on the cards above. On the map
    /// itself it moves the map.
    let swipe: DaySwipe

    /// How the map stands, for the arrows on it and the buttons in its corner.
    @State private var stage = MapStage()
    /// Whether the notes have come all the way up: what runs on the map stands still from then on.
    @State private var hushed = false
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var footHeight: CGFloat = 44

    var body: some View {
        // read here: an hour that passes under a finger on a chart draws this card again, and not the screen
        let hour = marker.live ?? self.hour
        VStack(spacing: 0) {
            WindMap(place: place, hour: hour, live: live, stage: stage, hushed: hushed) { toggle() }
                .accessibilityHidden(open)
            foot(hour)
                .contentShape(.rect)
                .onTapGesture { toggle() }
                .gesture(swipe)
        }
        .overlay {
            if open {
                notes(hour)
                    .contentShape(.rect)
                    .onTapGesture { toggle() }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: open) {
            if open {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
            }
            hushed = open
        }
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wind-map")
    }

    private func toggle() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.32)) { open.toggle() }
    }

    // MARK: closed

    /// The line under the map: what the notes are called, the hour the map is about, its score, and the way up.
    private func foot(_ hour: Int) -> some View {
        let core = place.hours[hour]
        return HStack(spacing: 8) {
            // with the text turned up the name gives way: the hour and its score are what changes
            if textSize <= .large {
                Text(HourFacts.title(place.world))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
            }
            Text(HourFacts.when(place, hour: hour))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(palette.muted)
            Spacer(minLength: 8)
            score(core)
            Image(systemName: "chevron.up")
                .font(.footnote.weight(.bold))
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: footHeight)
        .background(palette.surface)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("map-notes")
        .accessibilityHint(tr("Shows what this hour is like, in words"))
        .accessibilityAction { toggle() }
        .accessibilityHidden(open)
    }

    /// The hour's score in the colour of its band; an hour in the dark, or with the lifts closed, has none.
    @ViewBuilder
    private func score(_ core: HourCore) -> some View {
        if core.isDay {
            ScoreText(score: core.score, minScore: minScore, style: .subheadline)
                .accessibilityLabel(tr("score \(Num.short(core.score))"))
        } else {
            Text(verbatim: "–")
                .font(.figure(.subheadline, weight: .regular))
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
        }
    }

    // MARK: open

    /// The notes over the map, which shows through as a blur. They are for the hour the map is on, and
    /// change with it.
    private func notes(_ hour: Int) -> some View {
        let report = HourFacts.report(place, hour: hour, suit: suit)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(report.title)
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                InfoButton(key: .wind, about: tr("wind and swell"), action: info)
                Spacer(minLength: 8)
                // with the text turned up there is room for the time alone; the day is the one on the strip of days
                Text(textSize <= .large ? HourFacts.when(place, hour: hour) : place.clock.hhmm(place.hours[hour].time))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .layoutPriority(1)
                Button {
                    toggle()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(palette.muted)
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .padding(.trailing, 16)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Back to the map"))
            }
            .padding(.leading, 16)
            .frame(height: max(44, footHeight))
            ScrollView {
                FactsView(report: report, labels: HourFacts.labels(place), minScore: minScore, explain: explain(hour))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            // the map stays there, blurred and under a wash of the card's own colour: enough of it to see that
            // the notes lie on it, little enough to read them
            Rectangle().fill(.thinMaterial)
            palette.surface.opacity(0.4)
        }
    }
}

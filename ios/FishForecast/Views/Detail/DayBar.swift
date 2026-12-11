import SwiftUI

/// The days of the forecast as one glass strip under the title: each with its best score.
/// It stays at the top while the forecast scrolls beneath it.
struct DayBar: View {
    let place: Place
    let minScore: Double
    let now: Date
    let selected: Int
    /// The day the table or the charts are showing first, when that is another day.
    let inView: Int?
    let pick: (ForecastDay) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(place.days) { day in
                        chip(day)
                            .id(day.id)
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 5)
            }
            .scrollIndicators(.hidden)
            .mask {     // days fade out at the ends of the strip instead of being cut by it
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07),
                                       .init(color: .black, location: 0.93), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { centre(selected, proxy) }
            .onChange(of: inView) {
                if let inView { centre(inView, proxy) }
            }
        }
        .clipShape(.capsule)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    private func centre(_ day: Int, _ proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(day, anchor: .center)
        } else {
            withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(day, anchor: .center) }
        }
    }

    private func chip(_ day: ForecastDay) -> some View {
        let clock = place.clock, hours = place.hours
        let first = hours[day.all.lowerBound].time
        let today = clock.dayNumber(now)
        let isToday = day.id == today
        let best = hours[place.bestHour(of: day)].score
        let on = day.id == selected
        let gone = hours[day.all.upperBound - 1].time < now && !isToday
        return Button {
            pick(day)
        } label: {
            VStack(spacing: 1) {
                Text(isToday ? "Today" : clock.dayLabel(first))
                    .font(.caption2.weight(isToday || on ? .bold : .medium))
                    .foregroundStyle(on ? palette.ground : isToday ? palette.ink : palette.muted)
                Text(verbatim: Num.short(best))
                    .font(.figure(.callout))
                    .foregroundStyle(on ? palette.ground : palette.band(Band(score: best, minScore: minScore)))
            }
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 46)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background {
                if on {
                    Capsule().fill(palette.ink)
                } else if day.id == inView {
                    Capsule().strokeBorder(palette.muted.opacity(0.6), lineWidth: 1)
                }
            }
            .opacity(gone && !on ? 0.62 : 1)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(clock.dayName(first, now: now)), best score \(Num.short(best)) out of 10")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

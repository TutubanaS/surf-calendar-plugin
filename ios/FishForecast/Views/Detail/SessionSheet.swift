import SwiftUI

/// How a session really was: which hour the reader was out, a score of their own from 0 to 10 in halves,
/// and a line about it if they like. The forecast's score for that hour stands beside theirs, because the
/// two are kept together. The same sheet changes a session already kept: its hour then stays what it was,
/// since the forecast's number belongs to that hour.
struct SessionSheet: View {
    private let place: Place?
    private let editing: Session?
    private let minScore: Double
    private let done: ((Session) -> Void)?

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    /// The hour of a new session, as an index into the place's hours.
    @State private var hour: Int?
    @State private var mine: Double
    /// Whether the reader has given a score yet. Until they have there is none to save: a number put there
    /// for them would be the app's opinion, and next to the forecast's own it would pull theirs towards it.
    @State private var scored: Bool
    @State private var note: String
    @FocusState private var writing: Bool

    /// A new session at a place. `hour` is the one it opens on (`SessionLog.startHour`).
    init(place: Place, hour: Int?, minScore: Double, done: @escaping (Session) -> Void) {
        self.place = place
        editing = nil
        self.minScore = minScore
        self.done = done
        _hour = State(initialValue: hour)
        _mine = State(initialValue: 5)
        _scored = State(initialValue: false)
        _note = State(initialValue: "")
    }

    /// A session to change.
    init(changing session: Session, minScore: Double) {
        place = nil
        editing = session
        self.minScore = minScore
        done = nil
        _hour = State(initialValue: nil)
        _mine = State(initialValue: session.mine)
        _scored = State(initialValue: true)
        _note = State(initialValue: session.note)
    }

    /// The forecast's score for the hour in hand.
    private var forecast: Double? {
        if let editing { return editing.forecast }
        guard let place, let hour, place.hours.indices.contains(hour) else { return nil }
        return place.hours[hour].score
    }

    private var ready: Bool { scored && (editing != nil || hour != nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    head
                    if let place, editing == nil { when(place) }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("How was it?"))
                            .font(.headline)
                            .foregroundStyle(palette.ink)
                            .accessibilityAddTraits(.isHeader)
                        score
                        TextField(tr("A line about it, if you like"), text: $note)
                            .textInputAutocapitalization(.sentences)
                            .submitLabel(.done)
                            .focused($writing)
                            .onSubmit { writing = false }
                            .foregroundStyle(palette.ink)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 50)
                            .background(palette.surface, in: .rect(cornerRadius: 18, style: .continuous))
                    }
                    if let editing {
                        Button(role: .destructive) {
                            store.unlog(editing.id)
                            dismiss()
                        } label: {
                            Label(tr("Remove this session"), systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .tint(.red)      // the sheet's own tint would paint it like any other button
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(palette.ground.ignoresSafeArea())
            // no title in the bar: between "Cancel" and "Save" there is no room for one in the longer languages
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) { save() }
                        .disabled(!ready)
                }
            }
        }
        .tint(palette.tint)
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: mine)
        .sensoryFeedback(.selection, trigger: hour)
    }

    // MARK: where and when

    private var head: some View {
        let name = editing?.name ?? place?.name ?? ""
        let clock = editing?.clock ?? place?.clock ?? .device
        let time = editing?.hour ?? hour.flatMap { index in place.flatMap { $0.hours.indices.contains(index) ? $0.hours[index].time : nil } }
        return VStack(alignment: .leading, spacing: 6) {
            Text(name)
                .font(.display(.title2))
                .foregroundStyle(palette.ink)
            if let time {
                let day = clock.dayName(time, now: store.now)
                Text(tr("\(day) at \(clock.hhmm(time))"))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
        }
    }

    /// The day in the short form a row of days has room for.
    private func name(of day: ForecastDay, at place: Place) -> String {
        let clock = place.clock, today = clock.dayNumber(store.now)
        if day.id == today { return tr("Today") }
        if day.id == today - 1 { return tr("Yesterday") }
        return clock.dayLabel(place.hours[day.all.lowerBound].time)
    }

    /// The scored hours that have begun, a day at a time: the days in a row, and under it the hours of the
    /// chosen day, each with the score the forecast gave it.
    private func when(_ place: Place) -> some View {
        let days = SessionLog.hours(place, now: store.now)
        let chosen = days.first { one in hour.map(one.hours.contains) ?? false } ?? days.last
        return VStack(alignment: .leading, spacing: 10) {
            Text(tr("When were you out?"))
                .font(.headline)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            if days.count > 1 {
                Picker(tr("Day"), selection: Binding(get: { chosen?.day.id ?? 0 }, set: { id in
                    guard let picked = days.first(where: { $0.day.id == id }) else { return }
                    // the same hour of the day where the other day has it, else its last
                    let wanted = hour.map { place.hours[$0].localHour }
                    hour = picked.hours.first { place.hours[$0].localHour == wanted } ?? picked.hours.last
                })) {
                    ForEach(days, id: \.day.id) { one in
                        Text(name(of: one.day, at: place)).tag(one.day.id)
                    }
                }
                .pickerStyle(.segmented)
            }
            if let chosen {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(chosen.hours, id: \.self) { index in
                                chip(index, at: place).id(index)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, 22, for: .scrollContent)
                    .padding(.horizontal, -22)       // the row runs to the edges of the sheet; its first hour starts at the margin
                    .onAppear { if let hour { proxy.scrollTo(hour, anchor: .center) } }
                    .onChange(of: hour) {
                        guard let hour else { return }
                        withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(hour, anchor: .center) }
                    }
                }
            }
        }
    }

    private func chip(_ index: Int, at place: Place) -> some View {
        let core = place.hours[index], on = index == hour
        let time = place.clock.hhmm(core.time), said = Num.one(core.score)
        return Button {
            hour = index
        } label: {
            VStack(spacing: 3) {
                Text(verbatim: time)
                    .font(.figure(.subheadline, weight: .semibold))
                    .foregroundStyle(palette.ink)
                Text(verbatim: said)
                    .font(.figure(.footnote, weight: .score(core.score)))
                    .foregroundStyle(palette.band(Band(score: core.score, minScore: minScore)))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: 60, height: 54)
            .background(on ? palette.tint.opacity(0.16) : palette.surface, in: .rect(cornerRadius: 14, style: .continuous))
            .overlay {
                if on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.tint, lineWidth: 2) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("\(time), the forecast said \(said)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: the score

    /// The reader's score: the number in its colour and weight with a word for it, a step to either side,
    /// the slider, and under them what the forecast said.
    private var score: some View {
        let band = Band(score: mine, minScore: minScore)
        return VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                step(-0.5, symbol: "minus", says: tr("Half a point less"))
                VStack(spacing: 2) {
                    Text(verbatim: scored ? Num.one(mine) : "–")
                        .font(.figure(.largeTitle, weight: scored ? .score(mine) : .regular))
                        .foregroundStyle(scored ? palette.band(band) : palette.muted)
                        .contentTransition(.numericText(value: mine))
                    Text(scored ? SessionLog.word(mine) : tr("Slide to give it a score"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(scored ? palette.ink : palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                step(0.5, symbol: "plus", says: tr("Half a point more"))
            }
            Slider(value: Binding(get: { mine }, set: { set($0) }), in: 0...10, step: 0.5)
                .tint(scored ? palette.band(band) : palette.muted)
                .accessibilityLabel(tr("Your score"))
                .accessibilityValue(scored ? tr("\(Num.short(mine)) out of 10") : tr("No score"))
                .accessibilityIdentifier("session-score")
            if let forecast {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("The forecast said"))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                    Spacer(minLength: 8)
                    ScoreText(score: forecast, minScore: minScore, style: .title3)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("The forecast said \(Num.short(forecast))"))
            }
        }
        .padding(16)
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .animation(.snappy(duration: 0.25), value: mine)
        .animation(.snappy(duration: 0.25), value: scored)
    }

    private func step(_ by: Double, symbol: String, says: String) -> some View {
        Button {
            set(mine + by)
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(palette.ink)
                .frame(width: 46, height: 46)
                .background(palette.ink.opacity(0.08), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
    }

    private func set(_ value: Double) {
        mine = SessionLog.halves(value)
        scored = true
    }

    private func save() {
        if var session = editing {
            session.mine = SessionLog.halves(mine)
            session.note = SessionLog.line(note)
            store.change(session)
        } else if let place, let hour, place.hours.indices.contains(hour) {
            let session = SessionLog.session(at: place, hour: hour, mine: mine, note: note, now: Date())
            store.log(session)
            done?(session)
        }
        dismiss()
    }
}

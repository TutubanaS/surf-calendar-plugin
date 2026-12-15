import SwiftUI

/// "Were you out here?" at the foot of a place. The scores are proven for a handful of days at a handful
/// of beaches; how a session really was is what proves the rest. So the card asks for that: a session goes
/// into the reader's log beside the score the forecast gave its hour (`SessionSheet`), the card shows what
/// was logged for the day on screen, and a session that lies far from the forecast can be sent on at once.
/// The older question, whether something the app shows is off, stays as the quiet second way. Nothing
/// leaves the phone unless the reader sends it.
struct FeedbackCard: View {
    let place: Place
    let data: Dataset
    let day: ForecastDay
    let hour: Int

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @State private var logging = false
    @State private var changing: Session?
    /// The session saved from this card a moment ago: the card says so.
    @State private var saved: Session?
    @State private var asking = false
    /// What waits to be sent: the session just saved, when it lies far from the forecast, or what the
    /// reader said is off.
    @State private var outgoing: Report?
    @State private var sent = false

    private var reasons: [String] {
        place.world == .ski
            ? [key("The snow"), key("The weather or the wind"), key("The score"), key("The camera"), key("Something else")]
            : [key("The wave size"), key("The wind"), key("The score"), key("The camera"), key("Something else")]
    }

    var body: some View {
        let now = store.now
        let open = SessionLog.hours(place, now: now)
        // a day none of whose scored hours has begun: tomorrow, or today before first light
        let ahead = !open.contains { $0.day.id == day.id }
        let head = words(ahead: ahead, now: now)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(head.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                if let more = head.more {
                    Text(more)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if let outgoing, !sent {
                ReportLinks(report: outgoing) { sent = true }
            }

            ForEach(store.sessions(at: place, on: day)) { session in
                logged(session)
            }

            if !open.isEmpty {
                Button {
                    logging = true
                } label: {
                    Label(ahead ? tr("Log an earlier session") : tr("Log a session"), systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
            }

            Button {
                asking = true
            } label: {
                Label(tr("Something is off"), systemImage: "exclamationmark.bubble")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .frame(minHeight: 32)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .sheet(isPresented: $logging) {
            SessionSheet(place: place, hour: SessionLog.startHour(place, map: hour, now: now), minScore: data.minScore) { session in
                saved = session
                sent = false
                outgoing = report(of: session)
            }
            .environment(\.palette, palette)
            .textSizeTheAppIsMadeFor()
        }
        .sheet(item: $changing) { session in
            SessionSheet(changing: session, minScore: data.minScore)
                .environment(\.palette, palette)
                .textSizeTheAppIsMadeFor()
        }
        .confirmationDialog(tr("What is off?"), isPresented: $asking, titleVisibility: .visible) {
            ForEach(reasons, id: \.self) { reason in
                Button(tr(word: reason)) {
                    saved = nil
                    sent = false
                    outgoing = report(reason)
                }
            }
        }
        .onChange(of: place.id) { forget() }
        .onChange(of: day.id) { forget() }
        .onChange(of: store.sessions) { follow() }
        .sensoryFeedback(trigger: saved) { _, kept in kept == nil ? nil : .success }
    }

    /// What the card says at its head, by where the reader is with it.
    private func words(ahead: Bool, now: Date) -> (title: String, more: String?) {
        if sent { return (tr("Thanks. Finish what opened and send it: that is how it reaches us."), nil) }
        if let saved {
            let gap = Num.short(abs(saved.forecast - saved.mine))
            return (tr("It is in your log. Thanks."),
                    outgoing == nil ? tr("Your sessions are under My gear, each beside what the forecast said.")
                        : tr("You and the forecast are \(gap) points apart here. That is just what tunes the scores: send it on GitHub or by mail."))
        }
        if outgoing != nil { return (tr("Thanks. Tell us on GitHub or by mail:"), nil) }
        if ahead {
            let name = place.clock.dayName(place.hours[day.all.lowerBound].time, now: now)
            return (tr("\(name) is still ahead."), tr("Come back after your session and say how it was."))
        }
        return (tr("Were you out here?"), tr("Say how it really was. It is kept on this phone, beside the score the forecast gave that hour."))
    }

    /// A session logged for the day on screen. A tap opens it for changing.
    private func logged(_ session: Session) -> some View {
        let mine = Num.short(session.mine), forecast = Num.short(session.forecast), time = place.clock.hhmm(session.hour)
        return Button {
            changing = session
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(palette.tint)
                Text(tr("You logged \(mine) for \(time). The forecast said \(forecast)."))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "pencil")
                    .foregroundStyle(palette.muted)
            }
            .font(.subheadline)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Opens it for changing"))
    }

    private func forget() {
        saved = nil
        outgoing = nil
        sent = false
    }

    /// The report of one session, when its two scores lie far enough apart to be worth one.
    private func report(of session: Session) -> Report? {
        abs(session.forecast - session.mine) >= SessionLog.apart ? SessionLog.report(session) : nil
    }

    /// The session the card speaks of was changed or taken out of the log: what it says, and what waits to
    /// be sent, is about the session as it is now.
    private func follow() {
        guard let spoken = saved else { return }
        guard let kept = store.sessions.first(where: { $0.id == spoken.id }) else { return forget() }
        guard kept != spoken else { return }
        saved = kept
        if !sent { outgoing = report(of: kept) }
    }

    /// A new issue on the repository, with what the app showed written out.
    private func report(_ reason: String) -> Report {
        let core = place.hours[hour], clock = place.clock
        var lines = [
            "What is off: \(reason.lowercased())",
            "",
            "Place: \(place.name) (`\(place.id)`), \(place.countryName)",
            "Hour: \(clock.dateLabel(core.time)) \(clock.hhmm(core.time)) local, score \(Num.short(core.score))/10",
            "Shown: \(SessionLog.shown(place, hour: hour))",
        ]
        if let camera = place.webcam ?? place.cam { lines.append("Camera: \(camera.absoluteString)") }
        lines += ["Forecast of: \(Overview.stamp(data.generated))", "", "What I saw instead:", ""]
        return Report(title: "\(place.name): \(reason.lowercased()) looks off", body: lines.joined(separator: "\n"))
    }
}

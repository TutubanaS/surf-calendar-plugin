import SwiftUI

/// What the reader owns on one side: boards and wetsuits, or skis and snowboards. Each is one of the kinds
/// `docs/design/gear.js` ranks, under a name of the reader's own. "What to take" then says which of theirs to
/// take, and the list of places marks a day that suits one of them.
///
/// The tab of its own also keeps the reader's sessions (`Session`): how each really was beside the score the
/// forecast gave its hour, what that adds up to, and the way to send them to the makers.
struct InventoryView: View {
    /// One side when it is opened from that side's "what to take", both in the tab of its own.
    let worlds: [World]
    /// Whether it is a sheet with a way out, or a tab.
    var closable = true

    init(world: World) { worlds = [world] }

    init(worlds: [World], closable: Bool) {
        self.worlds = worlds
        self.closable = closable
    }

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var changing: Session?
    /// Whether the two ways to send the sessions are out, and whether one of them was taken.
    @State private var sending = false
    @State private var sent = false

    /// A group of one side: where a new thing goes.
    private struct Slot: Hashable {
        let world: World
        let group: String
    }

    var body: some View {
        let slots = worlds.flatMap { world in Inventory.groups(world).map { Slot(world: world, group: $0) } }
        NavigationStack {
            List {
                ForEach(slots, id: \.self) { slot in
                    let mine = store.owned(slot.world, group: slot.group)
                    Section {
                        ForEach(mine) { thing in
                            NavigationLink(value: thing) {      // a tap changes its name or its kind
                                row(thing)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { store.disown(mine[index].id) }
                        }
                        NavigationLink(value: slot) {
                            let one = Inventory.one(slot.group)
                            Label(tr("Add \(one)"), systemImage: "plus")
                                .foregroundStyle(palette.tint)
                        }
                    } header: {
                        Text(Inventory.title(slot.group))
                    } footer: {
                        if slot == slots.last {
                            Text(tr("Kept on this phone. A day that suits one of yours is marked in the lists, and \u{201C}What to take\u{201D} names it."))
                        }
                    }
                    .listRowBackground(palette.surface)
                }
                if !closable { sessions }
            }
            .scrollContentBackground(.hidden)
            .background(palette.ground.ignoresSafeArea())
            .sheet(item: $changing) { session in
                SessionSheet(changing: session, minScore: store.dataset(session.world)?.minScore ?? 5)
                    .environment(\.palette, Palette.of(session.world))
                    .textSizeTheAppIsMadeFor()
            }
            .onChange(of: store.sessions) {
                // the links were made for the sessions as they were
                sending = false
                sent = false
            }
            .navigationTitle(tr("My gear"))
            .navigationBarTitleDisplayMode(closable ? .inline : .large)
            .navigationDestination(for: Slot.self) { slot in
                AddGearView(world: slot.world, group: slot.group)
            }
            .navigationDestination(for: OwnedGear.self) { thing in
                AddGearView(world: thing.world, group: thing.group, editing: thing)
            }
            .toolbar {
                if closable {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Done")) { dismiss() }
                    }
                }
            }
        }
        .tint(palette.tint)
    }

    private func row(_ thing: OwnedGear) -> some View {
        let kind = store.gear?.kinds(thing.world, group: thing.group).first { $0.name == thing.kind }
        return HStack(spacing: 12) {
            if let kind {
                GearArtView(art: kind.art)
                    .foregroundStyle(palette.ink)
                    .frame(width: 30, height: 46)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(thing.name == thing.kind ? tr(word: thing.kind) : thing.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text(tr(word: thing.kind))
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                if Inventory.rides(thing.world).contains(thing.group) {
                    Text(next(thing))
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    // MARK: sessions

    /// The reader's sessions, the newest first, under one line a side on how the forecast did against them.
    private var sessions: some View {
        let all = SessionLog.newestFirst(store.sessions.filter { worlds.contains($0.world) })
        return Section {
            if all.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Been out? Say how it really was."))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    Text(tr("Tap \u{201C}Log a session\u{201D} at the foot of a place\u{2019}s screen. Your score is kept here beside the forecast\u{2019}s, and shows how well it reads your water or your mountain."))
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
                .padding(.vertical, 2)
            } else {
                ForEach(worlds, id: \.self) { world in
                    if let sum = SessionLog.summary(all.filter { $0.world == world }) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            side(world)
                                .foregroundStyle(palette.tint)
                            Text(sum)
                                .font(.display(.subheadline))
                                .foregroundStyle(palette.ink)
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
                ForEach(all) { session in
                    Button {
                        changing = session
                    } label: {
                        row(session)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(tr("Opens it for changing"))
                    .contextMenu {
                        Button(tr("Remove this session"), systemImage: "trash", role: .destructive) { store.unlog(session.id) }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { store.unlog(all[index].id) }
                }
                Button {
                    withAnimation { sending = true }
                } label: {
                    Label(tr("Send my sessions"), systemImage: "paperplane")
                        .foregroundStyle(palette.tint)
                }
                if sending {
                    let post = SessionLog.report(all: all)
                    VStack(alignment: .leading, spacing: 10) {
                        Group {
                            if sent {
                                Text(tr("Thanks. Finish what opened and send it: that is how it reaches us."))
                            } else if post.sent < all.count {
                                Text(tr("The newest \(post.sent) fit in one message. They go as a table: the forecast\u{2019}s score, yours, and the numbers the app showed."))
                            } else {
                                Text(tr("They go as a table: the forecast\u{2019}s score, yours, and the numbers the app showed."))
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        if !sent {
                            ReportLinks(report: post.report) { withAnimation { sent = true } }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text(tr("Sessions"))
        } footer: {
            if !all.isEmpty {
                Text(tr("Kept on this phone. They go nowhere unless you send them, and sent they help tune the scores."))
            }
        }
        .listRowBackground(palette.surface)
    }

    /// The mark of a side, in the room a piece of gear's drawing takes in the rows above.
    private func side(_ world: World) -> some View {
        Image(systemName: world == .ski ? "mountain.2.fill" : "water.waves")
            .font(.subheadline)
            .frame(width: 30)
            .accessibilityLabel(world == .ski ? tr("Ski") : tr("Surf"))
    }

    /// A session: where and when, the reader's line about it, and the two scores side by side.
    private func row(_ session: Session) -> some View {
        let minScore = store.dataset(session.world)?.minScore ?? 5, clock = session.clock
        let day = clock.dayName(session.hour, now: store.now)
        return HStack(spacing: 12) {
            side(session.world)
                .foregroundStyle(palette.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text(tr("\(day) at \(clock.hhmm(session.hour))"))
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                if !session.note.isEmpty {
                    Text(session.note)
                        .font(.footnote)
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            // each number in the colours of its own side, whichever side the tab is wearing
            HStack(alignment: .top, spacing: 14) {
                figure(tr("forecast"), session.forecast, minScore)
                figure(tr("you"), session.mine, minScore)
            }
            .environment(\.palette, Palette.of(session.world))
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ label: String, _ score: Double, _ minScore: Double) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(palette.muted)
                .lineLimit(1)
            ScoreText(score: score, minScore: minScore, style: .title3)
        }
        .fixedSize()
        .frame(minWidth: 40)        // a heavy 8.5 is wider than a light 3.5: the columns stay under one another
    }

    /// The next day worth going that suits it, at one of the reader's own places.
    private func next(_ thing: OwnedGear) -> String {
        if store.mine(thing.world).isEmpty { return thing.world == .ski ? tr("Star a resort to see when it suits.") : tr("Star a spot to see when it suits.") }
        guard let found = store.nextDay(for: thing) else { return thing.world == .ski ? tr("No day for it at your resorts in this forecast.") : tr("No day for it at your spots in this forecast.") }
        let first = found.place.hours[found.day.all.lowerBound].time
        let day = tr(word: found.place.clock.dayName(first, now: store.now, lower: true))
        return found.ideal ? tr("Next day made for it: \(day) at \(found.place.name)") : tr("It would do \(day) at \(found.place.name)")
    }
}

/// Picks a kind from the ones the rules know, and gives it a name: for something new, or to change
/// something already in the list (its kind is what the ranking goes by, so a wrong one must be easy to put right).
private struct AddGearView: View {
    let world: World
    let group: String
    let editing: OwnedGear?

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var kind: String?
    @State private var name: String

    init(world: World, group: String, editing: OwnedGear? = nil) {
        self.world = world
        self.group = group
        self.editing = editing
        _kind = State(initialValue: editing?.kind)
        _name = State(initialValue: editing.map { $0.name == $0.kind ? "" : $0.name } ?? "")
    }

    var body: some View {
        let kinds = store.gear?.kinds(world, group: group) ?? []
        let one = Inventory.one(group)
        List {
            Section {
                TextField(kind.map { tr(word: $0) } ?? tr("Twin fish 5'8"), text: $name)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
            } header: {
                Text(tr("What do you call it?"))
            } footer: {
                Text(tr("Your own name for it, if it has one. Then say which kind it is."))
            }
            .listRowBackground(palette.surface)

            Section {
                ForEach(kinds) { item in
                    Button {
                        kind = item.name
                    } label: {
                        HStack(spacing: 12) {
                            GearArtView(art: item.art)
                                .foregroundStyle(palette.ink)
                                .frame(width: 30, height: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr(word: item.name))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                Text(tr(lines: item.text))
                                    .font(.footnote)
                                    .foregroundStyle(palette.muted)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: kind == item.name ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(kind == item.name ? palette.tint : palette.muted)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == item.name ? .isSelected : [])
                }
            } header: {
                Text(tr("Which kind is it?"))
            } footer: {
                if kinds.isEmpty { Text(tr("The list of kinds has not been read yet. Try again in a moment.")) }
            }
            .listRowBackground(palette.surface)

            if let editing {
                Section {
                    Button(tr("Remove it from my gear"), role: .destructive) {
                        store.disown(editing.id)
                        dismiss()
                    }
                }
                .listRowBackground(palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.ground.ignoresSafeArea())
        .navigationTitle(editing == nil ? tr("Add \(one)") : tr("Change it"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(editing == nil ? tr("Add") : tr("Save")) {
                    guard let kind else { return }
                    let own = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if var thing = editing {
                        thing.kind = kind
                        thing.name = own.isEmpty ? kind : own
                        store.change(thing)
                    } else {
                        store.own(OwnedGear(world: world, group: group, kind: kind, name: own.isEmpty ? kind : own))
                    }
                    dismiss()
                }
                .disabled(kind == nil)
            }
        }
    }
}

import SwiftUI

/// What the reader owns on one side: boards and wetsuits, or skis and snowboards. Each is one of the kinds
/// `docs/design/gear.js` ranks, under a name of the reader's own. "What to take" then says which of theirs to
/// take, and the list of places marks a day that suits one of them.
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
                            Label("Add \(Inventory.one(slot.group))", systemImage: "plus")
                                .foregroundStyle(palette.tint)
                        }
                    } header: {
                        Text(Inventory.title(slot.group))
                    } footer: {
                        if slot == slots.last {
                            Text("Kept on this phone. A day that suits one of yours is marked in the lists, and \u{201C}What to take\u{201D} names it.")
                        }
                    }
                    .listRowBackground(palette.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.ground.ignoresSafeArea())
            .navigationTitle("My gear")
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
                        Button("Done") { dismiss() }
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
                Text(thing.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text(thing.kind)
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

    /// The next day worth going that suits it, at one of the reader's own places.
    private func next(_ thing: OwnedGear) -> String {
        if store.mine(thing.world).isEmpty { return "Star a \(thing.world.one) to see when it suits." }
        guard let found = store.nextDay(for: thing) else { return "No day for it at your \(thing.world.many) in this forecast." }
        let first = found.place.hours[found.day.all.lowerBound].time
        let day = found.place.clock.dayName(first, now: store.now, lower: true)
        return found.ideal ? "Next day made for it: \(day) at \(found.place.name)" : "It would do \(day) at \(found.place.name)"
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
        List {
            Section {
                TextField(kind ?? "Twin fish 5'8", text: $name)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
            } header: {
                Text("What do you call it?")
            } footer: {
                Text("Your own name for it, if it has one. Then say which kind it is.")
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
                                Text(item.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                Text(item.text)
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
                Text("Which kind is it?")
            } footer: {
                if kinds.isEmpty { Text("The list of kinds has not been read yet. Try again in a moment.") }
            }
            .listRowBackground(palette.surface)

            if let editing {
                Section {
                    Button("Remove it from my gear", role: .destructive) {
                        store.disown(editing.id)
                        dismiss()
                    }
                }
                .listRowBackground(palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.ground.ignoresSafeArea())
        .navigationTitle(editing == nil ? "Add \(Inventory.one(group))" : "Change it")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(editing == nil ? "Add" : "Save") {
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

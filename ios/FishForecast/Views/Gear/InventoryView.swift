import SwiftUI

/// What the reader owns on one side: boards and wetsuits, or skis and snowboards. Each is one of the kinds
/// `docs/design/gear.js` ranks, under a name of the reader's own. "What to take" then says which of theirs to
/// take, and the list of places marks a day that suits one of them.
struct InventoryView: View {
    let world: World

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Inventory.groups(world), id: \.self) { group in
                    let mine = store.owned(world, group: group)
                    Section {
                        ForEach(mine) { thing in
                            row(thing)
                        }
                        .onDelete { offsets in
                            for index in offsets { store.disown(mine[index].id) }
                        }
                        NavigationLink(value: group) {
                            Label("Add \(Inventory.one(group))", systemImage: "plus")
                                .foregroundStyle(palette.tint)
                        }
                    } header: {
                        Text(Inventory.title(group))
                    } footer: {
                        if group == Inventory.groups(world).last {
                            Text("Kept on this phone. A day that suits one of yours is marked in the lists, and \u{201C}What to take\u{201D} names it.")
                        }
                    }
                    .listRowBackground(palette.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.ground.ignoresSafeArea())
            .navigationTitle("My gear")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { group in
                AddGearView(world: world, group: group)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(palette.tint)
    }

    private func row(_ thing: OwnedGear) -> some View {
        let kind = store.gear?.kinds(world, group: thing.group).first { $0.name == thing.kind }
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
                if thing.name != thing.kind {
                    Text(thing.kind)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
                if Inventory.rides(world).contains(thing.group) {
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
        if store.mine(world).isEmpty { return "Star a \(world.one) to see when it suits." }
        guard let found = store.nextDay(for: thing) else { return "No day for it at your \(world.many) in this forecast." }
        let first = found.place.hours[found.day.all.lowerBound].time
        let day = found.place.clock.dayName(first, now: store.now, lower: true)
        return found.ideal ? "Next day made for it: \(day) at \(found.place.name)" : "It would do \(day) at \(found.place.name)"
    }
}

/// Picks a kind from the ones the rules know, and gives it a name.
private struct AddGearView: View {
    let world: World
    let group: String

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var kind: String?
    @State private var name = ""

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
        }
        .scrollContentBackground(.hidden)
        .background(palette.ground.ignoresSafeArea())
        .navigationTitle("Add \(Inventory.one(group))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    guard let kind else { return }
                    let own = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.own(OwnedGear(world: world, group: group, kind: kind, name: own.isEmpty ? kind : own))
                    dismiss()
                }
                .disabled(kind == nil)
            }
        }
    }
}

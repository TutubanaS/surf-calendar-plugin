import SwiftUI

/// "What to take" in full: pick a group (board, wetsuit, wax… or skis, snowboard, goggles, layers) and read
/// it from best to worst, each item with what it is called today, why, and how well it fits. The ranking is
/// the page's own, run by `GearEngine`.
struct GearSection: View {
    let world: World
    let say: DaySay
    let engine: GearEngine
    /// Opens the reader's own gear, where there is a way to.
    var edit: (() -> Void)?
    /// The reader's own gear is over this.
    var covered = false
    /// Brings the stage into view, after a row far down the ranking was put on it.
    var toStage: (() -> Void)?

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var group: String?
    /// The stage beside the ranking: its web view, the row that is on it (the day's pick until another is
    /// chosen) and which of its two days is shown (the row's own until the reader switches).
    @State private var runner = StageRunner()
    @State private var onStage: String?
    @State private var onDay: Bool?

    var body: some View {
        let tiles = engine.tiles(world, say.gear)
        let chosen = tiles.first { $0.group == group } ?? tiles.first
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                // on a day the forecast says is not worth it, the advice is for the stubborn
                Text(say.gearPoor ? tr("If you go anyway") : tr(word: engine.title(world)))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(tr("For \(say.gearWhen), from best to worst."))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            if tiles.count > 1 {
                Picker(tr("Group"), selection: Binding(get: { chosen?.group ?? "" }, set: { group = $0 })) {
                    ForEach(tiles) { tile in
                        Text(tr(word: tile.group)).tag(tile.group)
                    }
                }
                .pickerStyle(.segmented)
            }
            if let chosen {
                if let ranking = engine.ranking(world, group: chosen.group, say.gear), !ranking.rows.isEmpty {
                    if !ranking.facts.isEmpty {
                        Text(tr(lines: ranking.facts))
                            .font(.footnote)
                            .foregroundStyle(palette.muted)
                    }
                    // the rows that can be shown on the stage, with what the scripts say of each on this day
                    let stages = runner.absent ? [] : ranking.rows.compactMap { engine.stage(world, group: chosen.group, name: $0.name, say.gear) }
                    let current = stages.first { $0.name == onStage } ?? stages.first
                    if let current {
                        GearStageCard(world: world, rows: ranking.rows.filter { row in stages.contains { $0.name == row.name } }, stages: stages,
                                      current: current, day: onDay ?? StageShow.opensOnDay(current, pick: stages[0].name),
                                      runner: runner, covered: covered, choose: { show($0) }, setDay: { onDay = $0 })
                            .id("stage")
                            .transition(.opacity)
                    }
                    let mine = Inventory.groups(world).contains(chosen.group) ? Inventory.fits(store.owned(world, group: chosen.group), in: ranking) : []
                    if Inventory.groups(world).contains(chosen.group) {
                        own(mine, group: chosen.group)
                    }
                    ForEach(Array(ranking.rows.enumerated()), id: \.element.id) { place, row in
                        let card = GearCard(place: place + 1, of: ranking.rows.count, grade: row.grade, name: row.name, text: row.text,
                                            art: row.art, score: row.score, picked: row.on, out: row.off,
                                            yours: mine.filter { $0.gear.kind == row.name }.map(\.gear.name),
                                            staged: stages.contains { $0.name == row.name } ? row.name == current?.name : nil)
                        if stages.contains(where: { $0.name == row.name }) {
                            Button {
                                show(row.name)
                                toStage?()
                            } label: { card }
                                .buttonStyle(.plain)
                                .accessibilityHint(tr("Shows it in the picture"))
                        } else {
                            card
                        }
                    }
                } else {
                    GearCard(place: 1, of: 1, grade: chosen.label, name: chosen.name, text: chosen.text, art: chosen.art,
                             score: nil, picked: true, out: false)
                }
            }
        }
        .padding(.horizontal, 16)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28), value: runner.absent)
        .onChange(of: chosen?.group) {        // another group has its own pick on its stage
            onStage = nil
            onDay = nil
        }
        .onDisappear { runner.end() }
    }

    /// Puts a row of the ranking on the stage, on the day that row opens on.
    private func show(_ name: String) {
        guard name != onStage else { return }
        onStage = name
        onDay = nil
    }

    private func ask(_ group: String) -> String {
        switch group {
        case "Board": return tr("Tell the app which boards you own")
        case "Wetsuit": return tr("Tell the app which wetsuits you own")
        case "Skis": return tr("Tell the app which skis you own")
        case "Snowboard": return tr("Tell the app which snowboards you own")
        default:
            let things = tr(word: Inventory.title(group).lowercased())
            return tr("Tell the app which \(things) you own")
        }
    }

    private func take(_ good: [OwnFit]) -> String {
        let first = good[0].gear.name
        guard good.count > 1 else { return good[0].ideal ? tr("Take your \(first).") : tr("Your \(first) would do.") }
        let others = good.dropFirst().map(\.gear.name).joined(separator: tr(" and your "))
        return good[0].ideal ? tr("Take your \(first). So would your \(others).") : tr("Your \(first) would do. So would your \(others).")
    }

    /// Which of the reader's own to take from this group, or the way to tell the app what they own.
    @ViewBuilder
    private func own(_ mine: [OwnFit], group: String) -> some View {
        let good = mine.filter(\.good)
        let words = mine.isEmpty ? ask(group)
            : good.isEmpty ? tr("Nothing of yours suits this day.")
            : take(good)
        Button {
            edit?()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: mine.isEmpty ? "plus.circle.fill" : good.isEmpty ? "xmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(good.isEmpty && !mine.isEmpty ? palette.muted : palette.tint)
                Text(words)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if edit != nil {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.muted)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(palette.surface, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(edit == nil)
        .accessibilityHint(edit == nil ? "" : tr("Opens your own gear"))
    }
}

/// The way in to "What to take": one row under the camera that names the day's picks and opens the
/// whole ranking on a screen of its own.
struct GearButton: View, Equatable {
    let world: World
    let say: DaySay
    let engine: GearEngine
    /// What the reader owns on this side: a pick that one of theirs covers is named as theirs.
    var owned: [OwnedGear] = []
    let open: () -> Void

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .body) private var shortCard: CGFloat = 92

    nonisolated static func == (a: GearButton, b: GearButton) -> Bool {
        a.world == b.world && a.say.gear == b.say.gear && a.say.gearPoor == b.say.gearPoor && a.engine === b.engine && a.owned == b.owned
    }

    /// The pick of a group, or the reader's own thing of that group when one of theirs suits the day.
    private func name(_ tile: GearTile) -> String {
        let mine = owned.filter { $0.group == tile.group }
        guard !mine.isEmpty, !say.gearPoor,
              let fit = Inventory.fits(mine, in: engine.ranking(world, group: tile.group, say.gear)).first, fit.good else { return tr(word: tile.name) }
        return tr("your \(fit.gear.name)")
    }

    var body: some View {
        let tiles = engine.tiles(world, say.gear)
        if !tiles.isEmpty {
            Button(action: open) {
                HStack(spacing: 14) {
                    Image(systemName: world == .ski ? "skis.fill" : "surfboard.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .frame(width: 44, height: 44)
                        .background(palette.ink.opacity(0.08), in: .circle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr("Show what to take"))
                            .font(.headline)
                            .foregroundStyle(palette.ink)
                        Text(tiles.prefix(3).map(name).joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.muted)
                }
                .padding(.horizontal, 16)
                .frame(height: shortCard)       // the height of the camera's card without a picture
                .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
                .contentShape(.rect(cornerRadius: 26, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Opens the suggested gear, ranked"))
        }
    }
}

/// "What to take" on its own screen.
struct GearSheet: View {
    let place: Place
    let say: DaySay
    let engine: GearEngine

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var showsOwn = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    GearSection(world: place.world, say: say, engine: engine, edit: { showsOwn = true }, covered: showsOwn) {
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("stage", anchor: UnitPoint(x: 0.5, y: 0.015)) }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .sheet(isPresented: $showsOwn) {
                InventoryView(world: place.world).environment(\.palette, palette).textSizeTheAppIsMadeFor()
            }
            .background(palette.ground.ignoresSafeArea())
            .navigationTitle(place.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("My gear"), systemImage: place.world == .ski ? "skis.fill" : "surfboard.fill") { showsOwn = true }
                }
            }
        }
        .tint(palette.tint)
        .presentationDragIndicator(.visible)
    }
}

/// One item of a group on a day: what it is called today, its drawing, why, and how well it fits.
private struct GearCard: View {
    let place: Int
    let of: Int
    let grade: String
    let name: String
    let text: String
    let art: GearArt
    let score: Double?
    let picked: Bool
    let out: Bool
    /// The reader's own things of this kind, by their names.
    var yours: [String] = []
    /// Whether it is the one on the stage; nothing for a row that has no stage.
    var staged: Bool?
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            GearArtView(art: art)
                .foregroundStyle(out ? palette.muted : palette.ink)
                .frame(width: 44, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(tr(word: grade))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(picked ? palette.tint : palette.muted)
                    Spacer(minLength: 4)
                    if let staged {
                        Image(systemName: staged ? "eye.fill" : "eye")
                            .font(.caption)
                            .foregroundStyle(staged ? palette.tint : palette.muted)
                            .contentTransition(.symbolEffect(.replace))
                            .accessibilityHidden(true)
                    }
                    if of > 1 {
                        Text(verbatim: "\(place)/\(of)")
                            .font(.figure(.caption, weight: .medium))
                            .foregroundStyle(palette.muted)
                            .accessibilityLabel(tr("Number \(place) of \(of)"))
                    }
                }
                Text(tr(word: name))
                    .font(.headline)
                    .foregroundStyle(out ? palette.muted : palette.ink)
                if !yours.isEmpty {
                    Label(tr("Yours: \(yours.joined(separator: ", "))"), systemImage: "person.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(out ? palette.muted : palette.tint)
                }
                Text(tr(lines: text))
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                if let score {
                    FitBar(score: score, lit: !out)
                        .accessibilityLabel(tr("Fits the day \(Int((score * 100).rounded())) percent"))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            if picked {
                RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(palette.tint.opacity(0.55), lineWidth: 1.5)
            }
        }
        .opacity(out ? 0.72 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// How well an item fits the day, as a bar.
struct FitBar: View {
    let score: Double
    let lit: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.ink.opacity(0.1))
                Capsule().fill(lit ? palette.tint : palette.muted).frame(width: max(4, box.size.width * min(1, max(0, score))))
            }
        }
        .frame(height: 5)
    }
}

/// The little drawing of an item: a board seen from above with its own length, width and tail, a pair of
/// skis by their width, or a symbol. The shapes are `outline()` of `docs/design/gear-view.js`.
struct GearArtView: View {
    let art: GearArt
    /// In a rack: so many points to a unit of the drawing whatever the room, and standing on the foot of
    /// it, so that the things side by side have their true lengths. Otherwise the drawing fills its room.
    var rack: Double?

    var body: some View {
        if let board = art.board {
            BoardShape(length: board.length, width: board.width, tail: board.tail, blunt: false, lines: .stringer, rack: rack)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        } else if let snowboard = art.snowboard {
            let shape: (Double, Double, String) = snowboard == "powder" ? (0.86, 1, "swallow")
                : snowboard == "directional" ? (0.86, 0.9, "squash") : (0.82, 0.9, "round")
            BoardShape(length: shape.0, width: shape.1, tail: shape.2, blunt: true, lines: .bindings, rack: rack)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        } else if let skis = art.skis {
            SkisShape(width: skis, rack: rack)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        } else if rack != nil {
            // a sign of its own, standing where the others stand
            Image(systemName: Self.symbols[art.icon ?? ""] ?? "face.smiling")
                .font(.title2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2)
        } else {
            Image(systemName: Self.symbols[art.icon ?? ""] ?? "face.smiling")
                .font(.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static let symbols = [
        "suit": "figure.open.water.swim", "shorts": "beach.umbrella.fill", "wax": "seal.fill", "leash": "lasso",
        "sun": "sun.max.fill", "ear": "ear", "smile": "face.smiling", "none": "nosign",
        "goggles": "sunglasses.fill", "jacket": "jacket.fill",
    ]
}

/// A board from above in a 48 by 48 drawing, scaled to the space it gets.
private struct BoardShape: Shape {
    enum Lines { case stringer, bindings }

    let length: Double
    let width: Double
    let tail: String
    /// A snowboard's round nose instead of a surfboard's point.
    let blunt: Bool
    let lines: Lines
    var rack: Double?

    func path(in rect: CGRect) -> Path {
        let L = 16 + 28 * length, hw = 3 + 7.5 * width, t = 24 - L / 2, b = 24 + L / 2
        func half(_ side: Double) -> Path {            // one side of the outline; the other is its mirror image
            func p(_ dx: Double, _ y: Double) -> CGPoint { CGPoint(x: 24 + side * dx, y: y) }
            var path = Path()
            path.move(to: p(0, t))
            if blunt {
                path.addCurve(to: p(hw, t + L * 0.3), control1: p(hw * 0.9, t), control2: p(hw, t + L * 0.12))
                path.addLine(to: p(hw * 0.92, t + L * 0.62))
            } else {
                path.addCurve(to: p(hw * 0.96, t + L * 0.62), control1: p(hw * 0.75, t + L * 0.14), control2: p(hw, t + L * 0.34))
            }
            switch tail {
            case "pin":
                path.addCurve(to: p(0, b), control1: p(hw * 0.8, t + L * 0.86), control2: p(hw * 0.25, b - 1))
            case "swallow":
                path.addCurve(to: p(hw * 0.6, b), control1: p(hw * 0.9, t + L * 0.84), control2: p(hw * 0.7, b - 1))
                path.addLine(to: p(0, b - L * 0.1))
            case "squash":
                path.addCurve(to: p(hw * 0.55, b), control1: p(hw * 0.92, t + L * 0.84), control2: p(hw * 0.75, b - 1))
                path.addLine(to: p(0, b))
            default:
                path.addCurve(to: p(0, b), control1: p(hw * 0.92, t + L * 0.86), control2: p(hw * 0.7, b))
            }
            return path
        }
        var path = half(1)
        path.addPath(half(-1))
        switch lines {
        case .stringer:
            path.move(to: CGPoint(x: 24, y: (26 - 14 * length).rounded()))
            path.addLine(to: CGPoint(x: 24, y: (22 + 14 * length).rounded()))
        case .bindings:
            for y in [19.0, 29.0] {
                path.move(to: CGPoint(x: 18, y: y))
                path.addLine(to: CGPoint(x: 30, y: y))
            }
        }
        if let rack { return path.standing(on: b, scale: rack, in: rect) }
        return path.fitted(from: CGSize(width: 48, height: 48), into: rect)
    }
}

/// A pair of skis from above, as wide as the item says.
private struct SkisShape: Shape {
    let width: Double
    var rack: Double?

    func path(in rect: CGRect) -> Path {
        let w = 3 + 4.5 * width
        var path = Path()
        for x in [23 - w, 25.0] {
            path.move(to: CGPoint(x: x, y: 42))
            path.addLine(to: CGPoint(x: x, y: 9))
            path.addArc(center: CGPoint(x: x + w / 2, y: 9), radius: w / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: x + w, y: 42))
            path.closeSubpath()
        }
        for x in [22 - w, 24.0] {
            path.move(to: CGPoint(x: x, y: 26))
            path.addLine(to: CGPoint(x: x + w + 2, y: 26))
        }
        if let rack { return path.standing(on: 42, scale: rack, in: rect) }
        return path.fitted(from: CGSize(width: 48, height: 48), into: rect)
    }
}

private extension Path {
    /// A drawing made on the 48-unit canvas at a scale of its own, its foot (`on`, in units) on the foot of the room.
    func standing(on foot: Double, scale: Double, in rect: CGRect) -> Path {
        applying(CGAffineTransform(translationX: rect.midX, y: rect.maxY - 1)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -24, y: -foot))
    }

    /// Scales a drawing made on a square canvas into a rectangle, keeping its proportions and its centre.
    func fitted(from canvas: CGSize, into rect: CGRect) -> Path {
        let scale = min(rect.width / canvas.width, rect.height / canvas.height) * 1.25      // the drawings leave a wide margin
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -canvas.width / 2, y: -canvas.height / 2)
        return applying(transform)
    }
}

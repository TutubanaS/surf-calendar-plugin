import SwiftUI

/// "What to take": for every group (board, wetsuit, wax… or skis, snowboard, goggles, layers) the day's
/// pick, and beside it, a swipe away each, the rest of the group from best to worst with what is wrong
/// with it today. The ranking is the page's own, run by `GearEngine`.
struct GearSection: View, Equatable {
    let world: World
    let say: DaySay
    let engine: GearEngine

    @Environment(\.palette) private var palette

    nonisolated static func == (a: GearSection, b: GearSection) -> Bool {
        a.world == b.world && a.say.gear == b.say.gear && a.say.gearWhen == b.say.gearWhen && a.say.gearPoor == b.say.gearPoor
            && a.engine === b.engine
    }

    var body: some View {
        let tiles = engine.tiles(world, say.gear)
        if !tiles.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    // on a day the forecast says is not worth it, the advice is for the stubborn
                    Text(say.gearPoor ? "If you go anyway" : engine.title(world))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("For \(say.gearWhen). Swipe a row for the next best.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                .padding(.horizontal, 16)

                ForEach(tiles) { tile in
                    GearRow(tile: tile, ranking: engine.ranking(world, group: tile.group, say.gear))
                }
            }
        }
    }
}

/// One group: its pick first, then the others in order, side by side.
private struct GearRow: View {
    let tile: GearTile
    let ranking: GearRanking?
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tile.group)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    if let ranking, !ranking.rows.isEmpty {
                        ForEach(Array(ranking.rows.enumerated()), id: \.element.id) { place, row in
                            GearCard(place: place + 1, of: ranking.rows.count, grade: row.grade, name: row.name, text: row.text,
                                     art: row.art, score: row.score, picked: row.on, out: row.off)
                        }
                    } else {
                        GearCard(place: 1, of: 1, grade: tile.label, name: tile.name, text: tile.text, art: tile.art,
                                 score: nil, picked: true, out: false)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tile.group)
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
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            GearArtView(art: art)
                .foregroundStyle(out ? palette.muted : palette.ink)
                .frame(width: 44, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(grade)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(picked ? palette.tint : palette.muted)
                    Spacer(minLength: 4)
                    if of > 1 {
                        Text(verbatim: "\(place)/\(of)")
                            .font(.figure(.caption, weight: .medium))
                            .foregroundStyle(palette.muted)
                            .accessibilityLabel("Number \(place) of \(of)")
                    }
                }
                Text(name)
                    .font(.headline)
                    .foregroundStyle(out ? palette.muted : palette.ink)
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if let score {
                    FitBar(score: score, lit: !out)
                        .accessibilityLabel("Fits the day \(Int((score * 100).rounded())) percent")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .containerRelativeFrame(.horizontal) { width, _ in of > 1 ? width * 0.82 : width }
        .frame(minHeight: 108, alignment: .top)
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
private struct FitBar: View {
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

    var body: some View {
        if let board = art.board {
            BoardShape(length: board.length, width: board.width, tail: board.tail, blunt: false, lines: .stringer)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        } else if let snowboard = art.snowboard {
            let shape: (Double, Double, String) = snowboard == "powder" ? (0.86, 1, "swallow")
                : snowboard == "directional" ? (0.86, 0.9, "squash") : (0.82, 0.9, "round")
            BoardShape(length: shape.0, width: shape.1, tail: shape.2, blunt: true, lines: .bindings)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        } else if let skis = art.skis {
            SkisShape(width: skis)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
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
        return path.fitted(from: CGSize(width: 48, height: 48), into: rect)
    }
}

/// A pair of skis from above, as wide as the item says.
private struct SkisShape: Shape {
    let width: Double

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
        return path.fitted(from: CGSize(width: 48, height: 48), into: rect)
    }
}

private extension Path {
    /// Scales a drawing made on a square canvas into a rectangle, keeping its proportions and its centre.
    func fitted(from canvas: CGSize, into rect: CGRect) -> Path {
        let scale = min(rect.width / canvas.width, rect.height / canvas.height) * 1.25      // the drawings leave a wide margin
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -canvas.width / 2, y: -canvas.height / 2)
        return applying(transform)
    }
}

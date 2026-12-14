import MapKit
import SwiftUI

/// The map of a place with where the wind and the swell come from. Each arrow starts where its
/// wind or swell comes from and points at the place, with its numbers beside its tail.
struct WindMap: View {
    let place: Place
    let hour: Int
    /// Whether the map itself is on screen yet. Making one takes the main thread a few tenths of a second,
    /// and it sits below the first screenful: a place opens without it, and it is made a moment later.
    var live = true
    @Environment(\.palette) private var palette

    var body: some View {
        if let latitude = place.latitude, let longitude = place.longitude {
            let center = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            // about what the page shows: 17 km across for a beach, half that for a resort
            let across: CLLocationDistance = place.world == .ski ? 9_000 : 17_000
            Group {
                if live {
                    Map(initialPosition: .region(MKCoordinateRegion(center: center, latitudinalMeters: across * 0.66, longitudinalMeters: across)),
                        interactionModes: [])
                        .mapStyle(.standard(elevation: place.world == .ski ? .realistic : .flat, pointsOfInterest: .excludingAll))
                        .mapControlVisibility(.hidden)
                        .allowsHitTesting(false)
                } else {
                    palette.surface        // the map's place until the map is made
                }
            }
                .overlay { ArrowOverlay(arrows: arrows, palette: palette) }
                .overlay(alignment: .topLeading) { north }
                .frame(height: 260)
                .clipShape(.rect(cornerRadius: 26, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var north: some View {
        VStack(spacing: 1) {
            Image(systemName: "arrowtriangle.up.fill").font(.system(size: 7))
            Text(verbatim: "N").font(.caption2.weight(.bold))
        }
        .foregroundStyle(palette.ink)
        .padding(10)
        .accessibilityHidden(true)
    }

    /// The arrows of the picked hour, the swell first.
    private var arrows: [MapArrow] {
        switch place.kind {
        case .surf(let info):
            let h = info.hours[hour]
            var out = [MapArrow(id: "swell", bearing: h.swellDir, reach: 0.4, color: palette.ink, dashed: false,
                                label: "Swell", value: "\(Num.one(h.height)) m, \(Num.int(h.period)) s", word: "", visible: true)]
            out.append(MapArrow(id: "wind", bearing: h.windDir, reach: 0.29, color: Signal.wind(h.kind), dashed: true,
                                label: "Wind", value: "\(h.wind) kn", word: h.kind.word, visible: h.wind >= 1))
            return out
        case .ski(let info):
            let h = info.hours[hour], level = SkiWindLevel(kmh: h.wind)
            return [MapArrow(id: "wind", bearing: h.windDir, reach: 0.34, color: Signal.skiWind(level), dashed: true,
                             label: "Wind", value: "\(h.wind) km/h", word: level.rawValue, visible: true)]
        }
    }

    private var spoken: String {
        let parts = arrows.filter(\.visible).map { "\($0.label) \($0.value) \($0.word) from the \(Geo.compass($0.bearing))" }
        return "Map of \(place.name). " + parts.joined(separator: ". ")
    }
}

struct MapArrow: Identifiable, Equatable {
    let id: String
    /// Where it comes from.
    let bearing: Double
    /// Length of the arrow as a share of the map's shorter side.
    let reach: Double
    let color: Color
    let dashed: Bool
    let label: String
    let value: String
    let word: String
    let visible: Bool
}

private struct ArrowOverlay: View {
    let arrows: [MapArrow]
    let palette: Palette
    @State private var tagSizes: [String: CGSize] = [:]
    /// The angles as drawn: they keep counting past 360 so an arrow turns the short way round.
    @State private var turned: [String: Double] = [:]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let aim = MapLayout.place(arrows, sizes: tagSizes, in: size).bearings
            let first = arrows.first.map { turned[$0.id] ?? aim[$0.id] ?? $0.bearing } ?? 0
            let second = arrows.dropFirst().first.map { turned[$0.id] ?? aim[$0.id] ?? $0.bearing } ?? 0
            // one drawing for the arrows and their labels: while an arrow turns, its label rides on its tail
            ArrowScene(first: first, second: second, arrows: arrows, sizes: tagSizes, size: size, pin: palette.fireFill, tag: tag) { id, measured in
                tagSizes[id] = measured
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .onChange(of: aim, initial: true) { _, bearings in
                let start = turned.isEmpty
                var next = turned
                for (id, bearing) in bearings {
                    let before = next[id] ?? bearing
                    next[id] = before + ((bearing - before + 540).truncatingRemainder(dividingBy: 360) - 180)
                }
                if start { turned = next } else { withAnimation(.spring(duration: 0.55, bounce: 0.1)) { turned = next } }
            }
        }
    }

    private func tag(_ arrow: MapArrow) -> some View {
        HStack(spacing: 5) {
            Circle().fill(arrow.color).frame(width: 8, height: 8)
            Text(arrow.label).foregroundStyle(palette.muted)
            Text(arrow.value).fontWeight(.bold).foregroundStyle(palette.ink)
            if !arrow.word.isEmpty {
                Text(arrow.word).fontWeight(.bold).foregroundStyle(arrow.color)
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(palette.surface.opacity(0.96), in: .capsule)
        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
    }
}

/// The arrows at the angles they are drawn at this instant, each with its label where that angle puts it.
/// The angles are what animates, so the labels follow the arrows round instead of sliding straight across.
private struct ArrowScene<Tag: View>: View, @preconcurrency Animatable {
    var first: Double
    var second: Double
    let arrows: [MapArrow]
    let sizes: [String: CGSize]
    let size: CGSize
    let pin: Color
    let tag: (MapArrow) -> Tag
    let measured: (String, CGSize) -> Void

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(first, second) }
        set { first = newValue.first; second = newValue.second }
    }

    var body: some View {
        let short = min(size.width, size.height)
        var drawn: [String: Double] = [:]
        if let a = arrows.first { drawn[a.id] = first }
        if let b = arrows.dropFirst().first { drawn[b.id] = second }
        let layout = MapLayout.place(arrows, sizes: sizes, in: size, drawn: drawn)
        return ZStack(alignment: .topLeading) {
            ForEach(arrows) { arrow in
                ArrowArm(length: arrow.reach * short, head: arrow.dashed ? 11 : 14)
                    .stroke(arrow.color, style: StrokeStyle(lineWidth: arrow.dashed ? 3 : 4, lineCap: .butt, dash: arrow.dashed ? [7, 4] : []))
                    .overlay {
                        ArrowHead(size: arrow.dashed ? 11 : 14).fill(arrow.color)
                    }
                    .rotationEffect(.degrees(drawn[arrow.id] ?? arrow.bearing))
                    .opacity(arrow.visible ? 1 : 0)
            }
            Circle()
                .fill(pin)
                .stroke(.white, lineWidth: 3)
                .frame(width: 16, height: 16)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .position(x: size.width / 2, y: size.height / 2)
            ForEach(arrows) { arrow in
                tag(arrow)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { measured(arrow.id, $0) }
                    .offset(layout.origins[arrow.id] ?? .zero)
                    .opacity(arrow.visible && sizes[arrow.id] != nil ? 1 : 0)
            }
        }
    }
}

/// The shaft of an arrow, drawn from its tail above the centre down towards the centre.
private struct ArrowArm: Shape {
    let length: CGFloat
    let head: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - length))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY - 17 - head * 0.6))
        return path
    }
}

/// The arrowhead, stopping short of the pin.
private struct ArrowHead: Shape {
    let size: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - 17))
        path.addLine(to: CGPoint(x: rect.midX - size * 0.62, y: rect.midY - 17 - size))
        path.addLine(to: CGPoint(x: rect.midX + size * 0.62, y: rect.midY - 17 - size))
        path.closeSubpath()
        return path
    }
}

/// Where the arrows point and where their labels go: `updateMap()` of the page.
enum MapLayout {
    struct Result: Equatable {
        var bearings: [String: Double] = [:]
        var origins: [String: CGSize] = [:]
    }

    /// `drawn` gives the angles the arrows are at right now, while they turn towards their bearings.
    static func place(_ arrows: [MapArrow], sizes: [String: CGSize], in size: CGSize, drawn: [String: Double]? = nil) -> Result {
        var result = Result()
        let shown = arrows.filter(\.visible)
        let width = size.width, height = size.height, short = min(width, height)
        var bearings = Dictionary(uniqueKeysWithValues: arrows.map { ($0.id, $0.bearing) })
        var fan = false
        var sides: [String: Double] = [:]

        // two arrows from nearly the same direction would hide each other: fan them a few degrees apart
        if shown.count == 2 {
            let a = shown[0], b = shown[1]
            let gap = (b.bearing - a.bearing + 540).truncatingRemainder(dividingBy: 360) - 180
            if abs(gap) < 18 {
                let push = (18 - abs(gap)) / 2 * (gap < 0 ? -1 : 1)
                bearings[a.id] = a.bearing - push
                bearings[b.id] = b.bearing + push
            }
            fan = abs(gap) < 60                         // close together: their labels go on the outer sides
            sides[a.id] = gap >= 0 ? -1 : 1
            sides[b.id] = gap >= 0 ? 1 : -1
        }
        result.bearings = bearings

        var frames: [(id: String, rect: CGRect)] = []
        for arrow in shown {
            guard let tag = sizes[arrow.id], let bearing = drawn?[arrow.id] ?? bearings[arrow.id] else { continue }
            let t = bearing * .pi / 180, sinT = sin(t), cosT = cos(t)
            let w = tag.width, h = tag.height
            let full = arrow.reach * short
            let reach = (w / 2) * abs(sinT) + (h / 2) * abs(cosT)       // how far the upright label sticks out along the arrow
            let room = min(abs(sinT) > 0.01 ? (width / 2 - w / 2 - 6) / abs(sinT) : .infinity,
                           abs(cosT) > 0.01 ? (height / 2 - h / 2 - 6) / abs(cosT) : .infinity)
            var cx: Double, cy: Double
            if room - 8 - reach >= full {                                // room past the tail: the label continues the arrow
                cx = (full + 8 + reach) * sinT
                cy = -(full + 8 + reach) * cosT
            } else {                                                     // no room: keep the arrow long, put the label beside its tail
                let side = fan ? (sides[arrow.id] ?? 1) : (sinT < 0 ? 1 : -1)
                let nx = side * cosT, ny = side * sinT
                let off = (w / 2) * abs(nx) + (h / 2) * abs(ny) + 9
                cx = full * sinT + nx * off
                cy = -full * cosT + ny * off
            }
            frames.append((arrow.id, CGRect(x: width / 2 + cx - w / 2, y: height / 2 + cy - h / 2, width: w, height: h)))
        }

        if frames.count == 2 {                                           // the two labels touch: slide them apart the short way
            let a = frames[0].rect, b = frames[1].rect
            let overlapX = min(a.maxX, b.maxX) - max(a.minX, b.minX), overlapY = min(a.maxY, b.maxY) - max(a.minY, b.minY)
            if overlapX > -4 && overlapY > -4 {
                if overlapY <= overlapX {
                    let k = (overlapY + 4) / 2 * (a.minY <= b.minY ? -1 : 1)
                    frames[0].rect.origin.y += k
                    frames[1].rect.origin.y -= k
                } else {
                    let k = (overlapX + 4) / 2 * (a.minX <= b.minX ? -1 : 1)
                    frames[0].rect.origin.x += k
                    frames[1].rect.origin.x -= k
                }
            }
        }
        for frame in frames {
            let x = max(6, min(frame.rect.minX, width - frame.rect.width - 6))
            let y = max(6, min(frame.rect.minY, height - frame.rect.height - 6))
            result.origins[frame.id] = CGSize(width: x, height: y)
        }
        return result
    }
}

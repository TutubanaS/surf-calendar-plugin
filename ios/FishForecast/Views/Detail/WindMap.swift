import MapKit
import SwiftUI

/// The map of a place with where the wind and the swell come from. Each arrow starts where its
/// wind or swell comes from and points at the place, with its numbers beside its tail. On a surf spot
/// streaks run over the water along the paths the hour's swell takes to the shore (`SeaDrawing`). The map can be moved and pinched inside
/// the field around the place (`MapGround` says whose a stroke is), and shown as a map or from a satellite.
struct WindMap: View {
    let place: Place
    let hour: Int
    /// Whether the map itself is on screen yet. Making one takes the main thread a few tenths of a second,
    /// and it sits below the first screenful: a place opens without it, and it is made a moment later.
    var live = true
    let stage: MapStage
    /// Whether the notes lie over it, all the way up: the map is a blur behind them, and nothing on it moves.
    var hushed = false
    /// A single tap on the map itself.
    let tap: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ForecastStore.self) private var store
    @AppStorage private var look: MapLook

    static let height: CGFloat = 260

    init(place: Place, hour: Int, live: Bool = true, stage: MapStage, hushed: Bool = false, tap: @escaping () -> Void) {
        self.place = place
        self.hour = hour
        self.live = live
        self.stage = stage
        self.hushed = hushed
        self.tap = tap
        _look = AppStorage(wrappedValue: .map, MapLook.key(place.world))
    }

    var body: some View {
        let arrows = MapArrow.list(place, hour: hour, ink: look == .satellite ? MapArrow.navy : palette.ink)
        let sea = place.surf.map { $0.hours[hour] }
        var swell = sea.flatMap { SeaSwell(direction: $0.swellDir, period: $0.period, height: $0.height) }
        var high = sea.map { ($0.height * 5 + 0.5).rounded(.down) / 5 } ?? 0
        #if DEBUG || TRACE
        // `-swell 300,9,1.3` puts one swell on the wave map at every hour (from 300 degrees, 9 s, 1.3 m), for
        // screenshots and for counting, like the page's `#swell=`
        if sea != nil, let asked = UserDefaults.standard.string(forKey: "swell")?.split(separator: ",").compactMap({ Double($0) }), asked.count == 3 {
            swell = SeaSwell(direction: asked[0], period: asked[1], height: asked[2])
            high = asked[2]
        }
        #endif
        // the map is the same picture for every hour: only what lies on it is made again when the hour changes
        return MapPicture(place: place, live: live, look: look, dark: scheme == .dark, swell: swell, high: high,
                   still: reduceMotion, hushed: hushed, stage: stage, engine: store.sea, tap: tap)
            .equatable()
            .overlay { ArrowOverlay(arrows: arrows, palette: palette, stage: stage, casing: look == .satellite ? .white : palette.surface).allowsHitTesting(false) }
            .overlay(alignment: .topLeading) { north.allowsHitTesting(false) }
            .frame(height: Self.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MapArrow.spoken(arrows, at: place))
            .accessibilityIdentifier("map-picture")
            .accessibilityValue(look == .satellite ? tr("Satellite") : tr("Map"))
            .accessibilityAdjustableAction { direction in
                stage.zoom(by: direction == .increment ? 1 : -1)
            }
            .overlay(alignment: .topTrailing) { MapControls(place: place, stage: stage, look: $look) }
            .overlay(alignment: .top) { MapHint(stage: stage) }
            #if DEBUG || TRACE
            .overlay(alignment: .bottomLeading) { MapState(stage: stage) }
            #endif
    }

    private var north: some View {
        VStack(spacing: 1) {
            Image(systemName: "arrowtriangle.up.fill").font(.system(size: 7))
            Text(verbatim: "N").font(.caption2.weight(.bold))
        }
        .foregroundStyle(look == .satellite ? .white : palette.ink)
        .shadow(color: look == .satellite ? .black.opacity(0.9) : .clear, radius: 1.5)
        .padding(10)
        .accessibilityHidden(true)
    }
}

/// The map's two buttons, in its upper corner: what it is made of, and, once it was moved or pinched, the
/// way back to how it started. Glass, like the system's own buttons on a map.
private struct MapControls: View {
    let place: Place
    let stage: MapStage
    @Binding var look: MapLook
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The corner they take, for the labels to keep clear of.
    static func room(in size: CGSize, moved: Bool) -> CGRect {
        CGRect(x: size.width - 52, y: 0, width: 52, height: moved ? 96 : 52)
    }

    var body: some View {
        VStack(spacing: 8) {
            Menu {
                Picker(tr("Show the map as"), selection: $look) {
                    Label(tr("Map"), systemImage: "map").tag(MapLook.map)
                    Label(tr("Satellite"), systemImage: "globe.europe.africa").tag(MapLook.satellite)
                }
                Section { MapsLinks(place: place) }
            } label: {
                face(look == .satellite ? "globe.europe.africa.fill" : "map.fill")
            }
            .accessibilityLabel(tr("Show the map as"))
            .accessibilityValue(look == .satellite ? tr("Satellite") : tr("Map"))
            .accessibilityIdentifier("map-look")

            if stage.moved {
                Button {
                    stage.recentre()
                } label: {
                    face("scope")
                }
                .accessibilityLabel(tr("Centre the map again"))
                .accessibilityIdentifier("map-recentre")
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .buttonStyle(.plain)
        .padding(8)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3), value: stage.moved)
    }

    private func face(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(palette.ink)
            .frame(width: 36, height: 36)
            .contentShape(.circle)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// What the map says when a finger that was just moving it sets off up or down and the page scrolls instead:
/// how to move it that way. The page says the same, in the same case.
private struct MapHint: View {
    let stage: MapStage
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if stage.hinting {
                Text(tr("Use two fingers to move the map"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.surface.opacity(0.96), in: .capsule)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .padding(.top, 10)
                    .padding(.horizontal, 56)
                    .transition(.opacity)
                    .accessibilityIdentifier("map-hint")
            }
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.25), value: stage.hinting)
        .allowsHitTesting(false)
    }
}

#if DEBUG || TRACE
/// How the map stands, in a line that only a test reads (`MapTests`): a picture cannot tell a zoom of 14 from 15.
private struct MapState: View {
    let stage: MapStage

    var body: some View {
        Color.clear
            .frame(width: 2, height: 2)
            .accessibilityElement()
            .accessibilityIdentifier("map-state")
            .accessibilityValue(stage.state)
    }
}
#endif

/// The ground of the map, without the arrows. It does not depend on the hour's wind, and says so by being
/// equal to itself from one hour to the next unless the swell on it changes: MapKit is then left alone while
/// a finger moves the hour along a chart.
private struct MapPicture: View, Equatable {
    let place: Place
    let live: Bool
    let look: MapLook
    let dark: Bool
    let swell: SeaSwell?
    let high: Double
    let still: Bool
    let hushed: Bool
    let stage: MapStage
    let engine: SeaEngine
    let tap: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.underSheet) private var underSheet

    nonisolated static func == (a: MapPicture, b: MapPicture) -> Bool {
        a.live == b.live && a.place.id == b.place.id && a.place.world == b.place.world
            && a.place.latitude == b.place.latitude && a.place.longitude == b.place.longitude
            && a.look == b.look && a.dark == b.dark && a.swell == b.swell && a.high == b.high && a.still == b.still && a.hushed == b.hushed
    }

    var body: some View {
        if live, place.latitude != nil, place.longitude != nil {
            MapGround(place: place, look: look, dark: dark, swell: swell, high: high, still: still,
                      covered: hushed || underSheet, sparing: Power.shared.sparing, stage: stage, engine: engine, tap: tap)
        } else {
            palette.surface        // the map's place until the map is made, and at a place without coordinates
                .contentShape(.rect)
                .onTapGesture(perform: tap)
        }
    }
}

extension Place {
    /// What the maps of a place show: about what the page does, 17 km across for a beach and half that for
    /// a resort. `aspect` is the picture's height over its width.
    func mapRegion(aspect: Double) -> MKCoordinateRegion? {
        guard let latitude, let longitude else { return nil }
        let across: CLLocationDistance = world == .ski ? 9_000 : 17_000
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                                  latitudinalMeters: across * aspect, longitudinalMeters: across)
    }
}

struct MapArrow: Identifiable, Equatable {
    /// The swell's arrow on a satellite picture, whatever the appearance: dark in its white casing, because the
    /// streaks on the water are white.
    static let navy = Color(hex: 0x12303A)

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

    /// The arrows of an hour at a place, the swell first.
    static func list(_ place: Place, hour: Int, ink: Color) -> [MapArrow] {
        switch place.kind {
        case .surf(let info):
            let h = info.hours[hour]
            return [MapArrow(id: "swell", bearing: h.swellDir, reach: 0.4, color: ink, dashed: false,
                             label: tr("Swell"), value: "\(Num.one(h.height)) m, \(Num.int(h.period)) s", word: "", visible: true),
                    MapArrow(id: "wind", bearing: h.windDir, reach: 0.29, color: Signal.wind(h.kind), dashed: true,
                             label: tr("Wind"), value: "\(h.wind) kn", word: tr(word: h.kind.word), visible: h.wind >= 1)]
        case .ski(let info):
            let h = info.hours[hour], level = SkiWindLevel(kmh: h.wind)
            return [MapArrow(id: "wind", bearing: h.windDir, reach: 0.34, color: Signal.skiWind(level), dashed: true,
                             label: tr("Wind"), value: "\(h.wind) km/h", word: tr(word: level.rawValue, in: "wind"), visible: true)]
        }
    }

    /// The map in words: where each thing on it comes from.
    static func spoken(_ arrows: [MapArrow], at place: Place) -> String {
        let parts = arrows.filter(\.visible).map { tr("\($0.label) \($0.value) \($0.word) from the \(Geo.compass($0.bearing))") }
        return tr("Map of \(place.name).") + " " + parts.joined(separator: ". ")
    }
}

/// Where a label sits, told from its arrow: how far from the middle of the map, and how many degrees round
/// from the arrow itself. Told this way a label goes round with its arrow when the arrow turns.
private struct TagPlace: Equatable {
    /// Degrees clockwise from the arrow's own direction.
    var offset: Double
    /// Points from the middle of the map to the middle of the label.
    var radius: Double
}

struct ArrowOverlay: View {
    let arrows: [MapArrow]
    let palette: Palette
    /// Where the place is on a map that can be moved; without one it is the middle.
    var stage: MapStage?
    /// What the arrows lie in, so that they read on any ground: white, like their labels.
    var casing = Color.white
    @State private var tagSizes: [String: CGSize] = [:]
    /// The angles as drawn: they keep counting past 360 so an arrow turns the short way round.
    @State private var turned: [String: Double] = [:]
    /// The labels as drawn.
    @State private var placed: [String: TagPlace] = [:]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // The arrows start at the place, wherever a finger has moved it to. While the map moves they go with
            // it as they are, labels and all; the labels are laid out afresh for where it comes to rest, clear
            // of the edges, of each other and of the map's buttons, and ease to that.
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let anchor = stage?.anchor ?? middle, rest = stage?.rest ?? middle
            // where everything should end up: the page's own rules, worked out once per hour and not per frame
            let aim = MapLayout.place(arrows, sizes: tagSizes, in: size, around: rest,
                                      clear: stage.map { [MapControls.room(in: size, moved: $0.moved), CGRect(x: 0, y: 0, width: 28, height: 38)] } ?? [])       // (the second is the north mark)
            let a = arrows.first, b = arrows.dropFirst().first
            ArrowScene(anchor: anchor, casing: casing, first: a.map { turned[$0.id] ?? aim.bearings[$0.id] ?? $0.bearing } ?? 0,
                       second: b.map { turned[$0.id] ?? aim.bearings[$0.id] ?? $0.bearing } ?? 0,
                       firstTag: a.flatMap { placed[$0.id] } ?? TagPlace(offset: 0, radius: 0),
                       secondTag: b.flatMap { placed[$0.id] } ?? TagPlace(offset: 0, radius: 0),
                       placed: Set(placed.keys), arrows: arrows, sizes: tagSizes, size: size, pin: palette.fireFill, tag: tag) { id, measured in
                tagSizes[id] = measured
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .onChange(of: aim, initial: true) { _, aim in
                move(to: aim, around: rest, in: size)
            }
        }
    }

    /// The arrows turn to their new bearings the short way round, and each label goes with its arrow: only
    /// its distance from the middle and its small angle to the arrow change, and those change evenly. Placing
    /// the label afresh for every angle on the way made it leap, because the rules for a label (past the
    /// tail or beside it, on which side, clear of the other label and of the edges) each flip at some angle.
    private func move(to aim: MapLayout.Result, around rest: CGPoint, in size: CGSize) {
        var angles = turned, places = placed
        var fresh: [String: TagPlace] = [:]
        for (id, bearing) in aim.bearings {
            let before = angles[id] ?? bearing
            angles[id] = before + Self.turn(from: before, to: bearing)
            guard let origin = aim.origins[id], let tag = tagSizes[id] else { continue }
            let x = Double(origin.width + tag.width / 2 - rest.x), y = Double(origin.height + tag.height / 2 - rest.y)
            let round = Self.turn(from: bearing, to: atan2(x, -y) * 180 / .pi)       // from the arrow round to the label
            if let old = places[id] {
                places[id] = TagPlace(offset: old.offset + Self.turn(from: old.offset, to: round), radius: (x * x + y * y).squareRoot())
            } else {
                fresh[id] = TagPlace(offset: round, radius: (x * x + y * y).squareRoot())
            }
        }
        // the wave map keeps quiet under the labels and along the arrows, where they will be
        if let stage {
            let short = Double(min(size.width, size.height))
            var quiet = SeaQuiet()
            for arrow in arrows where arrow.visible {
                var length = arrow.reach * short
                if arrow.id != arrows[0].id, arrows[0].visible, let a = aim.bearings[arrows[0].id], let b = aim.bearings[arrow.id] {
                    length = Double(MapLayout.span(arrow, apart: b - a, short: short).length)
                }
                quiet.arms.append(CGPoint(x: aim.bearings[arrow.id] ?? arrow.bearing, y: length))
                if let origin = aim.origins[arrow.id], let tag = tagSizes[arrow.id] {
                    quiet.tags.append(CGRect(x: origin.width - rest.x, y: origin.height - rest.y, width: tag.width, height: tag.height))
                }
            }
            stage.hush(quiet)
        }
        // what is seen for the first time is simply there; what was there already moves
        if turned.isEmpty { turned = angles }
        if !fresh.isEmpty {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { placed.merge(fresh) { _, new in new } }
            places.merge(fresh) { _, new in new }
        }
        guard angles != turned || places != placed else { return }
        withAnimation(.spring(duration: 0.5, bounce: 0)) {
            turned = angles
            placed = places
        }
    }

    /// The degrees to turn from one direction to another, the short way round: -180 up to 180.
    static func turn(from: Double, to: Double) -> Double {
        (to - from + 540).truncatingRemainder(dividingBy: 360) - 180
    }

    private func tag(_ arrow: MapArrow) -> some View {
        HStack(spacing: 5) {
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
/// The angles are what animates, and a label is placed from its arrow's angle, so it rides round with it.
private struct ArrowScene<Tag: View>: View, @preconcurrency Animatable {
    /// Where the place is: the arrows end there and the labels are counted from there. It is where the map
    /// has it at this instant, and does not ease.
    let anchor: CGPoint
    let casing: Color
    var first: Double
    var second: Double
    var firstTag: TagPlace
    var secondTag: TagPlace
    /// The labels that have a place yet.
    let placed: Set<String>
    let arrows: [MapArrow]
    let sizes: [String: CGSize]
    let size: CGSize
    let pin: Color
    let tag: (MapArrow) -> Tag
    let measured: (String, CGSize) -> Void

    typealias Pair = AnimatablePair<Double, Double>

    var animatableData: AnimatablePair<Pair, AnimatablePair<Pair, Pair>> {
        get {
            AnimatablePair(Pair(first, second), AnimatablePair(Pair(firstTag.offset, firstTag.radius), Pair(secondTag.offset, secondTag.radius)))
        }
        set {
            first = newValue.first.first
            second = newValue.first.second
            firstTag = TagPlace(offset: newValue.second.first.first, radius: newValue.second.first.second)
            secondTag = TagPlace(offset: newValue.second.second.first, radius: newValue.second.second.second)
        }
    }

    /// The corner of a label: out from the middle at its arrow's angle plus its own, and kept inside the map.
    private func corner(_ arrow: MapArrow, angle: Double, place: TagPlace) -> CGSize {
        guard let tag = sizes[arrow.id] else { return .zero }
        let t = (angle + place.offset) * .pi / 180
        let x = anchor.x + place.radius * sin(t) - tag.width / 2
        let y = anchor.y - place.radius * cos(t) - tag.height / 2
        return CGSize(width: max(6, min(x, size.width - tag.width - 6)), height: max(6, min(y, size.height - tag.height - 6)))
    }

    var body: some View {
        let short = min(size.width, size.height)
        // the second arrow keeps behind the first one's head when the two come from nearly one way
        let beside = arrows.count == 2 && arrows.allSatisfy(\.visible) ? MapLayout.span(arrows[1], apart: second - first, short: short) : nil
        var drawn: [String: Double] = [:]
        var corners: [String: CGSize] = [:]
        if let a = arrows.first {
            drawn[a.id] = first
            corners[a.id] = corner(a, angle: first, place: firstTag)
        }
        if let b = arrows.dropFirst().first {
            drawn[b.id] = second
            corners[b.id] = corner(b, angle: second, place: secondTag)
        }
        return ZStack(alignment: .topLeading) {
            ForEach(arrows) { arrow in
                let span = arrow.id == arrows.last?.id ? beside : nil
                CasedArrow(color: arrow.color, dashed: arrow.dashed, casing: casing, length: span?.length ?? arrow.reach * short,
                           width: arrow.dashed ? 4 : 5, head: arrow.dashed ? 14 : 17, gap: span?.gap ?? MapLayout.gap, rim: 2.5)
                    .rotationEffect(.degrees(drawn[arrow.id] ?? arrow.bearing))
                    .shadow(color: .black.opacity(0.35), radius: 2)
                    .offset(x: anchor.x - size.width / 2, y: anchor.y - size.height / 2)
                    .opacity(arrow.visible ? 1 : 0)
            }
            Circle()
                .fill(pin)
                .stroke(.white, lineWidth: 3)
                .frame(width: 16, height: 16)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .position(x: anchor.x, y: anchor.y)
            ForEach(arrows) { arrow in
                tag(arrow)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { measured(arrow.id, $0) }
                    .offset(corners[arrow.id] ?? .zero)
                    .opacity(arrow.visible && placed.contains(arrow.id) ? 1 : 0)
            }
        }
    }
}

/// An arrow in a casing, like a road on a map: the light rim parts it from whatever lies under it, a town, sand
/// or the white streaks on the sea. The wind's dashes lie on the casing, so its shaft stays one line.
private struct CasedArrow: View {
    let color: Color
    let dashed: Bool
    let casing: Color
    let length: CGFloat
    let width: CGFloat
    let head: CGFloat
    let gap: CGFloat
    let rim: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let arm = ArrowArm(length: length, head: head, gap: gap), tip = ArrowHead(size: head, gap: gap)
        ZStack {
            arm.stroke(casing, style: StrokeStyle(lineWidth: width + 2 * rim, lineCap: .round))
            tip.stroke(casing, style: StrokeStyle(lineWidth: 2 * rim, lineJoin: .round))
            arm.stroke(color, style: StrokeStyle(lineWidth: width, lineCap: dashed ? .butt : .round, dash: dashed ? [width * 2, width] : []))
            tip.fill(color)
        }
        // in a white casing the colours are the ones made for a light ground, whatever the appearance
        .environment(\.colorScheme, casing == .white ? .light : scheme)
        .compositingGroup()
    }
}

/// The shaft of an arrow, drawn from its tail above the centre down towards the centre.
private struct ArrowArm: Shape {
    let length: CGFloat
    let head: CGFloat
    /// How far from the centre the arrow stops: clear of the pin.
    var gap: CGFloat = 17

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - length))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY - gap - head * 0.6))
        return path
    }
}

/// The arrowhead, stopping short of the pin.
private struct ArrowHead: Shape {
    let size: CGFloat
    var gap: CGFloat = 17

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - gap))
        path.addLine(to: CGPoint(x: rect.midX - size * 0.62, y: rect.midY - gap - size))
        path.addLine(to: CGPoint(x: rect.midX + size * 0.62, y: rect.midY - gap - size))
        path.closeSubpath()
        return path
    }
}

/// The arrows alone, small and without their labels: the picture of the map that stays with the forecast.
/// They turn the short way round like the big ones, so a finger moving along a chart swings them.
struct SmallArrows: View {
    let arrows: [MapArrow]
    let pin: Color
    /// What the arrows lie in, as on the big map.
    var casing = Color.white
    /// The angles as drawn: they keep counting past 360 so an arrow turns the short way round.
    @State private var turned: [String: Double] = [:]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, short = min(size.width, size.height)
            // the same fanning apart as on the big map, for two arrows from nearly one direction
            let aim = MapLayout.place(arrows, sizes: [:], in: size).bearings
            let apart = arrows.count == 2 && arrows.allSatisfy(\.visible) ? (aim[arrows[1].id] ?? 0) - (aim[arrows[0].id] ?? 0) : 180
            ZStack {
                ForEach(arrows) { arrow in
                    // (the big map's measures at about half the size)
                    let span = arrow.id == arrows.last?.id ? MapLayout.span(arrow, apart: apart, short: short * 2.1) : nil
                    CasedArrow(color: arrow.color, dashed: arrow.dashed, casing: casing,
                               length: span.map { max($0.length / 2.1 * 1.15, $0.gap / 1.9 + 16) } ?? arrow.reach * 1.15 * short,
                               width: arrow.dashed ? 2.5 : 3, head: arrow.dashed ? 8 : 10, gap: (span?.gap ?? MapLayout.gap) / 1.9, rim: 1.5)
                        .rotationEffect(.degrees(turned[arrow.id] ?? aim[arrow.id] ?? arrow.bearing))
                        .shadow(color: .black.opacity(0.3), radius: 1.2)
                        .opacity(arrow.visible ? 1 : 0)
                }
                Circle()
                    .fill(pin)
                    .stroke(.white, lineWidth: 2)
                    .frame(width: 9, height: 9)
            }
            .frame(width: size.width, height: size.height)
            .onChange(of: aim, initial: true) { _, aim in
                var angles = turned
                for (id, bearing) in aim {
                    let before = angles[id] ?? bearing
                    angles[id] = before + ArrowOverlay.turn(from: before, to: bearing)
                }
                if turned.isEmpty {
                    turned = angles        // seen for the first time: simply there
                } else if angles != turned {
                    withAnimation(.spring(duration: 0.5, bounce: 0)) { turned = angles }
                }
            }
        }
    }
}

/// Where the arrows point and where their labels go. It began as `updateMap()` of the page; on a phone's
/// small map the labels are also kept out of the middle, where the arrows meet the place.
enum MapLayout {
    struct Result: Equatable {
        var bearings: [String: Double] = [:]
        var origins: [String: CGSize] = [:]
    }

    /// How far from the place an arrow stops: clear of the pin.
    static let gap: CGFloat = 17

    /// Where the second arrow starts and stops, `apart` degrees round from the first. Two that come from nearly one
    /// way would lie with their heads on each other, so the closer they are the further out this one stops: beside
    /// the first one's shaft, behind its head. It is as much longer, and never shorter than it was.
    static func span(_ arrow: MapArrow, apart: Double, short: CGFloat) -> (gap: CGFloat, length: CGFloat) {
        let full = arrow.reach * short, angle = abs(ArrowOverlay.turn(from: 0, to: apart))
        guard angle < 90 else { return (gap, full) }
        let clear = min(55, max(gap, 17 / max(0.1, sin(angle * .pi / 180))))
        return (clear, max(full, clear + 48))
    }

    /// `around` is where the place is on the map (its middle unless the map was moved), `clear` what the
    /// labels keep out of: the map's own buttons.
    static func place(_ arrows: [MapArrow], sizes: [String: CGSize], in size: CGSize, around: CGPoint? = nil, clear: [CGRect] = []) -> Result {
        var result = Result()
        let shown = arrows.filter(\.visible)
        let width = size.width, height = size.height, short = min(width, height)
        let midX = Double(around?.x ?? width / 2), midY = Double(around?.y ?? height / 2)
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
            guard let tag = sizes[arrow.id], let bearing = bearings[arrow.id] else { continue }
            let t = bearing * .pi / 180, sinT = sin(t), cosT = cos(t)
            let w = tag.width, h = tag.height
            var full = arrow.reach * short
            if shown.count == 2, arrow.id == shown[1].id, let first = bearings[shown[0].id] {
                full = Double(span(arrow, apart: bearing - first, short: short).length)
            }
            let reach = (w / 2) * abs(sinT) + (h / 2) * abs(cosT)       // how far the upright label sticks out along the arrow
            // how far the middle of a label can go from the place, each way
            let farRight = width - w / 2 - 6 - midX, farLeft = midX - w / 2 - 6
            let farDown = height - h / 2 - 6 - midY, farUp = midY - h / 2 - 6
            let room = min(abs(sinT) > 0.01 ? (sinT > 0 ? farRight : farLeft) / abs(sinT) : .infinity,
                           abs(cosT) > 0.01 ? (cosT > 0 ? farUp : farDown) / abs(cosT) : .infinity)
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
                // and then as far out along the arrow as the map lets it go. Centred on the tail, a wide label
                // on a short arrow reaches back over the middle of the map and hides where the arrows meet.
                var slide = Double.infinity
                if abs(sinT) > 0.01 { slide = min(slide, ((sinT > 0 ? farRight : -farLeft) - cx) / sinT) }
                if abs(cosT) > 0.01 { slide = min(slide, ((cosT < 0 ? farDown : -farUp) - cy) / -cosT) }
                if slide.isFinite, slide > 0 {
                    cx += slide * sinT
                    cy -= slide * cosT
                }
            }
            frames.append((arrow.id, CGRect(x: midX + cx - w / 2, y: midY + cy - h / 2, width: w, height: h)))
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
            var x = max(6, min(frame.rect.minX, width - frame.rect.width - 6))
            var y = max(6, min(frame.rect.minY, height - frame.rect.height - 6))
            // the middle stays free: a label that still reaches within 34 points of it moves straight out
            let rect = CGRect(x: x, y: y, width: frame.rect.width, height: frame.rect.height)
            let nearX = max(rect.minX, min(midX, rect.maxX)), nearY = max(rect.minY, min(midY, rect.maxY))
            let gap = ((nearX - midX) * (nearX - midX) + (nearY - midY) * (nearY - midY)).squareRoot()
            if gap < 34 {
                let dx = rect.midX - midX, dy = rect.midY - midY
                let far = max(1, (dx * dx + dy * dy).squareRoot())
                x = max(6, min(x + dx / far * (34 - gap), width - rect.width - 6))
                y = max(6, min(y + dy / far * (34 - gap), height - rect.height - 6))
            }
            result.origins[frame.id] = CGSize(width: x, height: y)
        }
        /// A label under one of the map's buttons moves out from under it the short way: sideways or down.
        func cleared(_ rect: CGRect) -> CGRect {
            var rect = rect
            for taken in clear where rect.insetBy(dx: -4, dy: -4).intersects(taken) {
                let aside = rect.maxX + 4 - taken.minX, below = taken.maxY + 4 - rect.minY
                if aside <= below, rect.minX - aside >= 6 {
                    rect.origin.x -= aside
                } else {
                    rect.origin.y = min(rect.minY + below, height - rect.height - 6)
                }
            }
            return rect
        }
        for frame in frames {
            guard let at = result.origins[frame.id] else { continue }
            let rect = cleared(CGRect(origin: CGPoint(x: at.width, y: at.height), size: frame.rect.size))
            result.origins[frame.id] = CGSize(width: rect.minX, height: rect.minY)
        }
        // Last of all, with both where the edges and the middle let them be: two labels that still touch
        // are moved apart up and down, and if the map has no room for that, sideways.
        if frames.count == 2, let a = result.origins[frames[0].id], let b = result.origins[frames[1].id] {
            var first = CGRect(origin: CGPoint(x: a.width, y: a.height), size: frames[0].rect.size)
            var second = CGRect(origin: CGPoint(x: b.width, y: b.height), size: frames[1].rect.size)
            func kept(_ rect: CGRect) -> CGRect {
                CGRect(x: max(6, min(rect.minX, width - rect.width - 6)), y: max(6, min(rect.minY, height - rect.height - 6)),
                       width: rect.width, height: rect.height)
            }
            for _ in 0..<3 where first.insetBy(dx: -3, dy: -3).intersects(second) {
                let lap = min(first.maxY, second.maxY) - max(first.minY, second.minY) + 6
                let up = first.midY <= second.midY ? -1.0 : 1.0
                first = kept(first.offsetBy(dx: 0, dy: up * lap / 2))
                second = kept(second.offsetBy(dx: 0, dy: -up * lap / 2))
                if first.insetBy(dx: -3, dy: -3).intersects(second) {       // against the top or the bottom: the one with room takes all of it
                    let rest = min(first.maxY, second.maxY) - max(first.minY, second.minY) + 6
                    let moved = kept(second.offsetBy(dx: 0, dy: -up * rest))
                    if moved.insetBy(dx: -3, dy: -3).intersects(first) {
                        first = kept(first.offsetBy(dx: 0, dy: up * rest))
                    } else {
                        second = moved
                    }
                }
            }
            if first.insetBy(dx: -3, dy: -3).intersects(second) {
                let lap = min(first.maxX, second.maxX) - max(first.minX, second.minX) + 6
                let left = first.midX <= second.midX ? -1.0 : 1.0
                first = kept(first.offsetBy(dx: left * lap / 2, dy: 0))
                second = kept(second.offsetBy(dx: -left * lap / 2, dy: 0))
            }
            first = cleared(first)
            second = cleared(second)
            // With the place near an edge or off the card both labels are pushed to the same spot, and no
            // slide the short way parts them: then one goes right under the other, or over it.
            if first.insetBy(dx: -3, dy: -3).intersects(second) {
                let under = CGRect(x: second.minX, y: first.maxY + 6, width: second.width, height: second.height)
                let over = CGRect(x: second.minX, y: first.minY - 6 - second.height, width: second.width, height: second.height)
                func free(_ rect: CGRect) -> Bool { kept(rect) == rect && !clear.contains { rect.insetBy(dx: -4, dy: -4).intersects($0) } }
                if free(under) {
                    second = under
                } else if free(over) {
                    second = over
                } else {
                    // or beside it, on the side that has the room
                    let left = CGRect(x: first.minX - 6 - second.width, y: second.minY, width: second.width, height: second.height)
                    second = free(left) ? left : kept(CGRect(x: first.maxX + 6, y: second.minY, width: second.width, height: second.height))
                }
            }
            result.origins[frames[0].id] = CGSize(width: first.minX, height: first.minY)
            result.origins[frames[1].id] = CGSize(width: second.minX, height: second.minY)
        }
        return result
    }
}

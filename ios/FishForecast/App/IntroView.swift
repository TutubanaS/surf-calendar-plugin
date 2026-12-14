import SwiftUI

/// The opening, when the app is started afresh: a small scene on the website's pale grey. On the surf side
/// the sun, drifting clouds, two gulls, three layers of sea and someone riding the front wave; on the ski side
/// the range, falling snow and someone carving down a slope. Then the view goes down: the sky leaves upwards,
/// each layer at its own pace, the surface comes up the screen, and the app is simply there under it, uncovered
/// as the water (or the snow) passes. Nothing fades in. Coming back to an app that was only put away shows none of it.
struct IntroView: View {
    let world: World
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date()

    /// When the way down begins and how long it takes, in seconds.
    private static let wait = 1.35, dive = 1.05

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(began)
            Canvas { context, size in
                var scene = IntroScene(context: context, size: size, t: t, down: Self.ease((t - Self.wait) / Self.dive), ski: world == .ski)
                scene.draw()
            }
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.5 : Self.wait + Self.dive))
            done()
        }
        .accessibilityHidden(true)
    }

    static func ease(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }
}

/// One frame of the opening.
private struct IntroScene {
    var context: GraphicsContext
    let size: CGSize
    /// Seconds since the start, and how far down the view has gone, 0 to 1.
    let t: Double
    let down: Double
    let ski: Bool

    private var fog: Color { Color(hex: ski ? 0xE3E9F2 : 0xDDE4E3) }
    private var ink: Color { Color(hex: ski ? 0x17213A : 0x12303A) }
    private var deep: Color { Color(hex: ski ? 0x263250 : 0x18343F) }
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }

    /// The height of the drawing along the bottom, and of the solid-then-thinning body under it.
    private var band: CGFloat { ski ? 230 : 170 }
    private let body: CGFloat = 280
    /// The top of the drawing: at rest it stands on the bottom of the screen; at the end all of it has left by the top.
    private var surface: CGFloat { (h - band) - (h + body + 30) * down }

    mutating func draw() {
        // the sky and everything in it, only above the line where the solid ground or water begins
        var sky = context
        sky.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: max(0, surface + band - 2))))
        sky.fill(Path(CGRect(origin: .zero, size: size)), with: .color(fog))
        sun(&sky)
        clouds(&sky)
        if ski { flakes(&sky, far: true) } else { gulls(&sky) }
        title(&sky)

        if ski { mountain() } else { sea() }

        // under the surface: solid at first, then thinning out to nothing, and under that is the app itself
        let top = surface + band - 2
        context.fill(Path(CGRect(x: 0, y: top, width: w, height: body + 2)),
                     with: .linearGradient(Gradient(stops: [.init(color: deep, location: 0), .init(color: deep, location: 0.32),
                                                            .init(color: deep.opacity(0), location: 1)]),
                                           startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + body)))
        if ski { flakes(&context, far: false) } else { bubbles(top: top) }
    }

    // MARK: the sky

    /// The sky's things leave upwards as the view goes down, the far ones slower than the near.
    private func lift(_ depth: Double) -> CGFloat { -h * CGFloat(depth * down) }

    private func sun(_ sky: inout GraphicsContext) {
        let rise = IntroView.ease(t / 1.1)
        let centre = CGPoint(x: w * 0.79, y: h * (0.21 - 0.045 * rise) + lift(0.35))
        let glow = Gradient(stops: [.init(color: Color(hex: 0xF7C873, opacity: 0.55), location: 0),
                                    .init(color: Color(hex: 0xF7C873, opacity: 0), location: 1)])
        sky.fill(Path(ellipseIn: CGRect(x: centre.x - 110, y: centre.y - 110, width: 220, height: 220)),
                 with: .radialGradient(glow, center: centre, startRadius: 20, endRadius: 110))
        // slow rays, turning
        for n in 0..<12 {
            let a = Double(n) * .pi / 6 + t * 0.25
            let from = CGPoint(x: centre.x + cos(a) * 40, y: centre.y + sin(a) * 40)
            let to = CGPoint(x: centre.x + cos(a) * (50 + 4 * sin(t * 2 + Double(n))), y: centre.y + sin(a) * (50 + 4 * sin(t * 2 + Double(n))))
            sky.stroke(Path { $0.move(to: from); $0.addLine(to: to) }, with: .color(Color(hex: 0xF2B44F, opacity: 0.8)),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        sky.fill(Path(ellipseIn: CGRect(x: centre.x - 30, y: centre.y - 30, width: 60, height: 60)), with: .color(Color(hex: 0xF5BD5A)))
    }

    private func cloud(_ sky: inout GraphicsContext, x: CGFloat, y: CGFloat, width: CGFloat, opacity: Double) {
        let height = width * 0.36, base = height * 0.6
        var path = Path(roundedRect: CGRect(x: x, y: y + height - base, width: width, height: base), cornerRadius: base / 2)
        path.addEllipse(in: CGRect(x: x + width * 0.16, y: y, width: width * 0.42, height: height * 0.8))
        path.addEllipse(in: CGRect(x: x + width * 0.5, y: y + height * 0.16, width: width * 0.36, height: height * 0.66))
        sky.fill(path, with: .color(.white.opacity(opacity)))
    }

    private func clouds(_ sky: inout GraphicsContext) {
        let drift = CGFloat(t) * 14
        cloud(&sky, x: w * 0.08 + drift, y: h * 0.115 + lift(0.3), width: 96, opacity: 0.95)
        cloud(&sky, x: w * 0.52 + drift * 0.6, y: h * 0.075 + lift(0.22), width: 62, opacity: 0.75)
        cloud(&sky, x: w * 0.62 - drift * 0.8, y: h * 0.47 + lift(0.5), width: 124, opacity: 0.9)
        cloud(&sky, x: -20 + drift * 1.3, y: h * 0.56 + lift(0.6), width: 78, opacity: 0.7)
    }

    private func gulls(_ sky: inout GraphicsContext) {
        for (n, start) in [(0, CGPoint(x: 0.16, y: 0.42)), (1, CGPoint(x: 0.27, y: 0.455)), (2, CGPoint(x: 0.07, y: 0.47))] {
            let flap = sin(t * 7 + Double(n) * 1.3)
            let at = CGPoint(x: w * start.x + CGFloat(t) * 34, y: h * start.y - CGFloat(t) * 9 + CGFloat(sin(t * 2 + Double(n))) * 4 + lift(0.55))
            let span: CGFloat = 13 - CGFloat(n) * 2, dip = CGFloat(3 + 4 * flap)
            var bird = Path()
            bird.move(to: CGPoint(x: at.x - span, y: at.y - dip))
            bird.addQuadCurve(to: at, control: CGPoint(x: at.x - span * 0.5, y: at.y - dip - 4))
            bird.addQuadCurve(to: CGPoint(x: at.x + span, y: at.y - dip), control: CGPoint(x: at.x + span * 0.5, y: at.y - dip - 4))
            sky.stroke(bird, with: .color(ink.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    private func title(_ sky: inout GraphicsContext) {
        let shown = IntroView.ease(t / 0.45)
        let y = h * 0.275 + 16 * CGFloat(1 - shown) + lift(0.75)
        var words = sky
        words.opacity = shown
        // the fish of the icon, over the name
        let fish = CGRect(x: w / 2 - 34, y: y - 78 + CGFloat(sin(t * 2.4)) * 3, width: 68, height: 68)
        words.fill(FishShape().path(in: fish), with: .color(Color(hex: 0xFF8E37)))
        words.fill(Path(ellipseIn: CGRect(x: fish.minX + fish.width * 7.9 / 32, y: fish.minY + fish.height * 12.5 / 32,
                                          width: fish.width * 3.4 / 32, height: fish.height * 3.4 / 32)), with: .color(fog))
        let name = words.resolve(Text("Fish Forecast").font(.display(.largeTitle)).foregroundStyle(ink))
        words.draw(name, at: CGPoint(x: w / 2, y: y + 14), anchor: .center)
        let line = words.resolve(Text(ski ? "The days worth the lift pass" : "The hours worth paddling out")
            .font(.subheadline.weight(.medium)).foregroundStyle(ink.opacity(0.62)))
        words.draw(line, at: CGPoint(x: w / 2, y: y + 46), anchor: .center)
    }

    // MARK: the sea

    /// The height of a layer of the sea at a place across the screen, measured from the top of the drawing.
    private func swell(_ x: CGFloat, base: CGFloat, amp: CGFloat, length: CGFloat, speed: Double, phase: Double) -> CGFloat {
        let a = Double(x / length) * 2 * .pi + t * speed + phase
        return base - amp * CGFloat(sin(a)) - amp * 0.28 * CGFloat(sin(a * 2.3 + 1.1))
    }

    private mutating func sea() {
        let top = surface
        func layer(base: CGFloat, amp: CGFloat, length: CGFloat, speed: Double, phase: Double, color: Color, foam: Double) {
            var crest = Path()
            var x: CGFloat = -4
            while x <= w + 4 {
                let point = CGPoint(x: x, y: top + swell(x, base: base, amp: amp, length: length, speed: speed, phase: phase))
                if x == -4 { crest.move(to: point) } else { crest.addLine(to: point) }
                x += 3
            }
            var fill = crest
            fill.addLine(to: CGPoint(x: w + 4, y: top + band))
            fill.addLine(to: CGPoint(x: -4, y: top + band))
            fill.closeSubpath()
            context.fill(fill, with: .color(color))
            if foam > 0 {
                context.stroke(crest, with: .color(.white.opacity(foam)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        // sun on the water, behind everything
        layer(base: 44, amp: 9, length: 210, speed: 0.9, phase: 0.4, color: Color(hex: 0x8FBDC0), foam: 0)
        layer(base: 70, amp: 13, length: 260, speed: -1.25, phase: 2.0, color: Color(hex: 0x3B727B), foam: 0.25)
        // the rider, on the front wave: in from the left, then holding their line
        let ride = IntroView.ease(t / 1.5)
        let x = w * (-0.12 + 0.74 * CGFloat(ride)) + CGFloat(sin(t * 1.7)) * 6
        func front(_ at: CGFloat) -> CGFloat { top + swell(at, base: 104, amp: 20, length: 330, speed: 1.6, phase: 0) }
        let slope = atan2(front(x + 6) - front(x - 6), 12)
        layer(base: 104, amp: 20, length: 330, speed: 1.6, phase: 0, color: deep, foam: 0.55)
        // spray behind the board
        for n in 0..<7 {
            let back = CGFloat(n) * 7 + 14, life = (t * 3 + Double(n) * 0.37).truncatingRemainder(dividingBy: 1)
            let at = CGPoint(x: x - back, y: front(x - back) - 3 - CGFloat(life) * 14)
            context.fill(Path(ellipseIn: CGRect(x: at.x - 2, y: at.y - 2, width: 4, height: 4)), with: .color(.white.opacity(0.8 * (1 - life))))
        }
        rider(at: CGPoint(x: x, y: front(x) - 1), angle: slope, board: Color(hex: 0xFF8E37), length: 46, lean: -0.1)
    }

    private func bubbles(top: CGFloat) {
        guard down > 0.02 else { return }
        var random = SystemRandomNumberGenerator.seeded(7)
        for _ in 0..<26 {
            let x = CGFloat(random.next()) * w, depth = CGFloat(random.next()) * 190 + 20, r = 2 + CGFloat(random.next()) * 4
            let y = top + depth - CGFloat((t * 46).truncatingRemainder(dividingBy: 60)) * CGFloat(0.5 + random.next())
            let fade = Double(max(0, 1 - depth / 210))
            context.stroke(Path(ellipseIn: CGRect(x: x + CGFloat(sin(t * 3 + Double(depth))) * 4, y: y, width: r * 2, height: r * 2)),
                           with: .color(.white.opacity(0.5 * fade)), lineWidth: 1.2)
        }
    }

    // MARK: the mountain

    private mutating func mountain() {
        let top = surface
        // the far range, as the day card draws it
        var range = context
        range.translateBy(x: 0, y: top)
        var values = SceneValues()
        values.capFar = 96
        values.capMid = 110
        SceneDrawing.mountains(&range, CGSize(width: w, height: band - 46), values, time: t)

        // the slope in front: white, falling to the right, with a track cut into it
        func slope(_ x: CGFloat) -> CGFloat { top + 104 + (x / w) * 82 + CGFloat(sin(Double(x / w) * 5.2)) * 7 }
        var snow = Path()
        snow.move(to: CGPoint(x: -4, y: slope(-4)))
        var x: CGFloat = 0
        while x <= w + 4 { snow.addLine(to: CGPoint(x: x, y: slope(x))); x += 6 }
        snow.addLine(to: CGPoint(x: w + 4, y: top + band))
        snow.addLine(to: CGPoint(x: -4, y: top + band))
        snow.closeSubpath()
        context.fill(snow, with: .linearGradient(Gradient(colors: [Color(hex: 0xFBFCFE), Color(hex: 0xC9D6EA)]),
                                                 startPoint: CGPoint(x: 0, y: top + 100), endPoint: CGPoint(x: 0, y: top + band)))
        // a line of firs on the edge of the slope
        for n in 0..<7 {
            let at = w * (0.05 + CGFloat(n) * 0.045 + (n > 3 ? 0.58 : 0)), tall: CGFloat = 16 + CGFloat(n % 3) * 6
            let foot = slope(at) + 3
            var fir = Path()
            fir.move(to: CGPoint(x: at, y: foot - tall))
            fir.addLine(to: CGPoint(x: at + tall * 0.34, y: foot))
            fir.addLine(to: CGPoint(x: at - tall * 0.34, y: foot))
            fir.closeSubpath()
            context.fill(fir, with: .color(Color(hex: 0x1A243B)))
        }
        // the rider carves down it: a track behind, powder flying, the board on the snow
        let ride = IntroView.ease(t / 1.6)
        let at = w * (0.16 + 0.56 * CGFloat(ride))
        func carve(_ x: CGFloat) -> CGFloat { slope(x) + 14 + CGFloat(sin(Double(x) / 26)) * 7 }
        var track = Path()
        track.move(to: CGPoint(x: w * 0.16, y: carve(w * 0.16)))
        var along = w * 0.16
        while along <= at { track.addLine(to: CGPoint(x: along, y: carve(along))); along += 4 }
        context.stroke(track, with: .color(Color(hex: 0x9DB3D6, opacity: 0.9)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        for n in 0..<9 {
            let life = (t * 2.6 + Double(n) * 0.31).truncatingRemainder(dividingBy: 1)
            let back = CGFloat(n) * 5 + 10
            let puff = CGPoint(x: at - back, y: carve(at - back) - 4 - CGFloat(life) * 18)
            let r = 2 + CGFloat(life) * 4
            context.fill(Path(ellipseIn: CGRect(x: puff.x - r, y: puff.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.9 * (1 - life))))
        }
        rider(at: CGPoint(x: at, y: carve(at)), angle: atan2(carve(at + 6) - carve(at - 6), 12), board: Color(hex: 0xFF6B8B), length: 34, lean: 0.12)
        // the foot of the hill, where the solid part begins
        context.fill(Path(CGRect(x: 0, y: top + band - 16, width: w, height: 16)),
                     with: .linearGradient(Gradient(colors: [Color(hex: 0xC9D6EA).opacity(0), deep]),
                                           startPoint: CGPoint(x: 0, y: top + band - 16), endPoint: CGPoint(x: 0, y: top + band - 2)))
    }

    private func flakes(_ target: inout GraphicsContext, far: Bool) {
        var random = SystemRandomNumberGenerator.seeded(far ? 11 : 23)
        for _ in 0..<(far ? 38 : 22) {
            let x0 = CGFloat(random.next()), speed = 0.06 + random.next() * 0.1, size = far ? 2 + CGFloat(random.next()) * 2.5 : 3 + CGFloat(random.next()) * 3.5
            let fall = (random.next() + t * speed).truncatingRemainder(dividingBy: 1)
            let x = (x0 * (w + 60)) - 30 - CGFloat(fall) * 40 + CGFloat(sin(t * 1.4 + Double(x0) * 9)) * 6
            let y = CGFloat(fall) * (h + 40) - 20
            target.fill(Path(ellipseIn: CGRect(x: x, y: y, width: size, height: size)), with: .color(.white.opacity(far ? 0.85 : 0.9)))
        }
    }

    // MARK: the rider

    /// Someone on a board: bent knees, a body leaning into it, arms out for balance.
    private mutating func rider(at point: CGPoint, angle: CGFloat, board: Color, length: CGFloat, lean: CGFloat) {
        var figure = context
        figure.translateBy(x: point.x, y: point.y)
        figure.rotate(by: .radians(Double(angle)))
        let half = length / 2
        // the board, nose lifted a little
        var plank = Path()
        plank.move(to: CGPoint(x: -half, y: -1))
        plank.addQuadCurve(to: CGPoint(x: half, y: -5), control: CGPoint(x: half * 0.6, y: 1))
        figure.stroke(plank, with: .color(board), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        figure.rotate(by: .radians(Double(lean)))
        let limb = StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
        let dark = Color(hex: ski ? 0x17213A : 0x12303A)
        figure.stroke(Path { $0.move(to: CGPoint(x: -7, y: -4)); $0.addLine(to: CGPoint(x: -1, y: -13)); $0.addLine(to: CGPoint(x: 1, y: -18)) }, with: .color(dark), style: limb)
        figure.stroke(Path { $0.move(to: CGPoint(x: 8, y: -5)); $0.addLine(to: CGPoint(x: 6, y: -13)); $0.addLine(to: CGPoint(x: 1, y: -18)) }, with: .color(dark), style: limb)
        figure.stroke(Path { $0.move(to: CGPoint(x: 1, y: -18)); $0.addLine(to: CGPoint(x: 4, y: -31)) }, with: .color(dark), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
        let sway = CGFloat(sin(t * 3)) * 2
        figure.stroke(Path { $0.move(to: CGPoint(x: 4, y: -29)); $0.addLine(to: CGPoint(x: -8, y: -25 + sway)) }, with: .color(dark), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        figure.stroke(Path { $0.move(to: CGPoint(x: 4, y: -29)); $0.addLine(to: CGPoint(x: 16, y: -27 - sway)) }, with: .color(dark), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        figure.fill(Path(ellipseIn: CGRect(x: 0.5, y: -41, width: 9, height: 9)), with: .color(dark))
    }
}

extension SystemRandomNumberGenerator {
    /// The same run of numbers every frame, so what is scattered stays where it is.
    static func seeded(_ seed: Double) -> Lehmer { Lehmer(seed: seed) }

    struct Lehmer {
        var seed: Double
        mutating func next() -> Double {
            seed = (seed * 16_807).truncatingRemainder(dividingBy: 2_147_483_647)
            return seed / 2_147_483_647
        }
    }
}

/// The fish of the app's icon, in a square.
struct FishShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 3, y: 16))
        path.addCurve(to: CGPoint(x: 17.2, y: 6.8), control1: CGPoint(x: 6.6, y: 9.8), control2: CGPoint(x: 12, y: 6.8))
        path.addCurve(to: CGPoint(x: 27, y: 16), control1: CGPoint(x: 21.8, y: 6.8), control2: CGPoint(x: 25, y: 10.7))
        path.addCurve(to: CGPoint(x: 17.2, y: 25.2), control1: CGPoint(x: 25, y: 21.3), control2: CGPoint(x: 21.8, y: 25.2))
        path.addCurve(to: CGPoint(x: 3, y: 16), control1: CGPoint(x: 12, y: 25.2), control2: CGPoint(x: 6.6, y: 22.2))
        path.closeSubpath()
        path.move(to: CGPoint(x: 22.4, y: 16))
        path.addLine(to: CGPoint(x: 29.2, y: 9.6))
        path.addCurve(to: CGPoint(x: 29.2, y: 22.4), control1: CGPoint(x: 30.1, y: 11.8), control2: CGPoint(x: 30.1, y: 20.2))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 32, y: rect.height / 32)).offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// Its eye, in the same square.
    static var eye: some Shape {
        GeometryPath { rect in
            Path(ellipseIn: CGRect(x: 7.9, y: 12.5, width: 3.4, height: 3.4))
                .applying(CGAffineTransform(scaleX: rect.width / 32, y: rect.height / 32))
        }
    }
}

/// A shape from a closure over its rectangle.
struct GeometryPath: Shape {
    let make: @Sendable (CGRect) -> Path
    func path(in rect: CGRect) -> Path { make(rect) }
}

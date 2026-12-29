import Metal
import QuartzCore
import UIKit

/// Where the map stands on the screen: the place itself, in the map's own points, and how many points a
/// web-map pixel of zoom 14 is (the unit the wave map's ground is laid out in). Read off the map, so what is
/// drawn over it lies where the map says, whatever moved it.
struct MapProjection: Equatable {
    var origin: CGPoint
    var k: Double

    var zoom: Double { 14 + log2(max(k, 1e-9)) }
}

/// What is drawn over the sea besides the waves, from the place: the labels and the arrows. The streaks are
/// thinned under them, so the numbers and the arrows stay the first thing read.
struct SeaQuiet: Equatable, Sendable {
    /// The labels, in points from the place.
    var tags: [CGRect] = []
    /// The arrows: where each comes from in degrees, and how long it is.
    var arms: [CGPoint] = []         // x: bearing, y: length

    /// A step from this towards another; the other itself when they are not of a kind.
    func toward(_ aim: SeaQuiet, by f: Double) -> SeaQuiet {
        guard aim.tags.count == tags.count, aim.arms.count == arms.count, f < 1 else { return aim }
        var next = self
        for i in tags.indices {
            let a = tags[i], b = aim.tags[i]
            next.tags[i] = CGRect(x: a.minX + (b.minX - a.minX) * f, y: a.minY + (b.minY - a.minY) * f,
                                  width: a.width + (b.width - a.width) * f, height: a.height + (b.height - a.height) * f)
        }
        for i in arms.indices {
            let turn = (aim.arms[i].x - arms[i].x + 540).truncatingRemainder(dividingBy: 360) - 180       // the short way round
            next.arms[i] = CGPoint(x: arms[i].x + turn * f, y: arms[i].y + (aim.arms[i].y - arms[i].y) * f)
        }
        return next
    }

    func near(_ other: SeaQuiet) -> Bool {
        guard other.tags.count == tags.count, other.arms.count == arms.count else { return false }
        for i in tags.indices where abs(tags[i].minX - other.tags[i].minX) + abs(tags[i].minY - other.tags[i].minY) > 0.3 { return false }
        for i in arms.indices where abs(arms[i].x - other.arms[i].x) + abs(arms[i].y - other.arms[i].y) > 0.3 { return false }
        return true
    }
}

/// What the streaks are drawn in. White on Apple's pale sea needs deeper water around it to stand on: a soft
/// bloom under the front half of each streak, wide and faint, which reads as a glow and never as an edge.
/// A satellite picture's sea is dark already and takes a fainter, darker one (for the surf and the sand
/// bars near a shore); the dark map takes none.
enum SeaTone: Sendable {
    case paleMap, satellite, darkMap

    var ink: (CGFloat, CGFloat, CGFloat) { self == .darkMap ? (234 / 255, 246 / 255, 243 / 255) : (1, 1, 1) }
    var bloom: (red: CGFloat, green: CGFloat, blue: CGFloat, strength: CGFloat)? {
        switch self {
        case .paleMap: (22 / 255, 104 / 255, 138 / 255, 1.6)
        case .satellite: (0, 34 / 255, 46 / 255, 0.7)
        case .darkMap: nil
        }
    }
}

/// The wave map on the map: streaks that travel the paths the hour's swell takes to the shore, as a layer
/// over the ground.
///
/// The sums run away from the main thread (`SeaEngine`). The drawing is the graphics chip's (`SeaPainter`, a
/// `CAMetalLayer`): every streak is one smooth wedge, shaded point by point at the screen's own points, and a
/// frame is made for every frame of the display, in step with it, for where the map stands at that instant.
/// So nothing has to be moved or stretched to keep the streaks on the water under a finger, a streak's place
/// is never rounded to a whole point, and what the main thread does for a frame is look up a few hundred
/// streaks along their rays (a few tenths of a millisecond).
///
/// (Before, frames were pictures made at thirty a second on a queue of their own, each streak in four widths
/// and three strengths cut at the ray's own points. On a phone that read as blocks, and as stepping: the cuts
/// hopped along the ray as the streak passed, and every other frame of the display showed the last picture.)
///
/// The rays are followed for what the map shows and a little more. When the map is moved they are followed
/// on (`SeaRays.trace(keeping:)`), so no streak jumps. When it is pinched the streaks ride with the map, and
/// each time it has grown or shrunk by two fifths, and when it rests, new rays at the usual spacing come in
/// over the old ones in 0.35 s: a streak is as large and the streaks are as far apart on the screen whatever
/// the zoom. Another swell comes in the same way, and the one before goes on running while it fades.
@MainActor
final class SeaDrawing {
    private let engine: SeaEngine
    private let id: String
    private let latitude: Double
    private let painter: SeaPainter?

    private var field: SeaField?
    private var want: (swell: SeaSwell, high: Double)?
    private var solution: SeaSolution?
    private var solving: Task<Void, Never>?
    /// Zoom-14 pixels in a cell of the field, to tell where the rays lie.
    private var cell = 4.0
    private var tracer: Task<Void, Never>?

    /// A set of rays on the screen: where its streaks stand (`turn`, seconds of the swell's own time) and how
    /// far it has come in or gone out (`shown`, 0 to 1; it heads for 1 when it is the last, else for 0).
    private struct Running {
        var rays: SeaRays
        var turn: Double
        var shown: Double
    }
    private var sets: [Running] = []
    /// No swell is wanted: the last set goes out too.
    private var leaving = false
    private var stale = false
    private var link: CADisplayLink?
    private var spent = 0.0, drawn = 0, since = CACurrentMediaTime(), last = 0.0
    private var said = (streaks: 0, rays: 0)

    private(set) var projection = MapProjection(origin: .zero, k: 1)
    private var size = CGSize.zero
    /// A finger is on the map, or it is gliding: the rays are followed further around what is seen.
    var held = false
    var tone = SeaTone.paleMap { didSet { if tone != oldValue { draw() } } }
    /// Reduce Motion: one drawing, no travel.
    var still = false { didSet { if still != oldValue { pace(); draw() } } }
    /// The phone asks for less (`Power`): thirty frames a second.
    var sparing = false { didSet { if sparing != oldValue, let link { speed(link) } } }
    /// Whether the map is in sight and the app in front. Out of sight nothing is solved, followed or drawn.
    var running = false {
        didSet {
            guard running != oldValue else { return }
            Trace.log(running ? "sea in sight" : "sea out of sight")
            last = 0
            pace()
            if running { resume(); draw() }
        }
    }
    /// Where the labels and the arrows are: the streaks are thinned there. It eases to a new one, as they do.
    var quiet = SeaQuiet() {
        didSet {
            if quietNow == nil { quietNow = quiet }
            pace()
            draw()
        }
    }
    private var quietNow: SeaQuiet?
    /// Told when streaks come or go: the swell they are of.
    var shown: (SeaSwell?) -> Void = { _ in }

    /// The streaks of a new set of rays come in over this long.
    private static let fade = 0.35

    init(host: CALayer, engine: SeaEngine, id: String, latitude: Double) {
        self.engine = engine
        self.id = id
        self.latitude = latitude
        painter = SeaPainter(host: host)
        painter?.ready = { [weak self] in self?.draw() }
    }

    func stop() {
        solving?.cancel()
        tracer?.cancel()
        link?.invalidate()
        link = nil
    }

    // MARK: what to draw

    /// The swell of the hour the map is about; nil for an hour without waves.
    func show(_ swell: SeaSwell?, high: Double) {
        if let want, let swell, want.swell == swell, want.high == high { return }
        want = swell.map { ($0, high) }
        // the set that was going out is wanted again: it comes back from where it is
        if let swell, let now = sets.last, now.rays.swell == swell, now.rays.high == high { leaving = false; pace() }
        guard swell != nil else {
            solving?.cancel()
            clear()
            return
        }
        if running {
            resume()
        } else if !warmed {
            // A place opens with its map below the screen. Its first swell is worked out anyway, once the place
            // has slid in and stands still, so the streaks are there when the map is scrolled to; every later
            // one waits until the map is looked at.
            warmed = true
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
                if !running { resume(warming: true) }
            }
        }
    }

    private var warmed = false

    private func clear() {
        tracer?.cancel()
        tracer = nil
        solution = nil
        // an hour without waves: what is there goes out like any set that is replaced, it is not taken away
        leaving = true
        pace()
        shown(nil)
    }

    /// Gets what the wanted swell needs: the sea of the spot (once), then the swell over it, then its rays.
    private func resume(warming: Bool = false) {
        guard let want else { return }
        if let solution, solution.swell == want.swell {
            trace(warming: warming)
            return
        }
        solving?.cancel()
        let waits = !sets.isEmpty
        solving = Task { [engine, id, latitude] in
            if field == nil {
                guard let got = await engine.field(id, latitude: latitude) else { return }
                field = got
                cell = got.cell * pow(2, 14 - Double(got.z))
            }
            guard let field, !Task.isCancelled else { return }
            var solved = await engine.solved(id, want.swell)
            if solved == nil {
                // while a finger runs over the hours, only the hour it rests on is worked out
                if waits { try? await Task.sleep(for: .milliseconds(140)) }
                guard !Task.isCancelled, running || warming || sets.isEmpty else { return }
                solved = await engine.solution(id, field, want.swell)
            }
            guard let solved, !Task.isCancelled else { return }
            solution = solved
            trace(warming: warming)
        }
    }

    // MARK: where the map stands

    /// The map moved, or changed its size. `scale` is the screen's: drawn points a point.
    func moved(_ projection: MapProjection, size: CGSize, scale: CGFloat) {
        self.projection = projection
        self.size = size
        painter?.fit(size, scale: scale)
        // drawn again at once, for where the map stands now: the streaks never lag the ground under a finger
        draw()
        trace()
    }

    /// The rays the map needs now, if the ones it has do not do: another swell or height, the room around
    /// what is seen nearly used up (then the rays it has are followed on), or another zoom (then new ones
    /// come in over them).
    private func trace(warming: Bool = false) {
        guard running || warming, tracer == nil, let field, let solution, let want, solution.swell == want.swell,
              size.width > 1, size.height > 1, projection.zoom >= 11.99 else { return }
        let scale = projection.k * cell
        var frame = SeaFrame(scale: scale, left: -projection.origin.x, top: -projection.origin.y,
                             right: size.width - projection.origin.x, bottom: size.height - projection.origin.y,
                             more: held ? SeaRays.beyond + 72 : SeaRays.beyond)
        var keeping: SeaRays?
        if let now = sets.last, now.rays.swell == want.swell, now.rays.high == want.high {
            let have = now.rays.frame, zoom = scale / have.scale, off = max(zoom, 1 / zoom)
            // the room left around what the map shows, in screen points
            let room = min(frame.left / zoom - (have.left - have.more), frame.top / zoom - (have.top - have.more),
                           have.right + have.more - frame.right / zoom, have.bottom + have.more - frame.bottom / zoom) * zoom
            if off < 1.015 {
                if room >= 16 { return }
                // the same rays, followed on: laid out at the scale they have
                frame = SeaFrame(scale: have.scale, left: frame.left / zoom, top: frame.top / zoom, right: frame.right / zoom, bottom: frame.bottom / zoom, more: frame.more)
                keeping = now.rays
            } else if room >= 16, held ? off < 1.41 : false {
                return          // under a pinch the streaks ride with the map
            } else if room >= 0, now.shown < 1, off < 2 {
                return          // one set at a time comes in
            }
        }
        tracer = Task { [engine] in
            let made = await engine.rays(field, solution, frame: frame, high: want.high, keeping: keeping)
            tracer = nil
            guard !Task.isCancelled, self.field === field else { return }
            if let want = self.want, want.swell == made.swell, want.high == made.high { take(made, kept: keeping) }
            trace()         // the map may have gone on meanwhile
        }
    }

    private func take(_ made: SeaRays, kept: SeaRays?) {
        if let kept, let i = sets.lastIndex(where: { $0.rays === kept }) {
            sets[i].rays = made
        } else {
            // they start as the page's drawing stands under Reduce Motion: any moment is a good still
            sets.append(Running(rays: made, turn: 7.3 * made.pace(zoom: 1), shown: 0))
            leaving = false
            // (a set is dropped when it shows nothing: five at once would need a new swell every 90 ms)
            if sets.count > 5 { sets.removeFirst() }
        }
        pace()
        draw()
        shown(made.swell)
    }

    // MARK: frames

    private var settling: Bool {
        if leaving || sets.count > 1 || (sets.last.map { $0.shown < 1 } ?? false) { return true }
        if let quietNow, !quietNow.near(quiet) { return true }
        return false
    }

    /// The streaks move at every frame of the display, up to sixty a second, while the map is in sight. Under
    /// Reduce Motion they stand, and the clock only runs while a new set comes in or the labels move.
    private func pace() {
        let runs = running && !sets.isEmpty && (!still || settling)
        if runs, link == nil {
            let link = CADisplayLink(target: LinkTarget { [weak self] link in self?.tick(link) }, selector: #selector(LinkTarget.tick(_:)))
            speed(link)
            link.add(to: .main, forMode: .common)
            self.link = link
            last = 0
        } else if !runs, let link {
            link.invalidate()
            self.link = nil
        }
    }

    /// A streak moves a third of a point in a sixtieth of a second: more frames than that show nothing more.
    private func speed(_ link: CADisplayLink) {
        link.preferredFrameRateRange = sparing ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
                                               : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    }

    /// A frame of the display is coming: everything goes on by the time until it is shown, so the streaks
    /// move evenly whenever this is called.
    private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp, dt = last > 0 ? max(0, min(0.1, now - last)) : 0
        last = now
        // each set of rays goes on by its own clock; the last comes in, the others go out
        let coming = sets.last.map { $0.shown < 1 } ?? false
        for i in sets.indices {
            let zoom = projection.k * cell / sets[i].rays.frame.scale
            if !still { sets[i].turn += dt * sets[i].rays.pace(zoom: zoom) }
            sets[i].shown = i == sets.count - 1 && !leaving ? min(1, sets[i].shown + dt / Self.fade) : sets[i].shown - dt / Self.fade
        }
        // (the last one stays whatever it shows: on its first frame no time has passed yet)
        let newest = leaving ? -1 : sets.count - 1
        sets = sets.enumerated().filter { $0.offset == newest || $0.element.shown > 0 }.map(\.element)
        if sets.isEmpty { painter?.wipe() }
        // a set that has come in: if the map was pinched on meanwhile, the next one may follow now
        if let came = sets.last, came.shown >= 1, coming { trace() }
        if let from = quietNow { quietNow = from.near(quiet) ? quiet : from.toward(quiet, by: 1 - exp(-dt / 0.12)) }
        draw()
        pace()
    }

    private var due = false

    /// Draws what the map shows now: once, at the end of this turn of the main loop, whatever asked (the
    /// display's clock, the map moving, a new set of rays), and before the layer tree is handed over, so the
    /// frame goes out with the map's own.
    private func draw() {
        guard !due else { return }
        due = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                self?.due = false
                self?.paint()
            }
        }
    }

    private func paint() {
        guard running, let painter, !sets.isEmpty, size.width > 1 else { return }
        let began = CACurrentMediaTime()
        let streaks = painter.draw(sets.map { set in
            SeaPainter.Layer(rays: set.rays, turn: set.turn, zoom: projection.k * cell / set.rays.frame.scale, weight: SeaRays.step(0, 1, set.shown))
        }, origin: projection.origin, tone: tone, quiet: quietNow ?? quiet)
        spent += CACurrentMediaTime() - began
        drawn += 1
        said = (streaks, sets.last?.rays.rays.count ?? 0)
        let now = CACurrentMediaTime()
        if now - since >= 1 {       // once a second: how many frames of the sea there were, and what one cost this thread and the chip
            Trace.log("sea frames n=\(drawn) ms=\(String(format: "%.2f", spent / Double(max(1, drawn)) * 1000)) gpu=\(String(format: "%.2f", painter.chip() * 1000)) streaks=\(said.streaks) rays=\(said.rays) sets=\(sets.count)")
            spent = 0
            drawn = 0
            since = now
        }
    }
}

/// A display link keeps what it calls: this stands between, so the drawing can go when its map goes.
@MainActor
private final class LinkTarget: NSObject {
    let call: (CADisplayLink) -> Void
    init(_ call: @escaping (CADisplayLink) -> Void) { self.call = call }
    @objc func tick(_ link: CADisplayLink) { call(link) }
}

/// Draws the streaks with the graphics chip, into a layer of the screen's own points.
///
/// A streak is a ribbon along its tail: two corners at each of the points `SeaRays.wedges` gives, and one pair
/// ahead of the front for its round end. The chip shades every drawn point of it from how far the point is
/// from the streak's middle line and how far along the tail it lies: the wedge's width and strength are
/// smooth in both, with an edge one drawn point soft, and the bloom of deeper water under the front half is
/// a soft fall-off, not a stroke. So there is nothing to see of points or of steps, at any scale of screen.
///
/// A frame is given to the screen with the layer tree's own commit (`presentsWithTransaction`), so the
/// streaks and the map under them change in the same frame.
@MainActor
final class SeaPainter {
    struct Layer {
        let rays: SeaRays
        let turn: Double
        let zoom: Double
        let weight: Double
    }

    private let layer = CAMetalLayer()
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pipeline: MTLRenderPipelineState?
    /// Told when the chip's program is ready: the first frame can be drawn.
    var ready: () -> Void = {}

    /// What the chip reads of a frame, in three turns: the one it is drawing from is not written to.
    private var corners: [MTLBuffer?] = [nil, nil, nil]
    private var turn = 0
    private var order: MTLBuffer?
    private var room = 0
    private var veil: MTLTexture?
    private var veiled: (quiet: SeaQuiet, size: CGSize)?
    private var size = CGSize.zero
    private var scale: CGFloat = 1
    private var points: [Float] = []
    private var strength: [Float] = []
    private var took = (seconds: 0.0, frames: 0)

    /// Floats a corner: where it is (points of the map), how much of its set shows; then how far beside the
    /// middle line, how far ahead of the front, how far along the tail (0 its end, 1 the front), how strongly drawn.
    private static let stride = 7
    private static let sections = SeaRays.joints + 1

    private struct Facts {
        var size: SIMD2<Float>
        var origin: SIMD2<Float>
        var scale: Float
        var bloomed: Float
        var ink: SIMD3<Float>
        var bloom: SIMD3<Float>
        var veil: SIMD2<Float>
        var thin: Float
        var wide: Float
    }

    private static let program = """
    #include <metal_stdlib>
    using namespace metal;
    struct Facts { float2 size; float2 origin; float scale; float bloomed; float3 ink; float3 bloom; float2 veil; float thin; float wide; };
    struct Corner { float3 at [[attribute(0)]]; float4 more [[attribute(1)]]; };
    struct Seen { float4 position [[position]]; float2 at; float shown; float beside; float ahead; float along; float strong; };
    vertex Seen sea_corner(Corner in [[stage_in]], constant Facts &facts [[buffer(1)]]) {
        Seen out;
        out.position = float4(in.at.x / facts.size.x * 2 - 1, 1 - in.at.y / facts.size.y * 2, 0, 1);
        out.at = in.at.xy; out.shown = in.at.z;
        out.beside = in.more.x; out.ahead = in.more.y; out.along = in.more.z; out.strong = in.more.w;
        return out;
    }
    fragment float4 sea_point(Seen in [[stage_in]], constant Facts &facts [[buffer(1)]], texture2d<float> veil [[texture(0)]]) {
        constexpr sampler soft(filter::linear, address::clamp_to_edge);
        float f = saturate(in.along);
        // points from the streak's middle line, and round its front
        float d = length(float2(max(in.ahead, 0.0), in.beside));
        // the wedge: as wide as the page's widest piece over its front fifth, running out to a hair
        // (a streak that is going is narrower too: it shrinks as it fades)
        float half_wide = 0.5 * (facts.thin + (facts.wide - facts.thin) * pow(min(0.875, f + 0.06), 1.4)) * (0.6 + 0.4 * in.strong);
        float cover = saturate((half_wide - d) * facts.scale + 0.5);
        // how strongly it is drawn comes with the corner (`SeaRays.strength`): the streak and its bloom take the
        // same, so they come and go together, and both are nothing when it is nothing
        float streak = cover * (0.22 + 0.78 * pow(min(1.0, f + 0.125), 0.8)) * smoothstep(0.0, 0.12, f) * in.strong;
        // the bloom: deeper water out to some four points beyond the streak's edge, falling off evenly
        float glow = facts.bloomed * in.strong * smoothstep(0.3, 0.8, f)
            * (0.07 * smoothstep(0.0, 3.0, half_wide + 4.6 - d) + 0.12 * smoothstep(0.0, 2.4, half_wide + 2.6 - d));
        // thinned under the labels, along the arrows and round the pin, and out over the last points before the map's edge
        float2 edge = min(in.at, facts.size - in.at);
        float left = in.shown * veil.sample(soft, (in.at - facts.origin) / (2 * facts.veil) + 0.5).r
            * smoothstep(0.0, 9.0, edge.x) * smoothstep(0.0, 9.0, edge.y);
        streak *= left; glow *= left;
        return float4(facts.ink * streak + facts.bloom * glow * (1 - streak), streak + glow * (1 - streak));
    }
    """

    init?(host: CALayer) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = false
        layer.framebufferOnly = true
        // shown with the layer tree's own commit, so the streaks and the map under them change in one frame
        layer.presentsWithTransaction = true
        layer.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "frame": NSNull()]
        host.addSublayer(layer)
        device.makeLibrary(source: Self.program, options: nil) { [weak self] library, problem in
            guard let library else {
                Trace.log("sea program \(problem.map { String(describing: $0) } ?? "none")")
                return
            }
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "sea_corner")
            plan.fragmentFunction = library.makeFunction(name: "sea_point")
            let shape = MTLVertexDescriptor()
            shape.attributes[0].format = .float3
            shape.attributes[0].offset = 0
            shape.attributes[0].bufferIndex = 0
            shape.attributes[1].format = .float4
            shape.attributes[1].offset = 12
            shape.attributes[1].bufferIndex = 0
            shape.layouts[0].stride = Self.stride * 4
            plan.vertexDescriptor = shape
            // colours come times their alpha: laid over what is there
            let paint = plan.colorAttachments[0]!
            paint.pixelFormat = .bgra8Unorm
            paint.isBlendingEnabled = true
            paint.sourceRGBBlendFactor = .one
            paint.sourceAlphaBlendFactor = .one
            paint.destinationRGBBlendFactor = .oneMinusSourceAlpha
            paint.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            var made: MTLRenderPipelineState?
            do { made = try device.makeRenderPipelineState(descriptor: plan) } catch { Trace.log("sea program \(error)") }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.pipeline = made
                    self.ready()
                }
            }
        }
    }

    /// The layer lies on the whole map, a drawn point to each of the screen's.
    func fit(_ size: CGSize, scale: CGFloat) {
        guard size != self.size || scale != self.scale else { return }
        self.size = size
        self.scale = scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = CGRect(origin: .zero, size: size)
        layer.contentsScale = scale
        layer.drawableSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        CATransaction.commit()
    }

    /// Nothing on the layer.
    func wipe() {
        paint(streaks: 0, facts: nil)
    }

    /// Seconds of the chip's time a frame took, on average since it was last asked.
    func chip() -> Double {
        defer { took = (0, 0) }
        return took.frames > 0 ? took.seconds / Double(took.frames) : 0
    }

    /// How much of the drawing is left at each point around the place: little under a label, less along an
    /// arrow, none at the pin. A picture as wide and high as two maps with the place in its middle, a point to
    /// four of the screen's (nothing in it is sharper than that, and it is made again on every frame while the
    /// labels move, on the main thread).
    private func hush(_ quiet: SeaQuiet) {
        if let veiled, veiled.quiet == quiet, veiled.size == size, veil != nil { return }
        let wide = max(2, Int((size.width / 2).rounded(.up))), tall = max(2, Int((size.height / 2).rounded(.up)))
        if veil == nil || veil?.width != wide || veil?.height != tall {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: wide, height: tall, mipmapped: false)
            plan.usage = .shaderRead
            veil = device.makeTexture(descriptor: plan)
        }
        var v = [Float](repeating: 1, count: wide * tall)
        // a point of the picture, in points from the place
        let ox = Double(wide) * 2, oy = Double(tall) * 2
        func over(_ box: CGRect, _ f: (Double, Double) -> Double) {
            let i0 = max(0, Int(((Double(box.minX) + ox) / 4).rounded(.down))), i1 = min(wide, Int(((Double(box.maxX) + ox) / 4).rounded(.up)))
            let j0 = max(0, Int(((Double(box.minY) + oy) / 4).rounded(.down))), j1 = min(tall, Int(((Double(box.maxY) + oy) / 4).rounded(.up)))
            guard i1 > i0, j1 > j0 else { return }
            for j in j0..<j1 { for i in i0..<i1 { v[j * wide + i] *= Float(f(Double(4 * i + 2) - ox, Double(4 * j + 2) - oy)) } }
        }
        over(CGRect(x: -22, y: -22, width: 44, height: 44)) { px, py in
            SeaRays.step(1, 13, (px * px + py * py).squareRoot() - 8)
        }
        for tag in quiet.tags {
            let r = Double(tag.height) / 2, cx = Double(tag.midX), cy = Double(tag.midY), half = Double(tag.width) / 2 - r
            over(tag.insetBy(dx: -13, dy: -13)) { px, py in
                let dx = max(abs(px - cx) - half, 0), dy = abs(py - cy)
                return 0.1 + 0.9 * SeaRays.step(1, 12, (dx * dx + dy * dy).squareRoot() - r)
            }
        }
        for arm in quiet.arms {
            let t = Double(arm.x) * .pi / 180, ex = Double(arm.y) * sin(t), ey = -Double(arm.y) * cos(t), l2 = ex * ex + ey * ey
            guard l2 > 1 else { continue }
            over(CGRect(x: min(0, ex) - 15, y: min(0, ey) - 15, width: abs(ex) + 30, height: abs(ey) + 30)) { px, py in
                let u = max(0, min(1, (px * ex + py * ey) / l2))
                let qx = px - u * ex, qy = py - u * ey
                return 0.22 + 0.78 * SeaRays.step(1, 10, (qx * qx + qy * qy).squareRoot() - 4)
            }
        }
        let bytes = v.map { UInt8(max(0, min(255, $0 * 255))) }
        bytes.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                veil?.replace(region: MTLRegionMake2D(0, 0, wide, tall), mipmapLevel: 0, withBytes: base, bytesPerRow: wide)
            }
        }
        veiled = (quiet, size)
    }

    /// One frame: the streaks of every set where they stand, for a map whose place is at `origin`. Returns
    /// how many streaks of the last set have their front on the map.
    @discardableResult
    func draw(_ sets: [Layer], origin: CGPoint, tone: SeaTone, quiet: SeaQuiet) -> Int {
        guard pipeline != nil, size.width > 1, size.height > 1 else { return 0 }
        hush(quiet)
        let bloom = tone.bloom, reach = Float(SeaRays.wide / 2 + (bloom == nil ? 1.2 : 5.2))
        let joints = SeaRays.joints, sections = Self.sections, stride = Self.stride
        let ox = Double(origin.x), oy = Double(origin.y)
        // the streaks of every set, one set after the other
        var inside = 0
        var spans: [(set: Layer, streaks: Range<Int>)] = []
        points.removeAll(keepingCapacity: true)
        strength.removeAll(keepingCapacity: true)
        for (n, set) in sets.enumerated() where set.weight > 0.003 {
            let zoom = set.zoom, first = strength.count
            let fronts = set.rays.wedges(turn: set.turn, zoom: zoom, box: (-ox / zoom, -oy / zoom, (Double(size.width) - ox) / zoom, (Double(size.height) - oy) / zoom),
                                         points: &points, strength: &strength)
            if n == sets.count - 1 { inside = fronts }
            spans.append((set, first..<strength.count))
        }
        let streaks = strength.count
        var facts = Facts(size: SIMD2(Float(size.width), Float(size.height)), origin: SIMD2(Float(ox), Float(oy)), scale: Float(scale),
                          bloomed: Float(bloom?.strength ?? 0), ink: SIMD3(Float(tone.ink.0), Float(tone.ink.1), Float(tone.ink.2)),
                          bloom: SIMD3(Float(bloom?.red ?? 0), Float(bloom?.green ?? 0), Float(bloom?.blue ?? 0)),
                          veil: SIMD2(Float(veil?.width ?? 2) * 2, Float(veil?.height ?? 2) * 2), thin: Float(SeaRays.thin), wide: Float(SeaRays.wide))
        if streaks > 0 {
            // the corners in a buffer the chip is not reading, and the order to join them in (the same for every streak)
            if streaks > room {
                room = max(512, streaks * 3 / 2)
                corners = (0..<3).map { _ in device.makeBuffer(length: room * sections * 2 * stride * 4, options: .storageModeShared) }
                var join: [UInt32] = []
                join.reserveCapacity(room * joints * 6)
                for s in 0..<room {
                    for c in 0..<joints {
                        let i = UInt32(s * sections * 2 + c * 2)
                        join.append(contentsOf: [i, i + 1, i + 2, i + 1, i + 3, i + 2])
                    }
                }
                order = join.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
            }
            turn = (turn + 1) % 3
            // written where the chip reads them: some thirty thousand numbers a frame, each of which was put into a list
            // and copied from there before
            if let to = corners[turn]?.contents().bindMemory(to: Float.self, capacity: room * sections * 2 * stride) {
                points.withUnsafeBufferPointer { points in
                    var at = 0
                    @inline(__always) func corner(_ x: Float, _ y: Float, _ shown: Float, _ beside: Float, _ ahead: Float, _ along: Float, _ strong: Float) {
                        to[at] = x; to[at + 1] = y; to[at + 2] = shown
                        to[at + 3] = beside; to[at + 4] = ahead; to[at + 5] = along; to[at + 6] = strong
                        at += stride
                    }
                    for span in spans {
                        let shown = Float(span.set.weight), fx = Float(ox), fy = Float(oy), fz = Float(span.set.zoom)
                        for s in span.streaks {
                            let base = s * joints * 2, strong = strength[s]
                            var tx: Float = 1, ty: Float = 0
                            for j in -1..<joints {
                                // the pair ahead of the front (j of -1) stands at the front, pushed on along the streak
                                let k = max(0, j)
                                let x = fx + points[base + 2 * k] * fz, y = fy + points[base + 2 * k + 1] * fz
                                // which way the streak runs here: from the point behind to the point ahead
                                let a = min(joints - 1, k + 1), b = max(0, k - 1)
                                let dx = points[base + 2 * b] - points[base + 2 * a], dy = points[base + 2 * b + 1] - points[base + 2 * a + 1], l = (dx * dx + dy * dy).squareRoot()
                                if l > 1e-4 { tx = dx / l; ty = dy / l }
                                let ahead: Float = j < 0 ? reach : 0, along = 1 - Float(k) / Float(joints - 1)
                                let cx = x + tx * ahead, cy = y + ty * ahead
                                corner(cx - ty * reach, cy + tx * reach, shown, -reach, ahead, along, strong)
                                corner(cx + ty * reach, cy - tx * reach, shown, reach, ahead, along, strong)
                            }
                        }
                    }
                }
            }
        }
        paint(streaks: streaks, facts: &facts)
        return inside
    }

    private func paint(streaks: Int, facts: UnsafePointer<Facts>?) {
        guard size.width > 1, layer.drawableSize.width > 1, let drawable = layer.nextDrawable(), let work = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let coder = work.makeRenderCommandEncoder(descriptor: pass) else { return }
        if streaks > 0, let facts, let pipeline, let corners = corners[turn], let order, let veil {
            coder.setRenderPipelineState(pipeline)
            coder.setVertexBuffer(corners, offset: 0, index: 0)
            coder.setVertexBytes(facts, length: MemoryLayout<Facts>.stride, index: 1)
            coder.setFragmentBytes(facts, length: MemoryLayout<Facts>.stride, index: 1)
            coder.setFragmentTexture(veil, index: 0)
            coder.drawIndexedPrimitives(type: .triangle, indexCount: streaks * SeaRays.joints * 6, indexType: .uint32, indexBuffer: order, indexBufferOffset: 0)
        }
        coder.endEncoding()
        if Trace.on {       // only the record wants to know what the chip spent: told of every frame, the main thread was woken once more for each
            work.addCompletedHandler { [weak self] done in
                let seconds = done.gpuEndTime - done.gpuStartTime
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, seconds > 0 else { return }
                        self.took.seconds += seconds
                        self.took.frames += 1
                    }
                }
            }
        }
        // given to the screen with this turn's changes of the layer tree
        work.commit()
        work.waitUntilScheduled()
        drawable.present()
    }
}

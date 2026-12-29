import Metal
import SwiftUI

/// The two waves at the foot of the day card, drawn by the graphics chip: the same waves `SceneDrawing.sea` draws, for a
/// fraction of the work. Drawn as a SwiftUI canvas, every one of their sixty pictures a second had the whole screen
/// asked what had changed; here a frame is a handful of numbers handed to the chip, which works the waves out itself.
///
/// It keeps its own clock (`SceneClock`), and that only runs while the waves do.
struct WaveSheet: UIViewRepresentable {
    let tween: SceneTween
    let clock: SceneClock
    /// Whether the waves move. Standing still they are drawn once more when the day or the size changes.
    let runs: Bool
    let sparing: Bool

    /// Whether this phone's chip can draw them, and its program is there. It is made once, when the app starts; a card
    /// that opens before has the canvas.
    @MainActor static var ready: Bool { WaveProgram.shared.pipeline != nil }

    func makeUIView(context: Context) -> WaveSheetView { WaveSheetView(clock: clock) }

    func updateUIView(_ view: WaveSheetView, context: Context) {
        view.tween = tween
        view.sparing = sparing
        view.runs = runs
        if !runs { view.draw() }
    }

    static func dismantleUIView(_ view: WaveSheetView, coordinator: ()) { view.runs = false }
}

/// The chip's program for the waves.
@MainActor
final class WaveProgram {
    static let shared = WaveProgram()
    let device = MTLCreateSystemDefaultDevice()
    private(set) var queue: MTLCommandQueue?
    private(set) var pipeline: MTLRenderPipelineState?
    private var asked = false

    /// What the program is told of a frame.
    struct Facts {
        /// The sheet's width and height in points, drawn points to a point, and how many waves lie across it.
        var size: SIMD2<Float> = .zero
        var scale: Float = 1
        var turns: Float = 0
        /// For the back and the front wave: its level and its height in points, and the phases of its three parts.
        var level: SIMD2<Float> = .zero
        var amp: SIMD2<Float> = .zero
        var chop: Float = 0
        var swell: SIMD2<Float> = .zero
        var bump: SIMD2<Float> = .zero
        var ripple: SIMD2<Float> = .zero
        var back: SIMD4<Float> = .zero
        var front: SIMD4<Float> = .zero
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Facts { float2 size; float scale; float turns; float2 level; float2 amp; float chop; float2 swell; float2 bump; float2 ripple; float4 back; float4 front; };
    vertex float4 wave_corner(uint n [[vertex_id]]) { return float4(n == 1 ? 3.0 : -1.0, n == 2 ? 3.0 : -1.0, 0, 1); }
    // how much of a drawn point lies under a wave's edge: its distance to the edge, in drawn points
    static float under(float2 at, float t, float per, float level, float amp, float chop, float swell, float bump, float ripple, float scale) {
        float a = t + swell, b = t * 4.3 + bump, c = t * 7.1 + ripple;
        float y = level - amp * (sin(a) + chop * (0.1 * sin(b) + 0.06 * sin(c)));
        float slope = amp * per * (cos(a) + chop * (0.43 * cos(b) + 0.426 * cos(c)));
        return saturate((at.y - y) * scale / sqrt(1 + slope * slope) + 0.5);
    }
    fragment float4 wave_point(float4 place [[position]], constant Facts &facts [[buffer(0)]]) {
        float2 at = place.xy / facts.scale;
        float per = facts.turns * 2 * M_PI_F / facts.size.x, t = at.x * per;
        float far = under(at, t, per, facts.level.x, facts.amp.x, facts.chop, facts.swell.x, facts.bump.x, facts.ripple.x, facts.scale);
        float near = under(at, t, per, facts.level.y, facts.amp.y, facts.chop, facts.swell.y, facts.bump.y, facts.ripple.y, facts.scale);
        float4 back = facts.back * far;
        return facts.front * near + back * (1 - near);
    }
    """

    /// Makes the program, away from the main thread. Asked for when the app starts.
    func make() {
        guard !asked, let device else { return }
        asked = true
        queue = device.makeCommandQueue()
        device.makeLibrary(source: Self.source, options: nil) { library, problem in
            guard let library else { return Trace.log("wave program \(problem.map { String(describing: $0) } ?? "none")") }
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "wave_corner")
            plan.fragmentFunction = library.makeFunction(name: "wave_point")
            plan.colorAttachments[0].pixelFormat = .bgra8Unorm
            var made: MTLRenderPipelineState?
            do { made = try device.makeRenderPipelineState(descriptor: plan) } catch { Trace.log("wave program \(error)") }
            DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.pipeline = made } }
        }
    }
}

final class WaveSheetView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metal: CAMetalLayer { layer as! CAMetalLayer }

    private let clock: SceneClock
    private var link: CADisplayLink?
    var tween = SceneTween()
    var sparing = false { didSet { if sparing != oldValue, let link { speed(link) } } }
    var runs = false { didSet { if runs != oldValue { pace() } } }

    init(clock: SceneClock) {
        self.clock = clock
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        isOpaque = false
        metal.device = WaveProgram.shared.device
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)       // the numbers of the colours are what they are everywhere else
        metal.framebufferOnly = true
        metal.isOpaque = false
    }

    required init?(coder: NSCoder) { fatalError("made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let drawn = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard drawn.width > 1, drawn.height > 1, metal.drawableSize != drawn || metal.contentsScale != scale else { return }
        metal.contentsScale = scale
        metal.drawableSize = drawn
        draw(whole: true)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        pace()
        if link == nil { draw() }
    }

    private func pace() {
        if runs, window != nil, link == nil {
            let link = CADisplayLink(target: self, selector: #selector(tick))
            speed(link)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !runs || window == nil {
            link?.invalidate()
            link = nil
        }
    }

    private func speed(_ link: CADisplayLink) {
        link.preferredFrameRateRange = sparing ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
                                               : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    }

    /// A frame of the display is coming: the waves stand where they are when it is shown, so they roll evenly.
    @objc private func tick(_ link: CADisplayLink) { draw(ahead: link.targetTimestamp - CACurrentMediaTime()) }

    /// Draws the waves where they stand `ahead` seconds from now. `whole` waits for the picture, so that a sheet that has
    /// just been laid out is not empty on the frame it comes with.
    func draw(ahead: Double = 0, whole: Bool = false) {
        guard window != nil, UIApplication.shared.applicationState != .background, metal.drawableSize.width > 1, let program = WaveProgram.shared.pipeline, let queue = WaveProgram.shared.queue,
              let drawable = metal.nextDrawable(), let work = queue.makeCommandBuffer() else { return }
        let now = Date.timeIntervalSinceReferenceDate + ahead
        var facts = Self.facts(tween.value(at: now), size: bounds.size, scale: metal.contentsScale, time: clock.time(at: now))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let coder = work.makeRenderCommandEncoder(descriptor: pass) else { return }
        coder.setRenderPipelineState(program)
        coder.setFragmentBytes(&facts, length: MemoryLayout<WaveProgram.Facts>.stride, index: 0)
        coder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        coder.endEncoding()
        metal.presentsWithTransaction = whole
        if whole {
            work.commit()
            work.waitUntilScheduled()
            drawable.present()
        } else {
            work.present(drawable)
            work.commit()
        }
    }

    /// The numbers of `SceneDrawing.sea` for a frame: the same levels, heights, speeds and phases.
    static func facts(_ v: SceneValues, size: CGSize, scale: CGFloat, time: Double) -> WaveProgram.Facts {
        let unit = Double(SceneDrawing.seaBand) / 120, top = Double(size.height - SceneDrawing.seaBand)
        let clock = time.truncatingRemainder(dividingBy: 3_600), whole = 2 * Double.pi
        func phase(_ times: Double, _ seconds: Double, _ start: Double) -> Float { Float((clock / seconds * whole * times + start).truncatingRemainder(dividingBy: whole)) }
        func color(_ hex: UInt32) -> SIMD4<Float> { SIMD4(Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255, 1) }
        var facts = WaveProgram.Facts()
        facts.size = SIMD2(Float(size.width), Float(size.height))
        facts.scale = Float(scale)
        facts.turns = Float(max(2, v.waves * min(1, Double(size.width) / 760)))
        facts.level = SIMD2(Float(top + 62 * unit), Float(top + 78 * unit))
        facts.amp = SIMD2(Float(v.amp * 0.7 * unit), Float(v.amp * unit))
        facts.chop = Float(v.chop)
        facts.swell = SIMD2(phase(1, 7.5, 1.3), phase(1, 4.5, 0))
        facts.bump = SIMD2(phase(2, 7.5, 3.9), phase(2, 4.5, 0))
        facts.ripple = SIMD2(phase(3, 7.5, 1.7), phase(3, 4.5, 1.7))
        facts.back = color(0x3B727B)
        facts.front = color(0x18343F)
        return facts
    }
}

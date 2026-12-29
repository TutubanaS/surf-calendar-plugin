import SwiftUI
import UIKit

/// What falls and what drifts on the day card: rain, snow, and the mist between the ranges. Each drop, each flake and
/// each bank of mist is one small picture that Core Animation moves along its line, over and over. The app draws
/// them once and then does nothing: as a canvas the whole card was drawn anew sixty times a second for as long as it
/// snowed. (`PaperWaves` moves its sheets the same way.)
struct FallSheet: UIViewRepresentable {
    struct Weather: Equatable {
        var rain = false
        var snow = false
        /// The flakes are blown further to the side.
        var windy = false
        var none: Bool { !rain && !snow }
    }

    let weather: Weather
    /// The colour of the rain.
    let ink: UInt32
    /// Everything stands where it is: under a sheet, out of sight, under Reduce Motion.
    let held: Bool

    func makeUIView(context: Context) -> FallView { FallView(ink: UIColor(Color(hex: ink))) }

    func updateUIView(_ view: FallView, context: Context) {
        view.weather = weather
        view.held = held
    }
}

extension CALayer {
    /// Stops this layer's own clock where it is, or lets it go on from there: what is animated in it stands still
    /// meanwhile and has not jumped when it moves again.
    func stand(still: Bool) {
        let now = convertTime(CACurrentMediaTime(), from: nil)
        if still, speed != 0 {
            speed = 0
            timeOffset = now
        } else if !still, speed == 0 {
            speed = 1
            timeOffset = 0
            beginTime = 0
            beginTime = convertTime(CACurrentMediaTime(), from: nil) - now
        }
    }
}

final class FallView: UIView {
    /// One drop or flake: where it starts across the card (1 is the card's width), how near it is (0 far, 1 near),
    /// the seconds it takes to fall, and how far it is on its way at the start.
    struct Drop {
        let x: Double, depth: Double, period: Double, delay: Double
    }

    static let raindrops: [Drop] = {
        var random = Lehmer(seed: 7)
        return (0..<54).map { _ in
            let depth = random.next()
            let x = random.next() * 1.12
            return Drop(x: x, depth: depth, period: 1.25 - depth * 0.6, delay: random.next() * 1.3)
        }
    }()

    static let snowflakes: [Drop] = {
        var random = Lehmer(seed: 11)
        return (0..<70).map { _ in
            let near = random.next()
            let x = random.next() * 1.15 - 0.05
            return Drop(x: x, depth: near, period: 7 - near * 3.4, delay: random.next() * 7)
        }
    }()

    private let ink: UIColor
    /// What falls now. The one before lies under it until it has faded away.
    private var falling: CALayer?
    private var shown = FallSheet.Weather()
    private var laid = CGSize.zero

    var weather = FallSheet.Weather() { didSet { if weather != oldValue { setNeedsLayout() } } }
    var held = false { didSet { if held != oldValue { layer.sublayers?.forEach { $0.stand(still: held) } } } }

    init(ink: UIColor) {
        self.ink = ink
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1, weather != shown || bounds.size != laid else { return }
        let first = laid == .zero, same = weather == shown
        shown = weather
        laid = bounds.size
        let old = falling
        falling = nil
        if !weather.none {
            let new = CALayer()
            new.frame = bounds
            Trace.time("fall rain=\(shown.rain) snow=\(shown.snow)") { fill(new) }
            layer.addSublayer(new)
            if held { new.stand(still: true) }
            falling = new
            // another day's weather comes in over the one that goes, in the time the rest of the card takes to turn
            if !first, !same, !held { fade(new, from: 0, to: 1) }
        }
        guard let old else { return }
        if same || held { return old.removeFromSuperlayer() }
        CATransaction.begin()
        CATransaction.setCompletionBlock { old.removeFromSuperlayer() }
        fade(old, from: old.presentation()?.opacity ?? 1, to: 0)
        CATransaction.commit()
    }

    /// Back in a window, from another tab say: a layer that was away may have lost its animations.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let falling else { return }
        falling.sublayers = nil
        fill(falling)
    }

    private func fade(_ layer: CALayer, from: Float, to: Float) {
        CATransaction.begin()
        defer { CATransaction.commit() }
        CATransaction.setDisableActions(true)
        layer.opacity = to
        let turn = CABasicAnimation(keyPath: "opacity")
        turn.fromValue = from
        turn.toValue = to
        turn.duration = SceneTween.duration
        turn.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(turn, forKey: "fade")
    }

    private func fill(_ sky: CALayer) {
        let size = sky.bounds.size, clock = CACurrentMediaTime()
        CATransaction.begin()
        defer { CATransaction.commit() }
        CATransaction.setDisableActions(true)
        func fall(_ drop: Drop, _ picture: UIImage?, _ strength: Double, size box: CGSize, from: CGPoint, to: CGPoint) {
            let one = CALayer()
            one.contents = picture?.cgImage
            one.opacity = Float(strength)
            one.bounds = CGRect(origin: .zero, size: box)
            one.position = from
            let way = CABasicAnimation(keyPath: "position")
            way.fromValue = from
            way.toValue = to
            way.duration = drop.period
            way.timeOffset = (clock + drop.delay).truncatingRemainder(dividingBy: drop.period)
            way.repeatCount = .infinity
            way.isRemovedOnCompletion = false           // it goes on when the app comes back
            way.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            one.add(way, forKey: "fall")
            sky.addSublayer(one)
        }
        if shown.snow {
            // near flakes are larger and faster; the wind blows them all to the left
            let way = size.height + 24, drift = shown.windy ? 160.0 : 40, picture = flake
            for flake in Self.snowflakes {
                let across = 2 + flake.depth * 4, r = across / 2
                let start = CGPoint(x: flake.x * size.width + r, y: -16 + r)
                fall(flake, picture, 0.45 + flake.depth * 0.5, size: CGSize(width: across, height: across),
                     from: start, to: CGPoint(x: start.x - drift, y: start.y + way))
            }
        }
        if shown.rain {
            // near drops are long, dark and fast; far ones short, faint and slow
            let way = size.height + 40
            for (index, drop) in Self.raindrops.enumerated() {
                let length = 9 + drop.depth * 20, box = Self.box(drop)
                let start = CGPoint(x: drop.x * size.width - length * 0.095, y: -32 + length / 2)
                fall(drop, streaks[index], 0.1 + drop.depth * 0.3, size: box,
                     from: start, to: CGPoint(x: start.x - 74, y: start.y + way))
            }
        }
    }

    private func picture(_ box: CGSize, _ draw: () -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = traitCollection.displayScale
        return UIGraphicsImageRenderer(size: box, format: format).image { _ in draw() }
    }

    /// The largest flake: the others are it, smaller.
    private lazy var flake = picture(CGSize(width: 6, height: 6)) {
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 6, height: 6)).fill()
    }

    /// The drops, each a stroke that leans the way it falls.
    private lazy var streaks = Self.raindrops.map { drop in
        let box = Self.box(drop)
        return picture(box) {
            let line = UIBezierPath()
            line.move(to: CGPoint(x: box.width - 1, y: 1))
            line.addLine(to: CGPoint(x: 1, y: box.height - 1))
            line.lineWidth = 1.5
            line.lineCapStyle = .round
            ink.setStroke()
            line.stroke()
        }
    }

    private static func box(_ drop: Drop) -> CGSize {
        let length = 9 + drop.depth * 20
        return CGSize(width: length * 0.19 + 2, height: length + 2)
    }
}

/// Two banks of mist that drift across the range, thick in the middle and gone at their edges. They lie between the
/// far range and the middle one.
struct MistSheet: UIViewRepresentable {
    /// 0 clear, 0.5 mist, 1 fog.
    let thick: Double
    let held: Bool

    func makeUIView(context: Context) -> MistView { MistView(thick) }

    func updateUIView(_ view: MistView, context: Context) {
        view.thick = thick
        view.held = held
    }
}

final class MistView: UIView {
    /// How far down the range's drawing a bank lies and how high it is, in the drawing's units, and the seconds it
    /// takes from one side to the other.
    private struct Bank {
        let y: Double, height: Double, sway: Double, pace: Double
        let layer = CALayer()
    }
    private let banks = [Bank(y: 70, height: 46, sway: 90, pace: 10), Bank(y: 104, height: 40, sway: -90, pace: 13)]
    private var laid = CGSize.zero

    var thick: Double {
        didSet {
            guard thick != oldValue else { return }
            if thick > 0 { pace() }
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in self?.pace() }
            CATransaction.setAnimationDuration(held ? 0 : SceneTween.duration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            for bank in banks { bank.layer.opacity = Float(thick) }
            CATransaction.commit()
        }
    }
    var held = false { didSet { if held != oldValue { pace() } } }

    /// On a clear day there is nothing to drift: a bank that nobody sees would still have the screen made anew for it.
    private func pace() { banks.forEach { $0.layer.stand(still: held || thick == 0) } }

    init(_ thick: Double) {
        self.thick = thick
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        for bank in banks {
            bank.layer.contents = Self.bank
            bank.layer.opacity = Float(thick)
            layer.addSublayer(bank.layer)
        }
    }

    required init?(coder: NSCoder) { fatalError("made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.size != laid else { return }
        laid = bounds.size
        drift()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, laid != .zero { drift() }
    }

    private func drift() {
        let fit = SceneDrawing.fit(laid), scale = fit.a, clock = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bank in banks {
            bank.layer.frame = CGRect(x: -300, y: bank.y - bank.height * 0.45, width: 1_800, height: bank.height * 1.9).applying(fit)
            let sway = CABasicAnimation(keyPath: "transform.translation.x")
            sway.fromValue = -bank.sway * scale
            sway.toValue = bank.sway * scale
            sway.duration = bank.pace
            sway.autoreverses = true
            sway.timingFunction = CAMediaTimingFunction(controlPoints: 0.364, 0, 0.636, 1)       // a sine from one end to the other
            sway.timeOffset = (clock + bank.pace / 2).truncatingRemainder(dividingBy: bank.pace * 2)
            sway.repeatCount = .infinity
            sway.isRemovedOnCompletion = false
            sway.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            bank.layer.add(sway, forKey: "sway")
        }
        CATransaction.commit()
        pace()
    }

    /// The bank itself: white, at full strength along its middle, gone at every edge.
    private static let bank: CGImage? = {
        let wide = 360, high = 48
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let points = context.data?.bindMemory(to: UInt8.self, capacity: wide * high * 4) else { return nil }
        for y in 0..<high {
            let middle = 1 - abs((Double(y) + 0.5) / Double(high) * 2 - 1)
            for x in 0..<wide {
                let along = (Double(x) + 0.5) / Double(wide), strength = middle * min(1, along * 3, (1 - along) * 3), at = (y * wide + x) * 4
                points[at] = UInt8(243 * strength)
                points[at + 1] = UInt8(245 * strength)
                points[at + 2] = UInt8(249 * strength)
                points[at + 3] = UInt8(255 * strength)
            }
        }
        return context.makeImage()
    }()
}

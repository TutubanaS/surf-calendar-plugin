import SwiftUI
import UIKit

/// Two sheets of paper, the front one in the colour of the page: the photograph of a place ends in them. At the
/// sea they are cut as waves that drift past each other, each rising and sinking by a hair. On the mountain they
/// are two ranges of straight-edged peaks (the page's `paperRidge`), snow on the higher ones at the back, which only
/// slide by, as slowly as the ranges of the day card.
///
/// The drift is Core Animation's: each sheet is drawn once, as a picture, and the system moves it, so it costs the
/// main thread nothing while the page scrolls or slides in. A sheet moves by one wave, or one
/// range, and starts again, which cannot be seen, and where it is hangs on the clock alone: stopped and set going again it has not jumped.
struct PaperWaves: UIViewRepresentable {
    let world: World
    /// The colours of the front sheet and of the one behind it.
    let ground: Color
    let behind: Color
    /// Off while nobody sees them, and under Reduce Motion.
    let drifting: Bool
    /// They stand still where they are, and go on from there: under a sheet, and while the phone saves power.
    var held = false

    static let height: CGFloat = 36

    func makeUIView(context: Context) -> PaperWavesView { PaperWavesView(world) }

    func updateUIView(_ view: PaperWavesView, context: Context) {
        view.paint(front: ground.resolve(in: context.environment).cgColor, back: behind.resolve(in: context.environment).cgColor,
                   snow: Color(light: 0xF4F8FF, dark: 0xC3D0EA).resolve(in: context.environment).cgColor)
        view.drifting = drifting
        view.held = held
    }
}

final class PaperWavesView: UIView {
    /// One sheet: how long its waves are, how far down their troughs lie, and how it moves.
    struct Sheet {
        let length: CGFloat
        var trough: CGFloat = 0
        /// The corners of a range instead of a wave, over one length of it from its left end on.
        var ridge: [CGPoint] = []
        /// How far down the snow on its peaks lies.
        var snow: CGFloat?
        /// Seconds for one wave, and which way: 1 is to the right.
        let pace: Double
        let way: CGFloat
        /// Seconds for one rise; a mountain has none.
        var rise: Double?
        let shade: Float
    }

    static let crest: CGFloat = 11
    /// How far a sheet rises and sinks from where it lies.
    static let lift: CGFloat = 1.2
    static let sheets = [Sheet(length: 190, trough: 14.5, pace: 15, way: -1, rise: 3.7, shade: 0.28),
                         Sheet(length: 210, trough: 28, pace: 21, way: 1, rise: 5.1, shade: 0.22)]
    static let ranges = [Sheet(length: 660, ridge: ridge([(0, 28), (70, 12), (118, 21), (190, 0), (262, 20), (318, 10), (380, 24), (470, 5), (540, 20), (610, -3), (700, 20), (752, 12), (820, 25), (905, 7)]),
                               snow: 13, pace: 95, way: -1, shade: 0.28),
                         Sheet(length: 660, ridge: ridge([(0, 32), (95, 17), (150, 25), (235, 9), (330, 29), (420, 19), (480, 27), (575, 6), (680, 30), (765, 15), (830, 25), (900, 18)]),
                               pace: 65, way: -1, shade: 0.22)]

    /// A range by the page's numbers, 1000 to its length, brought to this one's length and height.
    private static func ridge(_ corners: [(CGFloat, CGFloat)]) -> [CGPoint] { corners.map { CGPoint(x: $0.0 * 0.66, y: $0.1 * 0.9 + 4) } }

    private let sheets: [Sheet]
    private let layers: [CAShapeLayer]
    /// The snow on the sheet at the back: a part of its picture.
    private let caps = CAShapeLayer()
    private var wide: CGFloat = 0

    var drifting = false {
        didSet { if drifting != oldValue { drift() } }
    }

    var held = false {
        didSet {
            if held != oldValue { layers.forEach { $0.stand(still: held) } }
        }
    }

    init(_ world: World) {
        sheets = world == .ski ? Self.ranges : Self.sheets
        layers = sheets.map { _ in CAShapeLayer() }
        super.init(frame: .zero)
        clipsToBounds = true
        isUserInteractionEnabled = false
        for (sheet, paper) in zip(sheets, layers) {
            paper.anchorPoint = .zero
            paper.shadowColor = UIColor.black.cgColor
            paper.shadowOpacity = sheet.shade
            paper.shadowRadius = 2.5
            paper.shadowOffset = CGSize(width: 0, height: -1)
            paper.shouldRasterize = true        // the sheet with its shadow is one picture, moved as it is
            layer.addSublayer(paper)
        }
        layers[0].addSublayer(caps)
    }

    required init?(coder: NSCoder) { fatalError("made in code") }

    func paint(front: CGColor, back: CGColor, snow: CGColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layers[0].fillColor = back
        layers[1].fillColor = front
        caps.fillColor = snow
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.width != wide else { return }
        wide = bounds.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (sheet, paper) in zip(sheets, layers) {
            // one wave longer than the screen at least, so it can move by one and still reach both sides
            let waves = Int((wide / sheet.length).rounded(.up)) + 1
            paper.bounds = CGRect(x: 0, y: 0, width: CGFloat(waves) * sheet.length, height: bounds.height + 12)
            paper.position = CGPoint(x: sheet.way > 0 ? -sheet.length : 0, y: 0)
            paper.path = sheet.ridge.isEmpty ? Self.cut(sheet, waves: waves, down: bounds.height + 12) : Self.range(sheet, times: waves, down: bounds.height + 12)
            if let line = sheet.snow { caps.path = Self.caps(sheet, times: waves, down: line) }
            paper.rasterizationScale = traitCollection.displayScale
        }
        CATransaction.commit()
        drift()
    }

    /// Back on screen, from another tab say: a view that was away may have lost its animations.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { drift() }
    }

    /// The upper edge of a sheet, as the day card draws its sea: flat troughs, rounded crests.
    static func cut(_ sheet: Sheet, waves: Int, down: CGFloat) -> CGPath {
        let path = CGMutablePath(), low = sheet.trough, high = sheet.trough - crest, long = sheet.length
        path.move(to: CGPoint(x: 0, y: low))
        for wave in 0..<waves {
            let x = CGFloat(wave) * long
            path.addCurve(to: CGPoint(x: x + long * 0.5, y: high), control1: CGPoint(x: x + long * 0.18, y: low), control2: CGPoint(x: x + long * 0.32, y: high))
            path.addCurve(to: CGPoint(x: x + long, y: low), control1: CGPoint(x: x + long * 0.68, y: high), control2: CGPoint(x: x + long * 0.82, y: low))
        }
        path.addLine(to: CGPoint(x: CGFloat(waves) * long, y: down))
        path.addLine(to: CGPoint(x: 0, y: down))
        path.closeSubpath()
        return path
    }

    /// A range from one end of the sheet to the other.
    private static func corners(_ sheet: Sheet, times: Int) -> [CGPoint] {
        (0...times).flatMap { time in sheet.ridge.map { CGPoint(x: $0.x + CGFloat(time) * sheet.length, y: $0.y) } }
    }

    static func range(_ sheet: Sheet, times: Int, down: CGFloat) -> CGPath {
        let path = CGMutablePath(), corners = corners(sheet, times: times)
        path.move(to: CGPoint(x: 0, y: down))
        corners.forEach { path.addLine(to: $0) }
        path.addLine(to: CGPoint(x: corners.last?.x ?? 0, y: down))
        path.closeSubpath()
        return path
    }

    /// Snow on the peaks that reach above the snow line, with a ragged lower edge.
    static func caps(_ sheet: Sheet, times: Int, down line: CGFloat) -> CGPath {
        let path = CGMutablePath(), all = corners(sheet, times: times)
        for index in all.indices.dropFirst().dropLast() {
            let peak = all[index], left = all[index - 1], right = all[index + 1], high = line - peak.y
            guard high > 0, left.y > peak.y, right.y > peak.y else { continue }
            func on(_ foot: CGPoint, _ deep: CGFloat) -> CGPoint { CGPoint(x: peak.x + (foot.x - peak.x) * deep / (foot.y - peak.y), y: peak.y + deep) }
            path.addLines(between: [peak, on(right, high), CGPoint(x: peak.x + 4, y: peak.y + high * 0.7), CGPoint(x: peak.x - 2, y: peak.y + high * 1.15),
                                    CGPoint(x: peak.x - 8, y: peak.y + high * 0.75), on(left, high * 0.95)])
            path.closeSubpath()
        }
        return path
    }

    private func drift() {
        guard wide > 0 else { return }
        for (sheet, paper) in zip(sheets, layers) {
            guard drifting else {
                paper.removeAllAnimations()
                continue
            }
            let clock = CACurrentMediaTime()
            let along = CABasicAnimation(keyPath: "transform.translation.x")
            along.fromValue = 0
            along.toValue = sheet.way * sheet.length
            along.duration = sheet.pace
            along.timeOffset = clock.truncatingRemainder(dividingBy: sheet.pace)
            var moves = [("along", along)]
            if let rise = sheet.rise {
                let up = CABasicAnimation(keyPath: "transform.translation.y")
                up.fromValue = -Self.lift
                up.toValue = Self.lift
                up.duration = rise
                up.autoreverses = true
                up.timeOffset = clock.truncatingRemainder(dividingBy: rise * 2)
                up.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                moves.append(("up", up))
            }
            for (name, move) in moves {
                // a fifth of a point in a sixtieth of a second: a screen that can show 120 pictures a second need not
                move.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                move.repeatCount = .infinity
                move.isRemovedOnCompletion = false       // it goes on where it was when the app comes back
                paper.add(move, forKey: name)
            }
        }
    }
}

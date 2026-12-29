import Foundation

/// The drawing of a board in its book, from the numbers `docs/design/boards.js` gives it: `drawing()`, `wide()` and
/// `warmth()` of that file, in its own coordinates (360 by 232). From above the nose lies on the left; under it the
/// board from the side. `BoardBookTests` holds every point to the page's drawing.
struct BoardPlan: Equatable, Sendable {
    /// Length, width and thickness in metres, and the shape: how full the nose is, how much the bottom curves.
    struct Size: Equatable, Sendable, Decodable {
        let l: Double
        let w: Double
        let t: Double
        let tail: String
        let nose: Double
        let rock: Double
        let fins: Int
    }

    static let canvas = CGSize(width: 360, height: 232)
    /// The middle line of the board from above, and the line it lies on from the side.
    static let middle = 84.0, floor = 188.0

    let size: Size
    private let k: Double

    init(_ size: Size) {
        self.size = size
        k = 312 / size.l
    }

    // MARK: the outline

    /// How wide the board is on its way from the nose (0) to the tail (1), 1 at its widest: a full nose is an arc, a
    /// narrow one runs to a point.
    func wide(_ t: Double) -> Double {
        let back = min(1, max(0, (t - 0.52) / 0.48)), front = max(0, 1 - t / 0.52)
        if t < 0.52 { return pow(max(0, 1 - pow(front, 2.15)), 1 / (1 + 1.25 * max(0, size.nose - 0.5) / 0.4)) }
        if size.tail == "round" { return pow(max(0, 1 - pow(back, 2.5)), 1 / 1.9) }
        let ends: [String: Double] = ["pin": 0.05, "squash": 0.5, "swallow": 0.66], end = ends[size.tail] ?? 1
        return 1 + (end - 1) * pow(back, size.tail == "pin" ? 1.9 : 2.5)
    }

    func x(_ t: Double) -> Double { 24 + 312 * t }
    func half(_ t: Double) -> Double { size.w / 2 * k * wide(t) }

    private static let steps = 60

    /// From above: along one side to the tail, into the notch of a swallow tail, and back along the other.
    var outline: [CGPoint] {
        let along = (0...Self.steps).map { 0.5 - 0.5 * cos(.pi * Double($0) / Double(Self.steps)) }
        let up = along.map { CGPoint(x: x($0), y: Self.middle - half($0)) }
        let down = along.reversed().map { CGPoint(x: x($0), y: Self.middle + half($0)) }
        return up + (size.tail == "swallow" ? [CGPoint(x: x(0.915), y: Self.middle)] : []) + down
    }

    /// How far the bottom has risen from the floor.
    func rocker(_ t: Double) -> Double {
        let a = 0.5 - t
        return size.rock * k * (pow(min(1, max(0, (a - 0.08) / 0.42)), 2.3) + 0.38 * pow(min(1, max(0, (-a - 0.1) / 0.4)), 2))
    }

    private func thick(_ t: Double) -> Double {
        size.t * k * pow(max(0, sin(.pi * min(1, max(0, 0.03 + 0.94 * t)))), 0.55)
    }

    /// From the side: the deck from nose to tail, the bottom back.
    var side: [CGPoint] {
        let along = (0...Self.steps).map { Double($0) / Double(Self.steps) }
        return along.map { CGPoint(x: x($0), y: Self.floor - rocker($0) - thick($0)) }
            + along.reversed().map { CGPoint(x: x($0), y: Self.floor - rocker($0)) }
    }

    /// The middle line has a mark for every foot of length.
    var feet: [Double] {
        (1...).lazy.map { Double($0) }.prefix { $0 * 0.3048 < size.l }.map { x($0 * 0.3048 / size.l) }
    }

    // MARK: the fins

    /// Where along the board a fin stands, to which side (-1 to 1), and how long it is, in metres.
    private var fins: [(at: Double, side: Double, long: Double)] {
        switch size.fins {
        case 1: [(0.87, 0, 0.23)]
        case 2: [(0.86, -0.62, 0.16), (0.86, 0.62, 0.16)]
        default: [(0.82, -0.68, 0.115), (0.82, 0.68, 0.115), (0.915, 0, 0.115)]
        }
    }

    /// From above, each as start, control, end, control: two arcs and back to the start.
    var finsAbove: [[CGPoint]] {
        fins.map { fin in
            let at = x(fin.at), y = Self.middle + fin.side * half(fin.at), w = fin.long * k * 0.5, a = fin.side * 1.6
            return [CGPoint(x: at - w, y: y + a * 1.6), CGPoint(x: at, y: y - 2.4), CGPoint(x: at + w, y: y - a * 0.6), CGPoint(x: at, y: y + 2.4)]
        }
    }

    /// From the side, those on this side: a start and two curves of two controls and an end.
    var finsBeside: [[CGPoint]] {
        fins.filter { $0.side >= 0 }.map { fin in
            let w = fin.long * k, a = x(fin.at) - w / 2, y = Self.floor - rocker(fin.at)
            func p(_ dx: Double, _ dy: Double) -> CGPoint { CGPoint(x: a + w * dx, y: y + w * dy) }
            return [p(0, 0), p(0.3, 0.45), p(0.7, 0.95), p(1.25, 1), p(0.95, 0.6), p(0.85, 0.3), CGPoint(x: a + w * 0.9, y: y - 1)]
        }
    }

    // MARK: the numbers on it

    /// A numbered part: where its number stands, where its line leaves it, and the point on the board it means.
    struct Mark: Equatable, Sendable {
        let number: CGPoint
        let from: CGPoint
        let to: CGPoint
    }

    /// Nothing for a part this drawing has no place for.
    func mark(_ part: String) -> Mark? {
        let place: (x: Double, y: Double, ax: Double, ay: Double)
        switch part {
        case "nose": place = (x(0.07), 18, x(0.07), Self.middle - half(0.07))
        case "rail": place = (x(0.45), 18, x(0.45), Self.middle - half(0.45))
        case "tail": place = (x(0.955), 18, x(0.955), Self.middle - half(0.955))
        case "fins": place = (x(0.85), 150, x(0.85), Self.middle + (size.fins == 1 ? 2 : 0.62 * half(0.85)))
        case "rocker": place = (x(0.12), 214, x(0.08), Self.floor - rocker(0.08))
        default: return nil
        }
        return Mark(number: CGPoint(x: place.x, y: place.y), from: CGPoint(x: place.x, y: place.y + (place.ay > place.y ? 10 : -10)),
                    to: CGPoint(x: place.ax, y: place.ay))
    }

    // MARK: the weight on it

    /// What presses on the board: the body, the front or the back foot; where between nose (0) and tail (1), to which
    /// side (-1 the toes' edge, 1 the heels'), how hard (0 to 1).
    struct Press: Equatable, Sendable {
        let kind: String
        let at: Double
        let side: Double
        let force: Double

        var body: Bool { kind == "b" }
    }

    struct Colour: Equatable, Sendable {
        var r, g, b: Double

        init(_ hex: UInt32) {
            r = Double((hex >> 16) & 0xFF) / 255
            g = Double((hex >> 8) & 0xFF) / 255
            b = Double(hex & 0xFF) / 255
        }

        init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    }

    /// A warm spot: an ellipse, and its colours from the middle (at 0, 0.3, 0.6 and 1 of the way out).
    struct Warmth: Equatable, Sendable {
        let centre: CGPoint
        let radii: CGSize
        let colours: [Colour]
    }

    static let ramp: [(at: Double, share: Double)] = [(0, 1), (0.3, 0.95), (0.6, 0.7), (1, 0)]

    func warmth(_ press: Press) -> Warmth {
        let m = press.force, grow = k * (0.75 + 0.35 * m)
        return Warmth(centre: CGPoint(x: x(press.at), y: Self.middle + press.side * half(press.at)),
                      radii: CGSize(width: (press.body ? 0.4 : 0.27) * grow, height: (press.body ? 0.24 : 0.25) * grow),
                      colours: [Colour(m > 0.85 ? 0xE8432E : m > 0.6 ? 0xF2762E : 0xF5B23C),
                                Colour(m > 0.85 ? 0xF2762E : m > 0.6 ? 0xF5A33A : 0xEFCB52), Colour(0xEED65C), Colour(0x7CCB9A)])
    }

    /// A foot on the board: an ellipse turned by so many degrees. Feet beside each other point to the nose.
    struct Foot: Equatable, Sendable {
        let centre: CGPoint
        let radii: CGSize
        let turn: Double
    }

    /// Nothing for the body, which lies on the board without a mark.
    func feet(_ all: [Press]) -> [Foot?] {
        let abreast = all.count > 1 && all[0].at == all[1].at, l = 0.135 * k, w = 0.05 * k
        return all.map { press in
            guard !press.body else { return nil }
            return Foot(centre: CGPoint(x: x(press.at), y: Self.middle + press.side * half(press.at) * (abreast ? 1 : 0.35)),
                        radii: abreast ? CGSize(width: l, height: w) : CGSize(width: w, height: l),
                        turn: abreast ? 0 : press.kind == "f" ? -18 : -4)
        }
    }

    // MARK: its measures

    /// "5′8″"
    static func feet(_ metres: Double) -> String {
        let inches = Num.int(metres / 0.0254)
        return "\(inches / 12)′\(inches % 12)″"
    }

    /// "21¾″"
    static func inch(_ metres: Double) -> String {
        let quarters = Num.int(metres / 0.0254 * 4)
        return "\(quarters / 4)\(["", "¼", "½", "¾"][quarters % 4])″"
    }

    /// "173 cm", "6.4 cm"
    static func centimetres(_ metres: Double) -> String {
        let cm = metres * 100
        let tenths = String(format: "%.1f", cm)
        let number = metres < 0.2 ? (tenths.hasSuffix(".0") ? String(tenths.dropLast(2)) : tenths) : String(format: "%.0f", cm)
        return tr("\(number) cm")
    }
}

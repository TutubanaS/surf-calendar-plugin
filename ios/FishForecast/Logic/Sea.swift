import Foundation

// The wave map: how the swell of an hour bends and wraps on its way in. A port of the page's own
// (`seaUnpack`, `seaSolve`, `seaAt`, `seaRays` and `seaComet` in `docs/index.html`), and held to its numbers by
// `SeaTests`: change the two together.
//
// `docs/sea/<spot>.json` (`sea_field` in `tools/coast.py`) is a grid of sea, land and walls around the spot.
// On it this works out
// - when each crest gets where: the eikonal equation |grad T| = 1 / speed, solved by sweeping the grid. The
//   speed is the wave's own for its period and the depth under it, so the crests turn towards shallow water
//   (refraction), and the first arrival goes around the end of a wall (which is what diffraction looks like);
// - how much of the height gets where: rays from every direction the swell is spread over (Goda's cos^2s: a wind
//   sea comes from a wide fan, a far swell from a narrow one) are followed over the sea floor, and where they lie
//   close together there is much of it. A headland's shoal turns them into the bay behind it; a wall or a coast
//   stops them.
// The depths are EMODnet's, about 115 m apart (`tools/depth.py` puts them in the file), no deeper than 50 m; beside
// the land, where that is too coarse, those of a sandy beach in balance (Dean: 0.1 x^(2/3) metres at x metres from it).
//
// Nothing here knows of a screen: the numbers are kept as the page keeps them (32-bit, worked on in 64-bit),
// so the two agree to the last digits that matter.

/// What `sea_field` writes for a spot.
struct SeaFile: Decodable, Sendable {
    /// The web-map zoom the grid is laid out in, and how many of its pixels a cell is across.
    let z: Int
    let cell: Double
    let w: Int
    let h: Int
    /// The grid along its rows as run lengths: "." sea, "#" land, "=" wall, each with its length in base 36.
    let runs: String
    /// The coastline and the walls as lines in cells (x, y, x, y, … from the grid's top left corner).
    /// OpenStreetMap keeps the sea on a coastline's right.
    let shore: [[Double]]?
    let walls: [[Double]]?
    /// The chart's depths, one sign for five cells either way: n stands for n x n / 20 metres, 0 for a place the chart
    /// takes for land. A file from before they were in it has none.
    let deep: String?
}

/// Where a number does not exist: no crest gets there.
let seaNever: Float = 1e30

/// The sea around a spot, unpacked: what is water, how deep it is guessed to be, and the coastline itself.
final class SeaField: Sendable {
    let w: Int
    let h: Int
    let z: Int
    /// Web-map pixels of zoom `z` in a cell, and metres in a cell at the spot's latitude.
    let cell: Double
    let cm: Double
    /// 0 sea, 1 land, 2 wall.
    let mask: [UInt8]
    /// Metres of water: the chart's, and beside the land a sandy beach's.
    let depth: [Float]
    /// Cells to the nearest land.
    let dist: [Float]
    /// The coastline as segments (ax, ay, bx, by in cells), with the segment before and after each on its line.
    let seg: [Double]
    let prev: [Int32]
    let next: [Int32]
    /// Breakwaters that are drawn as areas: closed lines.
    let moles: [[Double]]
    /// Which segments pass through which part of the grid, so the nearest one is found without asking all.
    private let buckets: [[Int32]]
    private let across: Int
    private let down: Int
    private static let bucket = 8.0

    init(_ file: SeaFile, latitude: Double) {
        let w = max(2, file.w), h = max(2, file.h)
        self.w = w
        self.h = h
        z = file.z
        cell = file.cell
        let cm = file.cell * 156543.03392 * cos(latitude * .pi / 180) / pow(2, Double(file.z))
        self.cm = cm

        var mask = [UInt8](repeating: 0, count: w * h)
        var at = 0, kind: UInt8 = 0, length = 0, any = false
        func run() {
            if any, kind != 0, at < mask.count {
                for i in at..<min(mask.count, at + length) { mask[i] = kind }
            }
            if any { at += length }
        }
        for byte in file.runs.utf8 {
            switch byte {
            case UInt8(ascii: "."), UInt8(ascii: "#"), UInt8(ascii: "="):
                run()
                kind = byte == UInt8(ascii: ".") ? 0 : byte == UInt8(ascii: "#") ? 1 : 2
                length = 0
                any = true
            case UInt8(ascii: "0")...UInt8(ascii: "9"):
                length = length * 36 + Int(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "z"):
                length = length * 36 + Int(byte - UInt8(ascii: "a")) + 10
            default:
                break
            }
        }
        run()
        self.mask = mask

        // metres to the nearest land (a wall has deep water beside it): two passes, 1 for a step and 1.414 for a diagonal one
        var dist = [Float](repeating: seaNever, count: w * h)
        var depth = [Float](repeating: 0, count: w * h)
        dist.withUnsafeMutableBufferPointer { dist in
            for i in 0..<w * h where mask[i] == 1 { dist[i] = 0 }
            func relax(_ i: Int, _ x: Int, _ y: Int, _ dx: Int, _ dy: Int, _ step: Double) {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, nx < w, ny >= 0, ny < h else { return }
                let v = Double(dist[ny * w + nx]) + step
                if v < Double(dist[i]) { dist[i] = Float(v) }
            }
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x
                    relax(i, x, y, -1, 0, 1); relax(i, x, y, 0, -1, 1); relax(i, x, y, -1, -1, 1.414); relax(i, x, y, 1, -1, 1.414)
                }
            }
            for y in stride(from: h - 1, through: 0, by: -1) {
                for x in stride(from: w - 1, through: 0, by: -1) {
                    let i = y * w + x
                    relax(i, x, y, 1, 0, 1); relax(i, x, y, 0, 1, 1); relax(i, x, y, 1, 1, 1.414); relax(i, x, y, -1, 1, 1.414)
                }
            }
            let N = 5, cw = w / N, ch = h / N
            let chart: [Float]? = (file.deep.map { $0.utf8.count == cw * ch } ?? false) && cw > 1 && ch > 1 ? file.deep?.utf8.map { c in
                let n = Double(c < 58 ? Int(c) - 48 : c > 96 ? Int(c) - 87 : Int(c) - 29)
                return Float(n * n / 20)
            } : nil
            guard let chart else {
                for i in 0..<w * h { depth[i] = Float(min(20, 0.1 * pow(Double(dist[i]) * cm, 2.0 / 3.0)) + 0.3) }
                return
            }
            // the chart between the middles of its places, from the ones that are water
            func charted(_ x: Int, _ y: Int) -> Double {
                let gx = max(0, min(Double(cw) - 1.001, (Double(x) + 0.5) / Double(N) - 0.5)), gy = max(0, min(Double(ch) - 1.001, (Double(y) + 0.5) / Double(N) - 0.5))
                let i = Int(gx), k = Int(gy), a = gx - Double(i), b = gy - Double(k), o = k * cw + i
                var sum = 0.0, wet = 0.0
                func add(_ v: Float, _ part: Double) {
                    if v > 0 { sum += Double(v) * part; wet += part }
                }
                add(chart[o], (1 - a) * (1 - b)); add(chart[o + 1], a * (1 - b)); add(chart[o + cw], (1 - a) * b); add(chart[o + cw + 1], a * b)
                return wet > 0.25 ? sum / wet : 0
            }
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x, m = Double(dist[i]) * cm, sand = 0.1 * pow(m, 2.0 / 3.0)
                    let c = mask[i] == 1 ? 0 : charted(x, y), share = c > 0 ? max(0, min(1, (m - 100) / 300)) : 0
                    depth[i] = Float(min(50, min(20, sand) * (1 - share) + c * share) + 0.3)
                }
            }
        }
        self.depth = depth
        self.dist = dist

        // the coast and the walls as they are drawn on the map (in cells): the sea's edge is cut along them, not along the grid
        var seg: [Double] = [], prev: [Int32] = [], next: [Int32] = []
        for line in file.shore ?? [] {
            let first = seg.count / 4, n = line.count / 2 - 1
            guard n >= 1 else { continue }
            let ring = n > 2 && line[0] == line[2 * n] && line[1] == line[2 * n + 1]
            for i in 0..<n {
                seg += [line[2 * i], line[2 * i + 1], line[2 * i + 2], line[2 * i + 3]]
                prev.append(Int32(i > 0 ? first + i - 1 : ring ? first + n - 1 : -1))
                next.append(Int32(i < n - 1 ? first + i + 1 : ring ? first : -1))
            }
        }
        self.seg = seg
        self.prev = prev
        self.next = next
        moles = (file.walls ?? []).filter { $0.count > 6 && $0[0] == $0[$0.count - 2] && $0[1] == $0[$0.count - 1] }

        let across = Int((Double(w) / Self.bucket).rounded(.up)), down = Int((Double(h) / Self.bucket).rounded(.up))
        var buckets = [[Int32]](repeating: [], count: across * down)
        for i in 0..<seg.count / 4 {
            let ax = seg[4 * i], ay = seg[4 * i + 1], bx = seg[4 * i + 2], by = seg[4 * i + 3]
            let x0 = max(0, min(across - 1, Int((min(ax, bx) / Self.bucket).rounded(.down)))), x1 = max(0, min(across - 1, Int((max(ax, bx) / Self.bucket).rounded(.down))))
            let y0 = max(0, min(down - 1, Int((min(ay, by) / Self.bucket).rounded(.down)))), y1 = max(0, min(down - 1, Int((max(ay, by) / Self.bucket).rounded(.down))))
            for y in y0...y1 { for x in x0...x1 { buckets[y * across + x].append(Int32(i)) } }
        }
        self.buckets = buckets
        self.across = across
        self.down = down
    }

    private func right(_ i: Int, _ px: Double, _ py: Double) -> Bool {
        (seg[4 * i + 2] - seg[4 * i]) * (py - seg[4 * i + 1]) - (seg[4 * i + 3] - seg[4 * i + 1]) * (px - seg[4 * i]) > 0
    }

    /// Cells from a point of the grid to the nearest coastline: more than zero at sea, less on land; nil for a
    /// field without a coastline. OpenStreetMap keeps the sea on its right, and at a corner both sides that
    /// meet there have a say: around the tip of a spit the sea is right of either, in the corner of a bay
    /// right of both (`tools/coast.py`'s rule).
    ///
    /// The page asks the segments its map shows; this asks all of the field, nearest first, so a point gets
    /// one answer wherever the map stands.
    func shore(_ px: Double, _ py: Double) -> Double? {
        guard !prev.isEmpty else { return nil }
        var best = 1e18, bi = -1, bu = 0.0
        let cx = max(0, min(across - 1, Int((px / Self.bucket).rounded(.down)))), cy = max(0, min(down - 1, Int((py / Self.bucket).rounded(.down))))
        seg.withUnsafeBufferPointer { seg in
            var ring = 0
            while ring <= max(across, down) {
                let y0 = cy - ring, y1 = cy + ring, x0 = cx - ring, x1 = cx + ring
                func ask(_ x: Int, _ y: Int) {
                    guard x >= 0, y >= 0, x < across, y < down else { return }
                    for raw in buckets[y * across + x] {
                        let i = Int(raw)
                        let ax = seg[4 * i], ay = seg[4 * i + 1], ex = seg[4 * i + 2] - ax, ey = seg[4 * i + 3] - ay, l2 = ex * ex + ey * ey
                        let u = l2 > 0 ? max(0, min(1, ((px - ax) * ex + (py - ay) * ey) / l2)) : 0
                        let dx = px - ax - u * ex, dy = py - ay - u * ey, d = dx * dx + dy * dy
                        // of two that are as near (the corner where they meet), the first on the line, as the page has it
                        if d < best || (d == best && i < bi) { best = d; bi = i; bu = u }
                    }
                }
                // a ring around the point's own part of the grid: its top and bottom rows whole, of the rows between only the ends
                for x in x0...x1 {
                    ask(x, y0)
                    if ring > 0 { ask(x, y1) }
                }
                if ring > 0 {
                    for y in (y0 + 1)..<y1 {
                        ask(x0, y)
                        ask(x1, y)
                    }
                }
                // whatever lies further out is at least this far away
                if bi >= 0, best.squareRoot() < Double(ring) * Self.bucket { break }
                ring += 1
            }
        }
        guard bi >= 0 else { return nil }
        var sea = right(bi, px, py)
        let other = bu <= 0 ? Int(prev[bi]) : bu >= 1 ? Int(next[bi]) : -1
        if other >= 0 {
            let a = bu <= 0 ? other : bi, b = bu <= 0 ? bi : other
            let turn = (seg[4 * a + 2] - seg[4 * a]) * (seg[4 * b + 3] - seg[4 * b + 1]) - (seg[4 * a + 3] - seg[4 * a + 1]) * (seg[4 * b + 2] - seg[4 * b])
            // (y runs down here: a right turn is positive)
            sea = turn > 0 ? right(a, px, py) && right(b, px, py) : right(a, px, py) || right(b, px, py)
        }
        return sea ? best.squareRoot() : -best.squareRoot()
    }

    /// Inside a breakwater that is drawn as an area: cells to its edge, else nothing.
    func mole(_ px: Double, _ py: Double) -> Double {
        for m in moles {
            var inside = false, d = 1e18
            var i = 0
            while i + 3 < m.count {
                let ax = m[i], ay = m[i + 1], bx = m[i + 2], by = m[i + 3]
                if (ay > py) != (by > py), px < ax + (py - ay) / (by - ay) * (bx - ax) { inside.toggle() }
                let ex = bx - ax, ey = by - ay, l2 = ex * ex + ey * ey
                let u = l2 > 0 ? max(0, min(1, ((px - ax) * ex + (py - ay) * ey) / l2)) : 0
                let qx = px - ax - u * ex, qy = py - ay - u * ey
                d = min(d, (qx * qx + qy * qy).squareRoot())
                i += 2
            }
            if inside { return d }
        }
        return 0
    }
}

/// The swell an hour's wave map is worked out for: its direction to 5 degrees and its period to a second,
/// which is as fine as the picture can tell them apart, so the hours of a day share a few of these.
struct SeaSwell: Hashable, Sendable {
    /// Where it comes from, in degrees.
    let direction: Int
    /// Seconds between two crests.
    let period: Int

    init(direction: Int, period: Int) {
        self.direction = direction
        self.period = period
    }

    /// The swell of an hour, as the page rounds it; nil for an hour without waves.
    init?(direction: Double, period: Double, height: Double) {
        guard period > 0, height > 0, direction.isFinite else { return nil }
        self.direction = ((Int((direction / 5).rounded(.toNearestOrAwayFromZero)) * 5) % 360 + 360) % 360
        self.period = max(3, min(20, Int((period + 0.5).rounded(.down))))
    }
}

/// One swell over one field: when its crests arrive, and how much of its height.
final class SeaSolution: Sendable {
    /// The heights are worked out on every fourth cell, on the middle of the grid.
    static let step = 4, across = 120, down = 64

    let swell: SeaSwell
    /// Seconds until a crest that enters the field gets to each cell; carried a few cells into the land, so a
    /// point beside the shore reads between whole cells like any other. `seaNever` deep inside the land.
    let arrival: [Float]
    /// The share of the swell's height that arrives, on the coarse grid: 1 at sea, up to 1.4 where a shoal gathers it.
    let share: [Float]
    /// The wave's speed over deep water, metres a second.
    let speed: Double

    init(swell: SeaSwell, arrival: [Float], share: [Float], speed: Double) {
        self.swell = swell
        self.arrival = arrival
        self.share = share
        self.speed = speed
    }

    /// Solves a swell over a field. `stop` is asked now and then: a solution nobody waits for any more is given up.
    static func solve(_ field: SeaField, _ swell: SeaSwell, stop: () -> Bool = { false }) -> SeaSolution? {
        let w = field.w, h = field.h, cm = field.cm, per = Double(swell.period), dir = Double(swell.direction)
        let L0 = 9.81 * per * per / (2 * .pi)
        var cost = [Float](repeating: 0, count: w * h), speed = [Float](repeating: 0, count: w * h)
        var T = [Float](repeating: seaNever, count: w * h)
        var fixed = [UInt8](repeating: 0, count: w * h)
        var cmax = 0.0
        let never = Double(seaNever)
        var given = false

        field.mask.withUnsafeBufferPointer { mask in
            field.depth.withUnsafeBufferPointer { depth in
                cost.withUnsafeMutableBufferPointer { cost in
                    speed.withUnsafeMutableBufferPointer { speed in
                        T.withUnsafeMutableBufferPointer { T in
                            fixed.withUnsafeMutableBufferPointer { fixed in
                                for i in 0..<w * h where mask[i] == 0 {
                                    // Fenton and McKee's wavelength, over the period
                                    speed[i] = Float(L0 * pow(tanh(pow(2 * .pi * Double(depth[i]) / L0, 0.75)), 2.0 / 3.0) / per)
                                    cost[i] = Float(cm / Double(speed[i]))
                                    if Double(speed[i]) > cmax { cmax = Double(speed[i]) }
                                }
                                // the swell comes in as straight crests over the deep water at the edges it enters by
                                let a = dir * .pi / 180, px = -sin(a), py = cos(a)
                                func enter(_ x: Int, _ y: Int) {
                                    let i = y * w + x
                                    if mask[i] == 0, Double(speed[i]) >= 0.97 * cmax {
                                        T[i] = Float((Double(x) * px + Double(y) * py) * cm / cmax)
                                        fixed[i] = 1
                                    }
                                }
                                for y in 0..<h {
                                    if px > 0.05 { enter(0, y) }
                                    if px < -0.05 { enter(w - 1, y) }
                                }
                                for x in 0..<w {
                                    if py > 0.05 { enter(x, 0) }
                                    if py < -0.05 { enter(x, h - 1) }
                                }
                                func sweep(_ xa: Int, _ dx: Int, _ dy: Int) -> Double {
                                    var moved = 0.0
                                    var y = dy > 0 ? 0 : h - 1
                                    while y >= 0, y < h {
                                        var x = xa
                                        for _ in 0..<w {
                                            let i = y * w + x
                                            defer { x += dx }
                                            if mask[i] != 0 || fixed[i] != 0 { continue }
                                            let u = min(x > 0 ? T[i - 1] : seaNever, x < w - 1 ? T[i + 1] : seaNever)
                                            let v = min(y > 0 ? T[i - w] : seaNever, y < h - 1 ? T[i + w] : seaNever)
                                            let lo = Double(min(u, v)), hi = Double(max(u, v))
                                            if lo >= never { continue }
                                            let f = Double(cost[i])
                                            let t = hi - lo >= f ? lo + f : (lo + hi + (2 * f * f - (hi - lo) * (hi - lo)).squareRoot()) / 2
                                            let was = Double(T[i])
                                            if t < was - 1e-3 {
                                                moved = max(moved, was >= never ? 1 : was - t)
                                                T[i] = Float(t)
                                            }
                                        }
                                        y += dy
                                    }
                                    return moved
                                }
                                for _ in 0..<24 {
                                    if stop() { given = true; return }
                                    let moved = max(sweep(0, 1, 1), sweep(w - 1, -1, 1), sweep(w - 1, -1, -1), sweep(0, 1, -1))
                                    if moved < 0.05 { break }
                                }
                            }
                        }
                    }
                }
            }
        }
        if given || stop() { return nil }

        // Heights. For each of the directions the swell is spread over, rays `gap` cells apart come in over the field,
        // turned by the depth on their way, and each leaves on every coarse cell the length it runs there: where rays
        // lie as they set out that adds up to the whole of the swell's energy, where they are drawn together to more,
        // where they thin out to less.
        let KS = step, KW = across, KH = down, gap = 2.0, stride = 2.0
        let spread = per < 7.5 ? 10.0 : per < 10.5 ? 25.0 : 75.0
        var fan: [(angle: Double, weight: Double)] = []
        var total = 0.0
        for j in -9...9 {
            let weight = pow(cos(Double(j) * 7.5 * .pi / 360), 2 * spread)
            if weight > 1e-3 {
                fan.append(((dir + Double(j) * 7.5) * .pi / 180, weight))
                total += weight
            }
        }
        let x0 = w / 2 - KW * KS / 2, y0 = h / 2 - KH * KS / 2, half = (Double(w) * Double(w) + Double(h) * Double(h)).squareRoot() / 2
        var E = [Float](repeating: 0, count: KW * KH)
        field.mask.withUnsafeBufferPointer { mask in
            speed.withUnsafeBufferPointer { speed in
                E.withUnsafeMutableBufferPointer { E in
                    func follow(_ fromX: Double, _ fromY: Double, _ alongX: Double, _ alongY: Double, _ ink: Double) {
                        var x = fromX, y = fromY, ux = alongX, uy = alongY, inside = false
                        for _ in 0..<1400 {
                            if x >= 1, y >= 1, x < Double(w - 1), y < Double(h - 1) {
                                let c = Int(y) * w + Int(x)
                                if mask[c] != 0 { return }
                                inside = true
                                // (land beside a ray does not turn it)
                                let v = Double(speed[c])
                                func beside(_ i: Int) -> Double { speed[i] > 0 ? Double(speed[i]) : v }
                                let gx = beside(c + 1) - beside(c - 1), gy = beside(c + w) - beside(c - w)
                                let turn = (uy * gx - ux * gy) * stride / (2 * v)
                                let nx = ux - uy * turn, ny = uy + ux * turn, l = (nx * nx + ny * ny).squareRoot()
                                ux = nx / l
                                uy = ny / l
                                let i = Int(((x - Double(x0)) / Double(KS)).rounded(.down)), j = Int(((y - Double(y0)) / Double(KS)).rounded(.down))
                                if i >= 0, j >= 0, i < KW, j < KH { E[j * KW + i] = Float(Double(E[j * KW + i]) + ink) }
                            } else if inside {
                                return
                            }
                            x += ux * stride
                            y += uy * stride
                        }
                    }
                    for ray in fan {
                        if stop() { given = true; return }
                        let ux = -sin(ray.angle), uy = cos(ray.angle), ink = ray.weight / total * gap * stride / Double(KS * KS)
                        var o = -half
                        while o < half {
                            follow(Double(w) / 2 - ux * half - uy * o, Double(h) / 2 - uy * half + ux * o, ux, uy, ink)
                            o += gap
                        }
                    }
                    for j in 0..<KH {
                        for i in 0..<KW {
                            let cx = x0 + KS * i + 2, cy = y0 + KS * j + 2
                            if cx >= 0, cy >= 0, cx < w, cy < h, mask[cy * w + cx] != 0 { E[j * KW + i] = -1 }
                        }
                    }
                }
            }
        }
        if given || stop() { return nil }
        // a wave bends about a wavelength into a shadow: soften its edge by that much
        let r = max(1, min(3, Int((cmax * per / (2 * Double(KS) * cm) + 0.5).rounded(.down))))
        var B = [Float](repeating: 0, count: E.count), K = [Float](repeating: 0, count: E.count)
        for pass in 0..<2 {
            for j in 0..<KH {
                for i in 0..<KW {
                    var sum = 0.0, n = 0.0
                    for k in -r...r {
                        let ii = pass == 1 ? i : i + k, jj = pass == 1 ? j + k : j
                        if ii >= 0, ii < KW, jj >= 0, jj < KH, E[jj * KW + ii] >= 0 {
                            sum += Double(pass == 1 ? B[jj * KW + ii] : E[jj * KW + ii])
                            n += 1
                        }
                    }
                    let value = Float(n > 0 ? sum / n : 0)
                    if pass == 1 { K[j * KW + i] = value } else { B[j * KW + i] = value }
                }
            }
        }
        for i in K.indices { K[i] = Float(min(1.4, max(0, Double(K[i])).squareRoot())) }          // energy to height

        // The arrival times carried a few cells into the land (each land cell takes the mean of its neighbours that
        // have one), so a drawn point beside the shore reads between whole cells like any other and the crests do
        // not come out in blocks.
        var rim: [Int] = []
        for i in 0..<w * h where field.mask[i] != 0 {
            T[i] = seaNever
            rim.append(i)
        }
        for _ in 0..<4 where !rim.isEmpty {
            var got: [(Int, Float)] = [], rest: [Int] = []
            T.withUnsafeBufferPointer { T in
                for c in rim {
                    let i = c % w, j = (c - i) / w
                    var sum = 0.0, n = 0.0
                    for dj in -1...1 {
                        for di in -1...1 {
                            let x = i + di, y = j + dj
                            if x < 0 || y < 0 || x >= w || y >= h || T[y * w + x] >= seaNever { continue }
                            let weight = di != 0 && dj != 0 ? 0.7 : 1.0
                            sum += Double(T[y * w + x]) * weight
                            n += weight
                        }
                    }
                    if n > 0 { got.append((c, Float(sum / n))) } else { rest.append(c) }
                }
            }
            for (c, value) in got { T[c] = value }
            rim = rest
        }
        return SeaSolution(swell: swell, arrival: T, share: K, speed: cmax)
    }
}

/// The part of the map rays are wanted for: what the map shows, in screen points from the spot (which is the
/// middle of the field), at `scale` points a cell, and how far beyond that the rays are seeded.
struct SeaFrame: Equatable, Sendable {
    var scale: Double
    var left: Double
    var top: Double
    var right: Double
    var bottom: Double
    var more: Double = SeaRays.beyond
}

/// One path the swell takes to the shore, a point every step. As it was followed (64-bit, kept so the ray can
/// be followed on when the map moves) and as it is drawn (its corners taken off).
struct SeaRay: Sendable {
    let id: Int
    /// Where on the ray its streaks start: a golden-ratio step from the ray before.
    let off: Double
    /// It ends where the picture ended, not on a shore: it can be followed on.
    var open = false
    /// It ends where it ran into an earlier ray.
    var joined = false
    var rx: [Double] = []
    var ry: [Double] = []
    var rk: [Double] = []
    /// How much of the wave is left by the shore and where it breaks.
    var fade: [Double] = []
    var time: [Double] = []

    /// Screen points from the spot, at the scale the rays were followed at.
    var x: [Float] = []
    var y: [Float] = []
    /// Seconds until the swell gets there, always later than at the point before.
    var t: [Float] = []
    /// How much of a streak is drawn there: nothing under a share of the swell's height of 0.30, all from 0.80.
    var w: [Float] = []
}

/// The rays of one swell for one part of the map: the paths the swell takes to the shore, which is what the
/// streaks of the wave map travel along. A port of the page's `seaAt`, `seaRays` and `seaComet`.
///
/// They are seeded `apart` points apart across the swell where it enters the picture (a little outside what
/// the map shows) and followed up the arrival time until they land, are spent, or leave. A picture of the
/// same swell that only moved keeps its rays (`keeping`), so no streak jumps under a finger: each is followed
/// on, back out to sea and on towards the shore, as far as the new picture reaches, and only the water that
/// no ray of the last picture crosses is seeded afresh.
final class SeaRays: Sendable {
    /// Points between two rays across the swell, and the open water one streak has to itself (square points).
    static let apart = 5.0, area = 333.0
    /// A streak: its tail in points over deep water, and from how thin to how wide it is.
    static let tail = 38.0, thin = 0.5, wide = 2.3
    /// A ray is drawn from this share of the swell's height on, and in full from that one, so a sheltered sea
    /// reads quiet and a lee is simply empty.
    static let cut = (from: 0.3, full: 0.8)
    /// Points beyond what the map shows where the rays are seeded.
    static let beyond = 40.0

    let swell: SeaSwell
    let high: Double
    let frame: SeaFrame
    let rays: [SeaRay]
    /// The next ray's number.
    let ids: Int
    /// A piece of a streak is this many points of a ray long (4 screen points).
    let stride: Int
    /// Seconds of the swell's own time over a screen point of deep water, at the frame's scale (nearer in than
    /// zoom 14: of the water the rays cross).
    let deep: Double

    /// Seconds between two streaks on a ray.
    var gap: Double { Self.area / Self.apart * deep }
    /// Seconds of the swell's time that pass in one of ours, at a zoom of `zoom` times the frame's: some 20
    /// points a second over deep water, whatever the zoom.
    func pace(zoom: Double) -> Double { (16 + Double(swell.period) * 0.55) * deep / zoom }

    private init(swell: SeaSwell, high: Double, frame: SeaFrame, rays: [SeaRay], ids: Int, stride: Int, deep: Double) {
        self.swell = swell
        self.high = high
        self.frame = frame
        self.rays = rays
        self.ids = ids
        self.stride = stride
        self.deep = deep
    }

    static func step(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = x <= a ? 0 : x >= b ? 1 : (x - a) / (b - a)
        return t * t * (3 - 2 * t)
    }

    /// Follows the rays of a swell for a part of the map.
    static func trace(_ field: SeaField, _ solution: SeaSolution, frame: SeaFrame, high: Double, keeping: SeaRays? = nil) -> SeaRays {
        let w = field.w, h = field.h, scale = frame.scale, cm = field.cm
        let KS = Double(SeaSolution.step), KW = SeaSolution.across, KH = SeaSolution.down
        let kx0 = Double(w / 2 - KW * SeaSolution.step / 2), ky0 = Double(h / 2 - KH * SeaSolution.step / 2)
        let never = Double(seaNever)
        // where rays are seeded (r: around what the map shows, and no further out than the field has water to
        // tell of), and where they are followed to (s), in points from the spot
        let fx = (Double(w) / 2 - 1.5) * scale, fy = (Double(h) / 2 - 1.5) * scale
        let rx0 = max(-fx, frame.left - frame.more), ry0 = max(-fy, frame.top - frame.more), rx1 = min(fx, frame.right + frame.more), ry1 = min(fy, frame.bottom + frame.more)
        let sx0 = rx0 - 6, sy0 = ry0 - 6, sx1 = rx1 + 6, sy1 = ry1 + 6
        // a step is no longer than a cell, so no wall is stepped over
        let st = min(2, max(0.5, scale)), cap = Int((1600 / st).rounded())
        let keep = keeping.flatMap { $0.swell == solution.swell && $0.high == high && $0.frame.scale == scale ? $0 : nil }
        var rays: [SeaRay] = []
        var ids = keep?.ids ?? 0
        func lim(_ v: Double, _ hi: Double) -> Double { v < 0 ? 0 : v > hi ? hi : v }
        func inside(_ x: Double, _ y: Double, _ by: Double) -> Bool { x >= sx0 - by && y >= sy0 - by && x <= sx1 + by && y <= sy1 + by }

        field.mask.withUnsafeBufferPointer { mask in
            field.depth.withUnsafeBufferPointer { depth in
                solution.arrival.withUnsafeBufferPointer { Tx in
                    solution.share.withUnsafeBufferPointer { K in
                        // Points to the shore, more than zero at sea. Far from any shore the grid says what is sea;
                        // near one the coastline itself does.
                        func edge(_ gx: Double, _ gy: Double) -> Double {
                            let cx = Int((gx + 0.5).rounded(.down)), cy = Int((gy + 0.5).rounded(.down))
                            if cx < 0 || cy < 0 || cx >= w || cy >= h { return -9 }
                            var sea = 0, all = 0
                            for j in max(0, cy - 1)...min(h - 1, cy + 1) {
                                for i in max(0, cx - 1)...min(w - 1, cx + 1) {
                                    all += 1
                                    if mask[j * w + i] == 0 { sea += 1 }
                                }
                            }
                            if sea == 0 { return -9 }
                            // cells to the land
                            let dl = Double(field.dist[cy * w + cx])
                            if sea == all, dl > 9 { return dl * scale }
                            guard let d = field.shore(gx + 0.5, gy + 0.5) else {
                                return mask[cy * w + cx] != 0 ? -9 : max(1.5, dl * scale)
                            }
                            if sea == all, d <= 0 { return max(1.5, dl * scale) }
                            if d <= 0 { return d * scale }
                            return field.mole(gx + 0.5, gy + 0.5) != 0 ? -9 : d * scale
                        }
                        // Nothing on land; at sea the arrival time, the share of the height, and how much of the wave is left.
                        func probe(_ x: Double, _ y: Double) -> (t: Double, k: Double, live: Double, fade: Double)? {
                            let gx = x / scale + Double(w) / 2 - 0.5, gy = y / scale + Double(h) / 2 - 0.5
                            let sd = edge(gx, gy)
                            if sd <= 0 { return nil }
                            let i0 = Int(lim(gx.rounded(.down), Double(w - 2))), ax = lim(gx - Double(i0), 1)
                            let j0 = Int(lim(gy.rounded(.down), Double(h - 2))), ay = lim(gy - Double(j0), 1), c = j0 * w + i0
                            let t00 = Double(Tx[c]), t10 = Double(Tx[c + 1]), t01 = Double(Tx[c + w]), t11 = Double(Tx[c + w + 1])
                            var t = (t00 * (1 - ax) + t10 * ax) * (1 - ay) + (t01 * (1 - ax) + t11 * ax) * ay
                            if t00 >= never || t10 >= never || t01 >= never || t11 >= never {
                                // deep inside land by the grid, sea by the coastline: what the water that is there says
                                var sum = 0.0, wt = 0.0
                                if t00 < never { sum += t00 * (1 - ax) * (1 - ay); wt += (1 - ax) * (1 - ay) }
                                if t10 < never { sum += t10 * ax * (1 - ay); wt += ax * (1 - ay) }
                                if t01 < never { sum += t01 * (1 - ax) * ay; wt += (1 - ax) * ay }
                                if t11 < never { sum += t11 * ax * ay; wt += ax * ay }
                                if wt < 1e-6 { return nil }
                                t = sum / wt
                            }
                            let deep = (Double(depth[c]) * (1 - ax) + Double(depth[c + 1]) * ax) * (1 - ay)
                                + (Double(depth[c + w]) * (1 - ax) + Double(depth[c + w + 1]) * ax) * ay
                            let kx = (gx + 0.5 - kx0) / KS - 0.5, ki = Int(lim(kx.rounded(.down), Double(KW - 2))), bx = lim(kx - Double(ki), 1)
                            let ky = (gy + 0.5 - ky0) / KS - 0.5, kj = Int(lim(ky.rounded(.down), Double(KH - 2))), by = lim(ky - Double(kj), 1)
                            let k = (Double(K[kj * KW + ki]) * (1 - bx) + Double(K[kj * KW + ki + 1]) * bx) * (1 - by)
                                + (Double(K[(kj + 1) * KW + ki]) * (1 - bx) + Double(K[(kj + 1) * KW + ki + 1]) * bx) * by
                            // a wave breaks where the water is about 1.3 times as deep as the wave is high, and is spent
                            // by the shore: the streaks die away over that stretch, and over the last points before the land
                            let breaks = max(0.4, k * high / 0.78)
                            let left = lim((deep - 0.3 - 0.25 * breaks) / (1.35 * breaks), 1), live = k * left * (2 - left)
                            return (t, k, live, min(1, sd / 5) * min(1, live / max(0.05, k) * 1.6))
                        }
                        // The way the swell runs at a cell: up the arrival time, from the cells of water beside it (a
                        // wall's other side arrives much later, and must not be read across), and from one side only
                        // where the other is land.
                        func node(_ i: Int, _ j: Int) -> (Double, Double) {
                            let c = j * w + i, t = Double(Tx[c]), wet = mask[c] == 0
                            if t >= never { return (0, 0) }
                            func ok(_ o: Int) -> Bool { Tx[o] < seaNever && !(wet && mask[o] != 0) }
                            let a = i > 0 && ok(c - 1), b = i < w - 1 && ok(c + 1), u = j > 0 && ok(c - w), d = j < h - 1 && ok(c + w)
                            let dx = a && b ? (Double(Tx[c + 1]) - Double(Tx[c - 1])) / 2 : b ? Double(Tx[c + 1]) - t : a ? t - Double(Tx[c - 1]) : 0
                            let dy = u && d ? (Double(Tx[c + w]) - Double(Tx[c - w])) / 2 : d ? Double(Tx[c + w]) - t : u ? t - Double(Tx[c - w]) : 0
                            let l = (dx * dx + dy * dy).squareRoot()
                            return l > 1e-9 ? (dx / l, dy / l) : (0, 0)
                        }
                        // between four cells: their ways, weighed
                        func way(_ x: Double, _ y: Double) -> (Double, Double)? {
                            let gx = x / scale + Double(w) / 2 - 0.5, gy = y / scale + Double(h) / 2 - 0.5
                            let i0 = Int(lim(gx.rounded(.down), Double(w - 2))), ax = lim(gx - Double(i0), 1)
                            let j0 = Int(lim(gy.rounded(.down), Double(h - 2))), ay = lim(gy - Double(j0), 1)
                            let a = node(i0, j0), b = node(i0 + 1, j0), c = node(i0, j0 + 1), d = node(i0 + 1, j0 + 1)
                            let sx = a.0 * (1 - ax) * (1 - ay) + b.0 * ax * (1 - ay) + c.0 * (1 - ax) * ay + d.0 * ax * ay
                            let sy = a.1 * (1 - ax) * (1 - ay) + b.1 * ax * (1 - ay) + c.1 * (1 - ax) * ay + d.1 * ax * ay
                            let l = (sx * sx + sy * sy).squareRoot()
                            return l < 1e-6 ? nil : (sx / l, sy / l)
                        }
                        // Where rays run, a point a cell. Where the swell is squeezed together (along the edge of a
                        // headland's lee) rays run into each other, and their streaks would lie on top of one another
                        // as a doubled line: a ray that has run 12 points within 2 points of an earlier one ends
                        // there, and the earlier one carries on for both.
                        let ow = Int((sx1 - sx0).rounded(.up)) + 1, oh = Int((sy1 - sy0).rounded(.up)) + 1
                        var occ = [UInt8](repeating: 0, count: max(1, ow * oh))
                        func taken(_ x: Double, _ y: Double, _ by: Int) -> Bool {
                            let cx = Int((x - sx0).rounded()), cy = Int((y - sy0).rounded())
                            let j0 = max(0, cy - by), j1 = min(oh - 1, cy + by), i0 = max(0, cx - by), i1 = min(ow - 1, cx + by)
                            guard j0 <= j1, i0 <= i1 else { return false }
                            for j in j0...j1 {
                                for i in i0...i1 where occ[j * ow + i] != 0 && (i - cx) * (i - cx) + (j - cy) * (j - cy) <= by * by {
                                    return true
                                }
                            }
                            return false
                        }
                        func stamp(_ r: SeaRay) -> Bool {
                            var any = false
                            for i in 0..<r.rx.count where inside(r.rx[i], r.ry[i], 0) {
                                any = true
                                occ[Int((r.ry[i] - sy0).rounded()) * ow + Int((r.rx[i] - sx0).rounded())] = 1
                            }
                            return any
                        }
                        // on towards the shore from a point that is not on the ray yet
                        func forward(_ r: inout SeaRay, _ x0: Double, _ y0: Double) {
                            var x = x0, y = y0
                            r.open = false
                            r.joined = false
                            var n = r.rx.count, close = 0.0
                            while n < cap {
                                if !inside(x, y, 0) { r.open = true; return }
                                guard let p = probe(x, y), !(p.live < 0.012 && n > 6) else { return }
                                if !taken(x, y, 2) { close = 0 } else { close += 1; if close >= 12 / st { r.joined = true; return } }
                                r.rx.append(x); r.ry.append(y); r.rk.append(p.k); r.fade.append(p.fade)
                                r.time.append(n > 0 && p.t <= r.time[n - 1] ? r.time[n - 1] + 1e-3 : p.t)
                                guard var d = way(x, y) else { return }
                                if let d2 = way(x + d.0 * st / 2, y + d.1 * st / 2) { d = d2 }
                                x += d.0 * st
                                y += d.1 * st
                                n += 1
                            }
                        }
                        // out to sea from a ray's first point
                        func back(_ r: inout SeaRay) {
                            var bx: [Double] = [], by: [Double] = [], bk: [Double] = [], bf: [Double] = [], bt: [Double] = []
                            var x = r.rx[0], y = r.ry[0], t = r.time[0]
                            var n = r.rx.count
                            while n < cap {
                                guard var d = way(x, y) else { break }
                                if let d2 = way(x - d.0 * st / 2, y - d.1 * st / 2) { d = d2 }
                                x -= d.0 * st
                                y -= d.1 * st
                                if !inside(x, y, 0) { break }
                                guard let p = probe(x, y) else { break }
                                t = p.t >= t ? t - 1e-3 : p.t
                                bx.append(x); by.append(y); bk.append(p.k); bf.append(p.fade); bt.append(t)
                                n += 1
                            }
                            if bx.isEmpty { return }
                            r.rx = bx.reversed() + r.rx
                            r.ry = by.reversed() + r.ry
                            r.rk = bk.reversed() + r.rk
                            r.fade = bf.reversed() + r.fade
                            r.time = bt.reversed() + r.time
                        }
                        // the ray as it is drawn: its corners taken off
                        func finish(_ r: inout SeaRay) {
                            let n = r.rx.count
                            var X = r.rx.map { Float($0) }, Y = r.ry.map { Float($0) }, Kk = r.rk.map { Float($0) }
                            if n > 2 {
                                for _ in 0..<3 {
                                    var ax = X[0], ay = Y[0], ak = Kk[0]
                                    for i in 1..<n - 1 {
                                        let bx = X[i], by = Y[i], bk = Kk[i]
                                        X[i] = (ax + 2 * bx + X[i + 1]) / 4
                                        Y[i] = (ay + 2 * by + Y[i + 1]) / 4
                                        Kk[i] = (ak + 2 * bk + Kk[i + 1]) / 4
                                        ax = bx; ay = by; ak = bk
                                    }
                                }
                            }
                            r.x = X
                            r.y = Y
                            r.t = r.time.map { Float($0) }
                            r.w = (0..<n).map { Float(step(cut.from, cut.full, Double(Kk[$0])) * r.fade[$0]) }
                        }

                        if let keep {
                            for o in keep.rays {
                                var a = 0, b = o.rx.count
                                while a < b, !inside(o.rx[a], o.ry[a], 24) { a += 1 }
                                while b > a, !inside(o.rx[b - 1], o.ry[b - 1], 24) { b -= 1 }
                                if b - a < 2 { continue }
                                var r = SeaRay(id: o.id, off: o.off, open: o.open || b < o.rx.count, joined: o.joined && b == o.rx.count, rx: Array(o.rx[a..<b]), ry: Array(o.ry[a..<b]),
                                               rk: Array(o.rk[a..<b]), fade: Array(o.fade[a..<b]), time: Array(o.time[a..<b]))
                                if inside(r.rx[0], r.ry[0], 0) { back(&r) }
                                let e = r.rx.count - 1
                                if r.open, inside(r.rx[e], r.ry[e], 0), let d = way(r.rx[e], r.ry[e]) {
                                    forward(&r, r.rx[e] + d.0 * st, r.ry[e] + d.1 * st)
                                }
                                if !stamp(r) || r.rx.count < 10 { continue }
                                finish(&r)
                                rays.append(r)
                            }
                        }
                        var acc = apart * 0.5
                        func seed(_ x: Double, _ y: Double, _ ax: Double, _ ay: Double) {
                            guard probe(x, y) != nil, let d = way(x, y) else { return }
                            let dn = d.0 * ax + d.1 * ay          // how squarely the swell comes in over this edge
                            if dn < 0.12 { return }
                            if keep != nil, taken(x, y, 4) { acc = 4; return }       // a kept ray runs here already
                            acc += dn
                            if acc < apart { return }
                            acc -= apart
                            // a golden-ratio step from the ray before: together the streaks lie evenly, and none has to be respawned
                            let turn = Double(ids) * 0.618034 + 0.13
                            var r = SeaRay(id: ids, off: turn - turn.rounded(.down))
                            forward(&r, x, y)
                            if r.rx.count < 10 { return }
                            ids += 1
                            _ = stamp(r)
                            finish(&r)
                            rays.append(r)
                        }
                        let across = Int(rx1 - rx0), down = Int(ry1 - ry0)
                        guard across > 0, down > 0 else { return }
                        for i in 0...max(0, across) { seed(rx0 + Double(i), ry0, 0, 1) }
                        for i in 0...max(0, down) { seed(rx1, ry0 + Double(i), -1, 0) }
                        for i in 0...max(0, across) { seed(rx1 - Double(i), ry1, 0, -1) }
                        for i in 0...max(0, down) { seed(rx0, ry1 - Double(i), 1, 0) }
                    }
                }
            }
        }
        // Seconds of the swell's own time over a point: what the streaks' length, spacing and pace are counted in.
        // Up to zoom 14 it is that of deep water. Nearer in the map shows shallow water only, where the swell is
        // slow and the streaks would be short and crowded: there it is that of the water the rays cross, half way
        // down the list (all of it from zoom 15 on), so a streak in the middle of the picture is as long as one
        // at sea is from further out. Rays that are followed on keep theirs.
        var deep = cm / scale / solution.speed
        if let keep {
            deep = keep.deep
        } else if scale > 4, !rays.isEmpty {
            var slow: [Double] = []
            for r in rays {
                var i = 0
                while i + 3 < r.time.count {
                    slow.append((r.time[i + 3] - r.time[i]) / (3 * st))
                    i += 3
                }
            }
            slow.sort()
            if !slow.isEmpty { deep += (max(deep, slow[slow.count / 2]) - deep) * min(1, log2(scale / 4)) }
        }
        return SeaRays(swell: solution.swell, high: high, frame: frame, rays: rays, ids: ids, stride: max(1, Int((4 / st).rounded())), deep: deep)
    }

    /// Where a streak's front is on a ray when the swell's own time there is `th`: between which two points of
    /// the ray (`hi - 1` and `hi`, `f` of the way), and how much of the swell is left there, 0 to 1. Nothing
    /// before the ray begins and after it ends.
    ///
    /// A streak must never be seen to stop: whatever ends a ray (the shore, the surf, the edge of a lee, another
    /// ray it ran into, the edge of what was followed), what is left goes to nothing over the ray's last 24
    /// points, and comes from nothing over its first 24, evenly along the way and not point by point. (Counted
    /// in whole points of the ray it went down a stair, a step every tenth of a second.)
    static func front(on r: SeaRay, at th: Double) -> (hi: Int, f: Float, left: Double)? {
        let n = r.t.count
        guard n > 1, th > Double(r.t[0]), th <= Double(r.t[n - 1]) else { return nil }
        var lo = 0, hi = n - 1
        while hi - lo > 1 {
            let mid = (lo + hi) >> 1
            if Double(r.t[mid]) < th { lo = mid } else { hi = mid }
        }
        let span = Double(r.t[hi] - r.t[hi - 1]), f = (th - Double(r.t[hi - 1])) / (span != 0 ? span : 1)
        let place = Double(hi - 1) + f          // in points of the ray, from its beginning
        let left = (Double(r.w[hi - 1]) + Double(r.w[hi] - r.w[hi - 1]) * f) * step(0, 12, place) * step(0, 12, Double(n - 1) - place)
        return (hi, Float(f), left)
    }

    /// How strongly a streak is drawn, 0 to 1, by how much of the swell is left at its front. It falls to
    /// nothing with no slope at the end, so there is no last step to see: a streak with a twentieth of the
    /// swell left is drawn at under a hundredth. (It used to keep four tenths of its ink down to a tenth of the
    /// swell and lose the rest over the next few frames, and was dropped from there: on a phone that read as
    /// fading and fading and then suddenly gone.) Streak and bloom both take this, so they go together.
    static func strength(_ left: Double) -> Double {
        let t = max(0, min(1, left / 0.5))
        return t * t * (3 - 2 * t) * (0.42 + 0.58 * min(1, left + 1.0 / 6))
    }

    /// How many points along its tail a streak is drawn through, the front first.
    static let joints = 12

    /// The streaks at a moment. A streak is a wedge on a ray: its front where the arrival time is `turn` plus its
    /// own place in the row, its tail `tail` points of deep-water travel behind, so it is shorter and slower
    /// where the swell slows. Each ray's streaks start a golden-ratio step from its neighbour's, and each a
    /// little before or behind by chance. Per streak this gives `joints` points along its tail, the front first
    /// and evenly apart in the swell's own time, so they move with the streak and nothing about it snaps to the
    /// ray's own points; and how strongly it is drawn (`strength`, 0 to 1). `zoom` is how much larger
    /// the map is now than the rays were followed for (a streak keeps its length on the screen); `box` is what
    /// the map shows, in the rays' own points. Returns how many streaks have their front in `box` (those with a
    /// tenth of the swell left or more, as the page counts them).
    @discardableResult
    func wedges(turn: Double, zoom: Double = 1, box: (left: Double, top: Double, right: Double, bottom: Double),
                points: inout [Float], strength: inout [Float]) -> Int {
        let gap = gap, tau = Self.tail * deep / zoom, reach = 46 / zoom, joints = Self.joints
        var inside = 0
        for r in rays {
            let n = r.t.count
            guard n > 1 else { continue }
            let first = Double(r.t[0]), last = Double(r.t[n - 1])
            var m = ((first - turn) / gap - 2).rounded(.up)
            while (m - 1) * gap + turn < last {
                defer { m += 1 }
                let roll = sin(Double(r.id) * 12.9898 + m * 78.233) * 43758.5453, chance = roll - roll.rounded(.down) - 0.5
                let th = (m + r.off + 0.55 * chance) * gap + turn
                guard let at = Self.front(on: r, at: th) else { continue }
                let hi = at.hi, f = at.f
                let hx = r.x[hi - 1] + (r.x[hi] - r.x[hi - 1]) * f, hy = r.y[hi - 1] + (r.y[hi] - r.y[hi - 1]) * f
                let strong = Self.strength(at.left)
                let x = Double(hx), y = Double(hy)
                // (so faint that nothing of it would be drawn: a thousandth of the ink)
                if strong < 0.001 || x < box.left - reach || y < box.top - reach || x > box.right + reach || y > box.bottom + reach { continue }
                if at.left >= 0.1, x > box.left, y > box.top, x < box.right, y < box.bottom { inside += 1 }
                strength.append(Float(strong))
                points.append(hx); points.append(hy)
                // back along the ray: each point where the swell was that much earlier
                var i = hi - 1
                for j in 1..<joints {
                    let t = Float(th - tau * Double(j) / Double(joints - 1))
                    while i > 0, r.t[i] > t { i -= 1 }
                    if r.t[i] > t {          // the ray begins here: the rest of the tail is not there yet
                        points.append(r.x[0]); points.append(r.y[0])
                        continue
                    }
                    let d = r.t[i + 1] - r.t[i], u = d > 0 ? (t - r.t[i]) / d : 0
                    points.append(r.x[i] + (r.x[i + 1] - r.x[i]) * u); points.append(r.y[i] + (r.y[i + 1] - r.y[i]) * u)
                }
            }
        }
        return inside
    }
}

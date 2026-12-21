import CoreGraphics
import SwiftUI
import Foundation
import Testing
@testable import FishForecast

/// The wave map's sums (`Logic/Sea.swift`), which are a port of the page's: on seas made up for the purpose
/// they have to do what waves do, and on two real ones they have to give the page's own numbers.
///
/// `Fixtures/sea-samples.json` is written by `node ios/Tools/sea_samples.mjs`, which runs `seaUnpack` and
/// `seaSolve` out of `docs/index.html` over `docs/sea/scheveningen.json` and `docs/sea/imsouane-bay.json`
/// (copied beside it). Run it again when the page's sums change, and change the port until this agrees.
struct SeaTests {
    private final class Marker {}

    private static func fixture(_ name: String, _ kind: String) throws -> Data {
        let url = try #require(Bundle(for: Marker.self).url(forResource: name, withExtension: kind), "\(name).\(kind) is not in the test bundle")
        return try Data(contentsOf: url)
    }

    /// A sea of the usual size: open water, with land or walls where `kind` says so (0 sea, 1 land, 2 wall).
    private static func sea(deep: String? = nil, _ kind: (Int, Int) -> UInt8) -> SeaField {
        let w = 900, h = 480
        var runs = "", last: UInt8 = 255, count = 0
        func flush() {
            if count > 0 { runs += (last == 0 ? "." : last == 1 ? "#" : "=") + String(count, radix: 36) }
        }
        for y in 0..<h {
            for x in 0..<w {
                let now = kind(x, y)
                if now == last { count += 1 } else { flush(); last = now; count = 1 }
            }
        }
        flush()
        return SeaField(SeaFile(z: 14, cell: 4, w: w, h: h, runs: runs, shore: nil, walls: nil, deep: deep), latitude: 52)
    }

    @Test func theGridIsReadFromItsRunLengths() {
        let field = Self.sea { x, y in x > 600 ? 1 : (x == 300 && y < 100 ? 2 : 0) }
        #expect(field.mask.count == 900 * 480)
        #expect(field.mask[10] == 0)
        #expect(field.mask[700] == 1)
        #expect(field.mask[50 * 900 + 300] == 2)
        #expect(field.mask[150 * 900 + 300] == 0)
        // 0.1 x^(2/3) metres at x metres from the land, and a wall has deep water beside it
        #expect(abs(Double(field.depth[240 * 900 + 590]) - (0.1 * pow(11 * field.cm, 2.0 / 3.0) + 0.3)) < 0.01)
        #expect(abs(Double(field.depth[50 * 900 + 299]) - 20.3) < 0.01)
    }

    /// The chart's depths (n stands for n x n / 20 metres): read between their middles far from land, a sandy beach's
    /// beside it, 50 m at most, and a sandy beach's too where the chart takes water for land.
    @Test func theChartGivesTheDepthAwayFromTheLand() {
        let row = String(repeating: "k", count: 60) + String(repeating: "Z", count: 60) + String(repeating: "0", count: 60)       // 20 m, 186 m, dry
        let field = Self.sea(deep: String(repeating: row, count: 96)) { x, _ in x >= 890 ? 1 : 0 }
        func depth(_ x: Int) -> Double { Double(field.depth[240 * 900 + x]) }
        #expect(abs(depth(100) - 20.3) < 0.01)
        #expect(abs(depth(450) - 50.3) < 0.01)
        #expect(depth(299) > 21 && depth(299) < 50.4, "between the two it goes over from one to the other")
        #expect(abs(depth(880) - (0.1 * pow(10 * field.cm, 2.0 / 3.0) + 0.3)) < 0.01)
        #expect(abs(Double(field.dist[240 * 900 + 880]) - 10) < 0.01)
    }

    /// A shoal before a point gathers the swell behind it, and takes it from the water beside.
    @Test func aShoalGathersTheSwell() throws {
        let deep = String((0..<96).flatMap { j in (0..<180).map { i -> Character in
            let d = hypot(Double(i - 90), Double(j - 48))
            return d < 10 ? "a" : "k"           // 5 m in 20 m of water, 100 cells across
        } })
        let field = Self.sea(deep: deep) { _, _ in 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: 270, period: 12)))
        func share(_ x: Int, _ y: Int) -> Double { Double(solution.share[((y - 112) / 4) * SeaSolution.across + (x - 210) / 4]) }
        let behind = stride(from: 460, to: 680, by: 8).map { share($0, 240) }
        #expect(behind.max()! > 1.15, "\(behind) of the swell behind the shoal")
        #expect(share(600, 175) < 0.97, "\(share(600, 175)) of it beside")
        #expect(abs(share(300, 240) - 1) < 0.05)
    }

    @Test func aSwellIsRoundedLikeThePage() {
        #expect(SeaSwell(direction: 312.4, period: 7.5, height: 1)! == SeaSwell(direction: 310, period: 8))
        #expect(SeaSwell(direction: 358, period: 2, height: 1)! == SeaSwell(direction: 0, period: 3))
        #expect(SeaSwell(direction: 200, period: 0, height: 1) == nil)
        #expect(SeaSwell(direction: 200, period: 9, height: 0) == nil)
    }

    /// Over open water of one depth nothing bends: the crests are straight lines across the swell's way, they
    /// arrive when a plane wave would, and all of the height arrives.
    @Test(arguments: [270, 300, 20, 135])
    func onAnOpenSeaTheCrestsAreStraight(direction: Int) throws {
        let field = Self.sea { _, _ in 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: direction, period: 9)))
        let a = Double(direction) * .pi / 180, px = -sin(a), py = cos(a)        // the way the swell travels, in cells (y runs down)
        let w = field.w
        var worst = 0.0, turned = 0.0
        for (x, y) in [(120, 90), (450, 240), (700, 100), (300, 400), (820, 300), (60, 420)] {
            let t = Double(solution.arrival[y * w + x])
            // one plane for the whole field, whichever edge the swell came in by
            let first = (direction == 20 || direction == 135) ? Double(solution.arrival[240 * w + 450]) - (450 * px + 240 * py) * field.cm / solution.speed : 0
            worst = max(worst, abs(t - first - (Double(x) * px + Double(y) * py) * field.cm / solution.speed))
            let gx = Double(solution.arrival[y * w + x + 1] - solution.arrival[y * w + x - 1]), gy = Double(solution.arrival[(y + 1) * w + x] - solution.arrival[(y - 1) * w + x])
            turned = max(turned, abs(atan2(gx * py - gy * px, gx * px + gy * py)) * 180 / .pi)
        }
        #expect(worst < 0.5, "a crest arrives \(worst) s off the plane wave")
        #expect(turned < 0.5, "the crests stand \(turned) degrees off the swell's own")
        // (counted from rays a few cells apart, which leaves some hundredths of noise)
        #expect(solution.share.allSatisfy { abs($0 - 1) < 0.05 }, "not all of the height arrives on an open sea")
        #expect(abs(solution.share.reduce(0, +) / Float(solution.share.count) - 1) < 0.005)
    }

    /// A wall across the swell's way: behind it the first crest has to come round the wall's end, so it
    /// arrives later the deeper in the lee a point lies, and less of the height gets there.
    @Test func behindAWallTheCrestsComeLateAndLow() throws {
        // (three cells thick: the heights are found with rays that step two cells at a time, as on the page, and such
        // a ray can step over a wall of one cell)
        let field = Self.sea { x, y in abs(x - 400) <= 1 && y < 240 ? 2 : 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: 270, period: 9)))
        let w = field.w
        func arrival(_ x: Int, _ y: Int) -> Double { Double(solution.arrival[y * w + x]) }
        func plane(_ x: Int) -> Double { Double(x) * field.cm / solution.speed }
        func share(_ x: Int, _ y: Int) -> Double {
            Double(solution.share[((y - 114) / SeaSolution.step) * SeaSolution.across + (x - 212) / SeaSolution.step])
        }
        // in the open, beside the wall's end, the plane wave; behind the wall, the way round its end
        #expect(abs(arrival(500, 400) - plane(500)) < 0.5)
        let round = { (y: Int) in (400 + (100.0 * 100 + Double(240 - y) * Double(240 - y)).squareRoot()) * field.cm / solution.speed }
        for y in [200, 150, 60] {
            #expect(arrival(500, y) > plane(500) + 1, "no delay behind the wall at y \(y)")
            #expect(abs(arrival(500, y) - round(y)) < 0.04 * round(y), "behind the wall at y \(y): \(arrival(500, y)) s, the way round its end is \(round(y)) s")
        }
        #expect(arrival(500, 60) > arrival(500, 150))
        #expect(arrival(500, 150) > arrival(500, 200))
        #expect(share(500, 340) > 0.95)
        #expect(share(500, 150) < 0.45, "\(share(500, 150)) of the height arrives deep in the lee")
        #expect(share(500, 150) < share(500, 230))
        #expect(share(500, 230) < share(500, 340))
        // a long swell comes from a narrower fan of directions than a wind sea, so its shadow is darker
        let windSea = try #require(SeaSolution.solve(field, SeaSwell(direction: 270, period: 5)))
        let far = ((200 - 114) / SeaSolution.step) * SeaSolution.across + (560 - 212) / SeaSolution.step
        #expect(windSea.share[far] > solution.share[far])
    }

    /// Towards a beach the water gets shallow and the waves slow down, so a swell that comes in at an angle
    /// turns to face the shore.
    @Test func towardsABeachTheCrestsTurnToFaceIt() throws {
        let field = Self.sea { x, _ in x >= 600 ? 1 : 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: 225, period: 12)))
        let w = field.w
        func heading(_ x: Int, _ y: Int) -> Double {
            let gx = Double(solution.arrival[y * w + x + 1] - solution.arrival[y * w + x - 1]), gy = Double(solution.arrival[(y + 1) * w + x] - solution.arrival[(y - 1) * w + x])
            return atan2(-gy, gx) * 180 / .pi       // 0 is straight at the beach, 45 the way the swell set off
        }
        #expect(abs(heading(200, 240) - 45) < 3)
        #expect(heading(590, 240) < 25, "by the beach the swell still heads \(heading(590, 240)) degrees off it")
        #expect(heading(597, 240) < heading(580, 240))
    }

    // MARK: the page's own numbers

    private struct Samples: Decodable {
        struct Case: Decodable {
            struct Cell: Decodable { let i: Int; let mask: UInt8; let depth: Double; let t: Double? }
            struct Share: Decodable { let i: Int; let k: Double }
            let spot: String
            let lat: Double
            let dir: Int
            let per: Int
            let speed: Double
            let cm: Double
            let cells: [Cell]
            let shares: [Share]
            let seaCells: Int
            let meanArrival: Double
            let meanShare: Double
        }
        let cases: [Case]
    }

    @Test func theSumsAreThePagesOwn() throws {
        let samples = try JSONDecoder().decode(Samples.self, from: Self.fixture("sea-samples", "json"))
        #expect(samples.cases.count >= 4)
        var fields: [String: SeaField] = [:]
        var worstArrival = 0.0, worstShare = 0.0, worstDepth = 0.0, compared = 0
        for sample in samples.cases {
            if fields[sample.spot] == nil {
                let file = try JSONDecoder().decode(SeaFile.self, from: Self.fixture("sea-\(sample.spot)", "json"))
                fields[sample.spot] = SeaField(file, latitude: sample.lat)
            }
            let field = try #require(fields[sample.spot])
            let name = "\(sample.spot) \(sample.dir)° \(sample.per) s"
            #expect(abs(field.cm - sample.cm) < 1e-9, "\(name): a cell is \(field.cm) m, the page has \(sample.cm)")
            #expect(field.mask.count(where: { $0 == 0 }) == sample.seaCells, "\(name): the sea is not the page's")
            let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: sample.dir, period: sample.per)))
            #expect(abs(solution.speed - sample.speed) < 1e-5, "\(name): the wave runs at \(solution.speed) m/s, on the page at \(sample.speed)")
            for cell in sample.cells {
                #expect(field.mask[cell.i] == cell.mask, "\(name): cell \(cell.i) is not what the page has")
                worstDepth = max(worstDepth, abs(Double(field.depth[cell.i]) - cell.depth))
                let t = solution.arrival[cell.i]
                if let page = cell.t {
                    #expect(t < seaNever, "\(name): no crest gets to cell \(cell.i), on the page one does after \(page) s")
                    if t < seaNever { worstArrival = max(worstArrival, abs(Double(t) - page)) }
                } else {
                    #expect(t >= seaNever, "\(name): a crest gets to cell \(cell.i) after \(t) s, on the page none does")
                }
                compared += 1
            }
            for share in sample.shares {
                worstShare = max(worstShare, abs(Double(solution.share[share.i]) - share.k))
                compared += 1
            }
            var sum = 0.0, n = 0.0
            for i in field.mask.indices where field.mask[i] == 0 && solution.arrival[i] < seaNever {
                sum += Double(solution.arrival[i])
                n += 1
            }
            #expect(abs(sum / n - sample.meanArrival) < 0.01, "\(name): crests arrive after \(sum / n) s on average, on the page after \(sample.meanArrival)")
            let mean = solution.share.reduce(0.0) { $0 + Double($1) } / Double(solution.share.count)
            #expect(abs(mean - sample.meanShare) < 1e-4, "\(name): \(mean) of the height arrives on average, on the page \(sample.meanShare)")
        }
        #expect(compared >= 400)
        #expect(worstDepth < 1e-4, "a depth is \(worstDepth) m off the page's")
        #expect(worstArrival < 0.01, "an arrival is \(worstArrival) s off the page's")
        #expect(worstShare < 1e-4, "a share of the height is \(worstShare) off the page's")
        print("sea port against the page: \(compared) samples, worst arrival \(worstArrival) s, worst share \(worstShare), worst depth \(worstDepth) m")
    }

    // MARK: the picture

    // MARK: the rays the streaks travel

    /// The map of the page on a phone at zoom 14: 350 by 232 points around the spot, 4 points a cell.
    private static let card = SeaFrame(scale: 4, left: -175, top: -116, right: 175, bottom: 116)

    /// The share of the height at a point of a ray (points from the spot), read off the coarse grid.
    private static func share(_ solution: SeaSolution, _ field: SeaField, _ x: Double, _ y: Double, scale: Double = 4) -> Double {
        let gx = x / scale + Double(field.w) / 2 - 0.5, gy = y / scale + Double(field.h) / 2 - 0.5
        let i = Int(((gx + 0.5 - Double(field.w / 2 - SeaSolution.across * SeaSolution.step / 2)) / Double(SeaSolution.step)).rounded(.down))
        let j = Int(((gy + 0.5 - Double(field.h / 2 - SeaSolution.down * SeaSolution.step / 2)) / Double(SeaSolution.step)).rounded(.down))
        return Double(solution.share[max(0, min(SeaSolution.down - 1, j)) * SeaSolution.across + max(0, min(SeaSolution.across - 1, i))])
    }

    /// On an open sea nothing turns a wave: its rays are straight, lie the way the swell travels, are five
    /// points apart across it, and carry all of it.
    @Test(arguments: [270, 300, 20, 135])
    func onAnOpenSeaTheRaysAreStraight(direction: Int) throws {
        let field = Self.sea { _, _ in 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: direction, period: 9)))
        let set = SeaRays.trace(field, solution, frame: Self.card, high: 1.3)
        let a = Double(direction) * .pi / 180, ux = -sin(a), uy = cos(a)
        // as wide as the picture is across the swell, a ray every five points
        let across = (350.0 + 80) * abs(uy) + (232.0 + 80) * abs(ux)
        #expect(abs(Double(set.rays.count) - across / SeaRays.apart) <= 3, "\(set.rays.count) rays across \(across) points")
        var sides: [Double] = []
        for ray in set.rays {
            let n = ray.x.count
            let dx = Double(ray.x[n - 1] - ray.x[0]), dy = Double(ray.y[n - 1] - ray.y[0]), length = (dx * dx + dy * dy).squareRoot()
            #expect(length > 15)
            #expect((dx * ux + dy * uy) / length > 0.9995, "a ray of the swell from \(direction) runs \(dx), \(dy)")
            for i in stride(from: 0, to: n, by: 7) {
                let off = (Double(ray.x[i] - ray.x[0]) * dy - Double(ray.y[i] - ray.y[0]) * dx) / length
                #expect(abs(off) < 0.6, "a ray on an open sea bends by \(off) points")
                #expect(ray.w[i] > 0.999)
            }
            for i in 1..<n { #expect(ray.t[i] > ray.t[i - 1]) }
            sides.append(Double(ray.x[n / 2]) * uy - Double(ray.y[n / 2]) * ux)
        }
        sides.sort()
        for i in 1..<sides.count { #expect(abs(sides[i] - sides[i - 1] - SeaRays.apart) < 1.2, "two rays \(sides[i] - sides[i - 1]) points apart") }
        // and the streaks on them: one to some 333 square points of water
        let box = (Self.card.left, Self.card.top, Self.card.right, Self.card.bottom)
        var points: [Float] = [], strength: [Float] = []
        let inside = set.wedges(turn: 7.3 * set.pace(zoom: 1), box: box, points: &points, strength: &strength)
        #expect(abs(Double(inside) - 350 * 232 / SeaRays.area) < 40, "\(inside) streaks on an open sea")
        #expect(points.count == strength.count * SeaRays.joints * 2)
        // a streak's joints lie evenly along its tail, which is 38 points long over deep water
        let apart = SeaRays.tail / Double(SeaRays.joints - 1)
        for s in stride(from: 0, to: strength.count, by: 9) {
            let base = s * SeaRays.joints * 2
            var lengths: [Double] = []
            for j in 1..<SeaRays.joints {
                let dx = Double(points[base + 2 * j] - points[base + 2 * j - 2]), dy = Double(points[base + 2 * j + 1] - points[base + 2 * j - 1])
                lengths.append((dx * dx + dy * dy).squareRoot())
            }
            // (a streak near where its ray begins has not all of its tail yet: its last pieces are short)
            guard let last = lengths.last, abs(last - apart) < 0.05 else {
                #expect(lengths.allSatisfy { $0 < apart + 0.05 })
                continue
            }
            for length in lengths { #expect(abs(length - apart) < 0.05, "two joints \(length) points apart") }
        }
        // From one frame of the display to the next every streak moves on by the same fraction of a point: some
        // 21 points a second for this swell, a third of a point a frame, never a whole point at a time.
        var fronts: [[Float]] = []
        for frame in 0..<4 {
            var p: [Float] = [], w: [Float] = []
            set.wedges(turn: (7.3 + Double(frame) / 60) * set.pace(zoom: 1), box: box, points: &p, strength: &w)
            fronts.append(p)
        }
        let step = (16 + 9 * 0.55) / 60
        if fronts.allSatisfy({ $0.count == fronts[0].count }) {
            for s in stride(from: 0, to: fronts[0].count / (SeaRays.joints * 2), by: 7) {
                let base = s * SeaRays.joints * 2
                for frame in 1..<4 {
                    let dx = Double(fronts[frame][base] - fronts[frame - 1][base]), dy = Double(fronts[frame][base + 1] - fronts[frame - 1][base + 1])
                    #expect(abs(dx * ux + dy * uy - step) < 0.01, "a streak moved \(dx * ux + dy * uy) points in a frame, not \(step)")
                }
            }
        }
    }

    /// Behind a wall across the swell's way no streak is drawn, and a ray that passes the wall's end carries
    /// less of the swell from there on.
    @Test func behindAWallTheSeaIsEmpty() throws {
        let field = Self.sea { x, y in abs(x - 400) <= 1 && y < 240 ? 2 : 0 }
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: 270, period: 9)))
        let set = SeaRays.trace(field, solution, frame: Self.card, high: 1.3)
        #expect(set.rays.count > 20)
        // deep in the lee: 60 cells behind the wall, 30 cells in from its end
        #expect(Self.share(solution, field, 40, -120) < 0.3)
        var fronts = 0, lee = 0
        for step in 0..<12 {
            var points: [Float] = [], strength: [Float] = []
            set.wedges(turn: Double(step) * 0.37 * set.gap, box: (Self.card.left, Self.card.top, Self.card.right, Self.card.bottom), points: &points, strength: &strength)
            for i in stride(from: 0, to: points.count, by: SeaRays.joints * 2) {
                // (a streak that is nearly gone is drawn at next to nothing wherever it is)
                if strength[i / (SeaRays.joints * 2)] < 0.02 { continue }
                let x = Double(points[i]), y = Double(points[i + 1])
                fronts += 1
                #expect(Self.share(solution, field, x, y) > SeaRays.cut.from, "a streak where \(Self.share(solution, field, x, y)) of the swell arrives")
                if x > -180 && y < -40 { lee += 1 }
            }
        }
        #expect(fronts > 500)
        #expect(lee == 0, "\(lee) streaks behind the wall")
        // the ray that passes closest by the wall's end, against one far from it
        func row(_ ray: SeaRay) -> Double { Double(ray.ry[ray.ry.count / 2]) / 4 + 240 }
        let passing = set.rays.filter { ($0.rx.first ?? 0) < -200 && ($0.rx.last ?? 0) > 150 }
        let near = try #require(passing.min { abs(row($0) - 242) < abs(row($1) - 242) })
        let far = try #require(passing.max { row($0) < row($1) })
        #expect(row(near) < 247 && row(far) > 262)
        #expect(near.rk[2] > 0.97, "before the wall \(near.rk[2]) of the swell")
        #expect(near.rk[near.rk.count - 3] < 0.9, "past the wall's end \(near.rk[near.rk.count - 3]) of the swell")
        #expect(far.rk[far.rk.count - 3] > near.rk[near.rk.count - 3])
    }

    /// A ray is drawn from a share of the swell's height of 0.30 on and in full from 0.80, on a real coast.
    @Test func aRayIsDrawnFromThreeTenthsOfTheSwell() throws {
        #expect(SeaRays.step(SeaRays.cut.from, SeaRays.cut.full, 0.3) == 0)
        #expect(abs(SeaRays.step(SeaRays.cut.from, SeaRays.cut.full, 0.55) - 0.5) < 1e-9)
        #expect(SeaRays.step(SeaRays.cut.from, SeaRays.cut.full, 0.8) == 1)
        let file = try JSONDecoder().decode(SeaFile.self, from: Self.fixture("sea-imsouane-bay", "json"))
        let field = SeaField(file, latitude: 30.84)
        // from the usual side, where the shoal off the point fills the bay, and from the north-east, over the land's shoulder
        var none = 0, whole = 0
        for direction in [300, 15] {
            let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: direction, period: 14)))
            let set = SeaRays.trace(field, solution, frame: Self.card, high: 1.8)
            for ray in set.rays {
                for i in 3..<max(3, ray.rk.count - 3) {
                    let around = ray.rk[i - 3...i + 3]
                    if around.max()! < 0.3 {
                        none += 1
                        #expect(ray.w[i] == 0, "\(ray.w[i]) of a streak where \(ray.rk[i]) of the swell arrives")
                    }
                    if around.min()! > 0.8, ray.fade[i] == 1 {
                        whole += 1
                        #expect(ray.w[i] > 0.999)
                    }
                    #expect(Double(ray.w[i]) <= SeaRays.step(0.3, 0.8, around.max()!) + 1e-4)
                }
            }
        }
        #expect(none > 50, "no ray in the bay's lee to tell by")
        #expect(whole > 50)
    }

    /// The page's own drawing of two real coasts, counted there (`#swell=300,9,1.3` and `#swell=270,14,1.8` at
    /// 350 by 232 pixels, under Reduce Motion; `data-sea` on the map's figure): as many rays, and about as many
    /// streaks a frame.
    @Test(arguments: [("sea-scheveningen", 52.11, 300, 9, 1.3, 78, 202), ("sea-imsouane-bay", 30.84, 270, 14, 1.8, 83, 251)])
    func theStreaksAreThePagesOwn(name: String, latitude: Double, direction: Int, period: Int, high: Double, rays: Int, streaks: Int) throws {
        let file = try JSONDecoder().decode(SeaFile.self, from: Self.fixture(name, "json"))
        let field = SeaField(file, latitude: latitude)
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: direction, period: period)))
        let set = SeaRays.trace(field, solution, frame: Self.card, high: high)
        var points: [Float] = [], strength: [Float] = []
        let inside = set.wedges(turn: 7.3 * set.pace(zoom: 1), box: (Self.card.left, Self.card.top, Self.card.right, Self.card.bottom), points: &points, strength: &strength)
        print("sea count \(name): rays \(set.rays.count) streaks \(inside) of \(strength.count)")
        #expect(abs(set.rays.count - rays) <= 2, "\(set.rays.count) rays, the page has \(rays)")
        #expect(abs(inside - streaks) <= streaks / 12, "\(inside) streaks, the page has \(streaks)")
        // nothing over land: every point of every ray is water by the grid or within a cell of it
        for ray in set.rays {
            for i in ray.rx.indices {
                let cx = Int((ray.rx[i] / 4 + Double(field.w) / 2).rounded(.down)), cy = Int((ray.ry[i] / 4 + Double(field.h) / 2).rounded(.down))
                var water = false
                for j in cy - 1...cy + 1 { for k in cx - 1...cx + 1 where field.mask[j * field.w + k] == 0 { water = true } }
                #expect(water, "a ray runs over land at cell \(cx), \(cy)")
            }
        }
    }

    /// A streak is never seen to stop. Along its whole life on a ray, a frame of the display at a time, how
    /// strongly it is drawn starts at nothing, ends at nothing, and never changes by more than a few hundredths
    /// from one frame to the next, whatever ends the ray: the shore and the surf before it, the edge of a lee
    /// (where less than three tenths of the swell arrives), an earlier ray it ran into, or the edge of what
    /// was followed. The streak and its bloom are both drawn with this strength.
    @Test(arguments: [("sea-scheveningen", 52.11, 300, 9, 1.3), ("sea-imsouane-bay", 30.84, 270, 14, 1.8), ("sea-imsouane-bay", 30.84, 320, 14, 1.8)])
    func aStreakComesAndGoesFromNothing(name: String, latitude: Double, direction: Int, period: Int, high: Double) throws {
        #expect(SeaRays.strength(0) == 0)
        #expect(abs(SeaRays.strength(1) - 1) < 1e-9)
        #expect(SeaRays.strength(0.05) < 0.02, "a twentieth of the swell is drawn at \(SeaRays.strength(0.05))")
        var before = 0.0
        for i in 1...200 {
            let now = SeaRays.strength(Double(i) / 200)
            #expect(now >= before && now - before < 0.012)
            before = now
        }
        let file = try JSONDecoder().decode(SeaFile.self, from: Self.fixture(name, "json"))
        let field = SeaField(file, latitude: latitude)
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: direction, period: period)))
        let set = SeaRays.trace(field, solution, frame: Self.card, high: high)
        // the swell's own seconds that pass in a sixtieth of ours
        let frame = set.pace(zoom: 1) / 60
        var ashore = 0, joined = 0, lee = 0, open = 0, steepest = 0.0, lastSeen = 0.0
        for ray in set.rays {
            let first = Double(ray.t[0]), last = Double(ray.t[ray.t.count - 1])
            var was = 0.0, th = first - frame, most = 0.0, frames = 0
            #expect(SeaRays.front(on: ray, at: first) == nil && SeaRays.front(on: ray, at: last + 1e-6) == nil)
            while th < last + 2 * frame {
                th += frame
                let now = SeaRays.front(on: ray, at: th).map { SeaRays.strength($0.left) } ?? 0
                if frames == 0 { #expect(now < 0.01, "ray \(ray.id): a streak begins at \(now)") }
                #expect(abs(now - was) < 0.05, "ray \(ray.id): from \(was) to \(now) in one frame")
                steepest = max(steepest, abs(now - was))
                // the last frame in which there is anything of it: next to nothing
                if now == 0, was > 0 { lastSeen = max(lastSeen, was); #expect(was < 0.01, "ray \(ray.id): gone from \(was)") }
                most = max(most, now)
                was = now
                frames += 1
            }
            #expect(was == 0, "ray \(ray.id): a streak is left at its end")
            if ray.open { open += 1 } else if ray.joined { joined += 1 } else { ashore += 1 }
            if let low = ray.rk.min(), low < 0.3, most > 0.5 { lee += 1 }
        }
        print("sea fade \(name) \(direction): rays ashore \(ashore) joined \(joined) open \(open) into a lee \(lee); steepest step \(steepest), last seen at \(lastSeen)")
        #expect(ashore > 5, "no ray ends at the shore here")
        if direction == 270 { #expect(joined > 0, "no ray ran into another here") }
        if direction == 320 { #expect(lee > 0, "no ray runs into the lee here") }
        // a set that is replaced goes out by the same ease, down to nothing: 0.35 s, 21 frames
        var shown = 1.0, weight = 1.0
        while shown > 0 {
            shown = max(0, shown - 1.0 / 60 / 0.35)
            let now = SeaRays.step(0, 1, shown)
            #expect(weight - now < 0.075)
            weight = now
        }
        #expect(weight == 0)
    }

    /// When the map is moved the rays it has are followed on: they stay the rays they were, point for point,
    /// and the water that comes into the picture gets rays of its own, no closer than the others.
    @Test func aMovedMapKeepsItsRays() throws {
        let file = try JSONDecoder().decode(SeaFile.self, from: Self.fixture("sea-scheveningen", "json"))
        let field = SeaField(file, latitude: 52.11)
        let solution = try #require(SeaSolution.solve(field, SeaSwell(direction: 300, period: 9)))
        let first = SeaRays.trace(field, solution, frame: Self.card, high: 1.3)
        var moved = Self.card
        moved.left -= 60; moved.right -= 60; moved.top += 30; moved.bottom += 30
        let next = SeaRays.trace(field, solution, frame: moved, high: 1.3, keeping: first)
        var kept = 0
        for old in first.rays {
            guard let now = next.rays.first(where: { $0.id == old.id }) else { continue }
            kept += 1
            #expect(now.off == old.off)
            // a point of the old ray that the new picture still holds is a point of the new ray
            let i = old.rx.count / 2
            if old.rx[i] > moved.left - 40, old.rx[i] < moved.right + 40, old.ry[i] > moved.top - 40, old.ry[i] < moved.bottom + 40 {
                let at = try #require(now.rx.firstIndex(of: old.rx[i]), "ray \(old.id) lost a point")
                #expect(now.ry[at] == old.ry[i] && now.time[at] == old.time[i])
            }
        }
        #expect(kept > first.rays.count * 2 / 3, "\(kept) of \(first.rays.count) rays kept")
        #expect(next.rays.count > kept, "no ray for the water that came into the picture")
        #expect(Set(next.rays.map(\.id)).count == next.rays.count)
        // about as many as a picture made afresh there
        let fresh = SeaRays.trace(field, solution, frame: moved, high: 1.3)
        #expect(abs(next.rays.count - fresh.rays.count) <= fresh.rays.count / 5, "\(next.rays.count) rays after the move, \(fresh.rays.count) afresh")
    }

    // MARK: the map's room

    @Test func theMapStaysInsideItsField() {
        let size = CGSize(width: 358, height: 260)
        // at the page's first zoom the field is 3600 by 1920 points: room to move
        let far = MapField.kept(MapPose(zoom: 14, x: 5_000, y: -5_000), size: size, world: .surf)
        #expect(far.x == 1800 - 179 && far.y == -(960 - 130))
        // nearer in, the same field is more points
        let near = MapField.kept(MapPose(zoom: 16, x: 5_000, y: 0), size: size, world: .surf)
        #expect(near.x == 1800 - 179.0 / 4)
        // and the zoom has its ends, on either side
        #expect(MapField.kept(MapPose(zoom: 30), size: size, world: .surf).zoom == 18)
        #expect(MapField.kept(MapPose(zoom: 30), size: size, world: .ski).zoom == 17)
        #expect(MapField.kept(MapPose(zoom: 3), size: size, world: .surf).zoom == 12)
    }
}

/// The labels of the map's arrows, on a map whose place can be anywhere (`MapLayout`).
struct MapLabelTests {
    private static let size = CGSize(width: 358, height: 260)
    private static let tags = ["swell": CGSize(width: 138, height: 30), "wind": CGSize(width: 170, height: 30)]

    private static func arrows(_ swell: Double, _ wind: Double) -> [MapArrow] {
        [MapArrow(id: "swell", bearing: swell, reach: 0.4, color: .black, dashed: false, label: "Swell", value: "1.0 m, 7 s", word: "", visible: true),
         MapArrow(id: "wind", bearing: wind, reach: 0.29, color: .green, dashed: true, label: "Wind", value: "13 kn", word: "offshore", visible: true)]
    }

    private static func frames(_ result: MapLayout.Result) -> [CGRect] {
        ["swell", "wind"].compactMap { id in
            result.origins[id].map { CGRect(origin: CGPoint(x: $0.width, y: $0.height), size: tags[id]!) }
        }
    }

    /// With the place in the middle, where it is on a map nobody moved, the labels lie where they always did.
    @Test func inTheMiddleNothingChanged() {
        for swell in stride(from: 0.0, to: 360, by: 35) {
            for wind in stride(from: 10.0, to: 360, by: 50) {
                let plain = MapLayout.place(Self.arrows(swell, wind), sizes: Self.tags, in: Self.size)
                let around = MapLayout.place(Self.arrows(swell, wind), sizes: Self.tags, in: Self.size, around: CGPoint(x: 179, y: 130))
                #expect(plain == around, "swell \(swell), wind \(wind)")
            }
        }
    }

    /// Wherever the map was moved to, the labels stay on the card, off each other and out from under its buttons.
    @Test func whereverThePlaceIsTheLabelsKeepClear() {
        let buttons = CGRect(x: 358 - 52, y: 0, width: 52, height: 96)
        var asked = 0
        for place in [CGPoint(x: 179, y: 130), CGPoint(x: 40, y: 30), CGPoint(x: 330, y: 40), CGPoint(x: 300, y: 230), CGPoint(x: -80, y: 120), CGPoint(x: 500, y: -40), CGPoint(x: 179, y: 400)] {
            for swell in stride(from: 0.0, to: 360, by: 40) {
                for wind in stride(from: 15.0, to: 360, by: 60) {
                    let result = MapLayout.place(Self.arrows(swell, wind), sizes: Self.tags, in: Self.size, around: place, clear: [buttons])
                    let frames = Self.frames(result)
                    asked += 1
                    #expect(frames.count == 2)
                    for frame in frames {
                        #expect(frame.minX >= 5.9 && frame.maxX <= 358 - 5.9 && frame.minY >= 5.9 && frame.maxY <= 260 - 5.9, "a label leaves the card with the place at \(place), swell \(swell), wind \(wind): \(frame)")
                        #expect(!frame.intersects(buttons), "a label lies under the map's buttons with the place at \(place), swell \(swell), wind \(wind): \(frame)")
                    }
                    if frames.count == 2 {
                        #expect(!frames[0].intersects(frames[1]), "the labels lie on each other with the place at \(place), swell \(swell), wind \(wind)")
                    }
                }
            }
        }
        #expect(asked > 300)
    }
}

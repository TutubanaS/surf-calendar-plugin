import Foundation

/// Bearings, in degrees clockwise from north. The same helpers as in `surfwindows.py` and the page.
enum Geo {
    static let compassNames = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
                               "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]

    static func mod360(_ degrees: Double) -> Double {
        let m = degrees.truncatingRemainder(dividingBy: 360)
        return m < 0 ? m + 360 : m
    }

    static func compass(_ degrees: Double) -> String {
        compassNames[Int((mod360(degrees) / 22.5 + 0.5).rounded(.down)) % 16]
    }

    /// Smallest absolute difference between two bearings (0...180).
    static func angDiff(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }
}

/// A stretch of the compass, running clockwise from `start` to `end`; it may wrap over north.
struct Arc: Sendable, Hashable {
    let start: Double
    let end: Double

    func contains(_ degrees: Double) -> Bool {
        let s = Geo.mod360(start), e = Geo.mod360(end), d = Geo.mod360(degrees)
        return s <= e ? (d >= s && d <= e) : (d >= s || d <= e)
    }

    /// How far outside the arc a bearing lies, in degrees; 0 inside it.
    func distance(to degrees: Double) -> Double {
        contains(degrees) ? 0 : min(Geo.angDiff(degrees, start), Geo.angDiff(degrees, end))
    }

    /// Share of the swell that gets in, judged by its direction: the rule of `swell_reach()` in `surfwindows.py`.
    func reach(_ degrees: Double) -> Double {
        let out = distance(to: degrees)
        if out == 0 { return 1 }
        return out >= 60 ? 0 : cos(out * 1.5 * .pi / 180)
    }
}

/// Numbers written the way the page writes them, so the two never disagree by a rounding.
enum Num {
    /// JavaScript's `Math.round`: halves go up, also below zero.
    static func round(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    static func int(_ x: Double) -> Int { Int(round(x)) }

    /// One decimal, without a trailing ".0": 6.5, 7.
    static func short(_ x: Double) -> String {
        let v = round(x * 10) / 10
        return v == v.rounded() ? String(Int(v)) : one(x)
    }

    /// Always one decimal: 1.0.
    static func one(_ x: Double) -> String {
        let tenths = round(x * 10)
        // whole tenths as digits: every cell of the table and every line of the notes comes through here, and
        // a format string costs many times what this does. Numbers too large for that keep the old way.
        guard abs(tenths) < 1e15 else { return String(format: "%.1f", tenths / 10) }
        let whole = Int(abs(tenths))
        return "\(tenths < 0 ? "-" : "")\(whole / 10).\(whole % 10)"
    }

    /// A whole number with a real minus sign: −6.
    static func minus(_ x: Double) -> String {
        String(int(x)).replacingOccurrences(of: "-", with: "−")
    }

    /// A number on an axis: short, with a real minus sign.
    static func tick(_ x: Double) -> String {
        short(x).replacingOccurrences(of: "-", with: "−")
    }

    static func minus(_ x: Int) -> String {
        String(x).replacingOccurrences(of: "-", with: "−")
    }
}

extension Collection {
    /// The first element with the highest value, like the page's `maxBy`.
    func firstMax(by value: (Element) -> Double) -> Element? {
        var best: Element?
        var top = -Double.infinity
        for element in self {
            let v = value(element)
            if best == nil || v > top {
                best = element
                top = v
            }
        }
        return best
    }
}

extension Array where Element == Double {
    /// The upper median, like the page's `median`.
    var median: Double {
        guard !isEmpty else { return 0 }
        return sorted()[count / 2]
    }
}

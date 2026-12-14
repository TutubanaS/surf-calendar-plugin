import SwiftUI

extension Path {
    /// A soft curve through points, the way the page draws its charts: each point pulls the
    /// line towards it, and the line passes through the middle between neighbours.
    static func smooth(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for i in 0..<(points.count - 1) {
            let a = points[i], b = points[i + 1]
            path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        if let last = points.last, points.count > 1 { path.addLine(to: last) }
        return path
    }
}

/// The arrow used for wind and swell: drawn pointing north, turned to where it is going.
struct DirectionArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY + h * 0.08))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.84, y: rect.minY + h * 0.84))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY + h * 0.64))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.16, y: rect.minY + h * 0.84))
        path.closeSubpath()
        return path
    }
}

extension View {
    /// An arrow for something that comes from `bearing`: it points the way it travels.
    func travelling(from bearing: Double) -> some View {
        rotationEffect(.degrees(Geo.mod360(bearing + 180)))
    }
}

/// A score in the colour of its band.
struct ScoreText: View {
    let score: Double
    let minScore: Double
    var style: Font.TextStyle = .title2
    @Environment(\.palette) private var palette

    var body: some View {
        Text(verbatim: Num.short(score))
            .font(.figure(style, weight: .score(score)))
            .foregroundStyle(palette.band(Band(score: score, minScore: minScore)))
    }
}

/// The weather of an hour as a symbol.
enum SkyGlyph: Sendable {
    case sun, partly, cloud, rain, snow, fog

    /// From a WMO weather code, for the surf side.
    init?(weatherCode code: Int) {
        guard code >= 0 else { return nil }
        self = code <= 1 ? .sun : code == 2 ? .partly : code >= 51 ? .rain : .cloud
    }

    /// From what a ski hour carries: fog and falling snow first, then rain, then the cloud cover.
    init?(ski hour: SkiHour, core: HourCore) {
        let snowCodes: Set<Int> = [71, 73, 75, 77, 85, 86]
        if hour.kind == .fog { self = .fog }
        else if DaySummary.snowRate(hour, core) >= 0.3 || (snowCodes.contains(hour.weather) && hour.rain < 0.2) { self = .snow }
        else if hour.rain >= 0.2 { self = .rain }
        else if let cloud = hour.cloud { self = cloud < 30 ? .sun : cloud < 70 ? .partly : .cloud }
        else if let glyph = SkyGlyph(weatherCode: hour.weather) { self = glyph }
        else { return nil }
    }

    var symbol: String {
        switch self {
        case .sun: "sun.max.fill"
        case .partly: "cloud.sun.fill"
        case .cloud: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .fog: "cloud.fog.fill"
        }
    }
}

/// "Show this day": what the strip of days sends to the table. The count makes every request a new one,
/// also for the day that is already showing.
struct DayJump: Equatable {
    var day: Int
    var count = 0
}

extension View {
    /// Makes the table start at the chosen day and move when a day is asked for. It is moved through the
    /// reader, which also works for days a lazy row has not built yet. The table does not report where it is
    /// scrolled to: it shows several days at once, and looking along it is not choosing a day.
    func follows(_ jump: DayJump, from shown: Int, with proxy: ScrollViewProxy) -> some View {
        self
            .onAppear {
                proxy.scrollTo(shown, anchor: .leading)
                Task { @MainActor in proxy.scrollTo(shown, anchor: .leading) }     // once more when the row has been laid out
            }
            .onChange(of: jump) {
                withAnimation(.snappy(duration: 0.35)) { proxy.scrollTo(jump.day, anchor: .leading) }
            }
    }
}

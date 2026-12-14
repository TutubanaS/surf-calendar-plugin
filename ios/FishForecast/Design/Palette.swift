import SwiftUI
import UIKit

/// How good a score is, in the four steps the page colours: flat, rideable, good, go.
enum Band: Sendable, Hashable {
    case flat, ok, good, fire

    init(score: Double, minScore: Double) {
        self = score >= 8 ? .fire : score >= 6.5 ? .good : score >= minScore ? .ok : .flat
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: opacity))
    }

    /// One colour for light appearance and one for dark.
    init(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: darkOpacity) : UIColor(hex: light, alpha: lightOpacity)
        })
    }
}

/// The colours of one side of the app. They are the page's two palettes (sea green for surf,
/// night blue for ski), each with a light and a dark appearance.
struct Palette: Sendable {
    let world: World

    /// The screen, the rows and cards on it, and the table's pinned labels.
    let ground: Color
    let surface: Color
    let rail: Color

    let ink: Color
    let muted: Color
    let line: Color
    /// Selection and links. The orange and the pink are kept for "go".
    let tint: Color

    // score bands as text on the ground
    let flat: Color
    let ok: Color
    let good: Color
    let fire: Color
    /// The dot that marks a window in a list.
    let dot: Color

    // score bands as fills, with the ink that sits on them
    let okFill: Color
    let goodFill: Color
    let fireFill: Color
    let flatFill: Color
    let onFill: Color

    // the headline card: dark in both appearances, like the page's forecast side
    let heroTop: Color
    let heroBottom: Color
    let heroInk: Color
    let heroMuted: Color
    let heroFill: Color

    // charts
    let chartFill: Color
    let chartLine: Color
    let chartBand: Color
    let chartNight: Color
    let chartPast: Color
    let chartBars: Color

    func band(_ band: Band) -> Color {
        switch band {
        case .flat: flat
        case .ok: ok
        case .good: good
        case .fire: fire
        }
    }

    func fill(_ band: Band) -> Color {
        switch band {
        case .flat: flatFill
        case .ok: okFill
        case .good: goodFill
        case .fire: fireFill
        }
    }

    /// A band on the headline card, which is dark whatever the appearance.
    func heroBand(_ band: Band) -> Color {
        switch band {
        case .flat: heroMuted
        case .ok: okFill
        case .good: goodFill
        case .fire: fireFill
        }
    }

    static func of(_ world: World) -> Palette { world == .ski ? .ski : .surf }

    static let surf = Palette(
        world: .surf,
        ground: Color(light: 0xDDE4E3, dark: 0x0F252D),
        surface: Color(light: 0xF1F4F4, dark: 0x18343F),
        rail: Color(light: 0xE7ECEB, dark: 0x17323C),
        ink: Color(light: 0x12303A, dark: 0xE8F0EE),
        muted: Color(light: 0x4F666C, dark: 0x9BB3B4),
        line: Color(light: 0x18343F, dark: 0xE8F0EE, lightOpacity: 0.16, darkOpacity: 0.16),
        tint: Color(light: 0x1F6F7A, dark: 0x6CC4B3),
        flat: Color(light: 0x4F666C, dark: 0x9BB3B4),
        ok: Color(light: 0x2C7D70, dark: 0x5FB3A1),
        good: Color(light: 0x1F6F7A, dark: 0xB5EBD8),
        fire: Color(light: 0xBF4A0A, dark: 0xFF7A2B),
        dot: Color(light: 0xD9601A, dark: 0xFF7A2B),
        okFill: Color(hex: 0x5FB3A1),
        goodFill: Color(hex: 0xB5EBD8),
        fireFill: Color(hex: 0xFF7A2B),
        flatFill: Color(hex: 0x5C7C83, opacity: 0.28),
        onFill: Color(hex: 0x0F252D),
        heroTop: Color(light: 0x18343F, dark: 0x21485A),
        heroBottom: Color(light: 0x0F252D, dark: 0x18343F),
        heroInk: Color(hex: 0xE8F0EE),
        heroMuted: Color(hex: 0x9BB3B4),
        heroFill: Color(hex: 0x3B727B),
        chartFill: Color(light: 0x4F8A93, dark: 0x3B727B),
        chartLine: Color(light: 0x12303A, dark: 0xE8F0EE),
        chartBand: Color(light: 0x18343F, dark: 0xA6D8D2, lightOpacity: 0.14, darkOpacity: 0.22),
        chartNight: Color(light: 0x18343F, dark: 0x06161B, lightOpacity: 0.10, darkOpacity: 0.62),
        chartPast: Color(light: 0x18343F, dark: 0x06161B, lightOpacity: 0.06, darkOpacity: 0.30),
        chartBars: Color(light: 0x4F8A93, dark: 0xA6D8D2))

    static let ski = Palette(
        world: .ski,
        ground: Color(light: 0xE3E9F2, dark: 0x111A2E),
        surface: Color(light: 0xF3F6FB, dark: 0x1D2943),
        rail: Color(light: 0xEAEEF6, dark: 0x19233D),
        ink: Color(light: 0x17213A, dark: 0xEEF2FA),
        muted: Color(light: 0x4E5B78, dark: 0xA1AECB),
        line: Color(light: 0x1D2943, dark: 0xEEF2FA, lightOpacity: 0.16, darkOpacity: 0.16),
        tint: Color(light: 0x2B58A3, dark: 0x8DB6EE),
        flat: Color(light: 0x4E5B78, dark: 0xA1AECB),
        ok: Color(light: 0x3D6CAE, dark: 0x79A6E3),
        good: Color(light: 0x2B58A3, dark: 0xCFE1FF),
        fire: Color(light: 0xC12E5A, dark: 0xFF6B8B),
        dot: Color(light: 0xE0436E, dark: 0xFF6B8B),
        okFill: Color(hex: 0x79A6E3),
        goodFill: Color(hex: 0xCFE1FF),
        fireFill: Color(hex: 0xFF6B8B),
        flatFill: Color(hex: 0x66738D, opacity: 0.28),
        onFill: Color(hex: 0x111A2E),
        heroTop: Color(light: 0x1D2943, dark: 0x2A3A63),
        heroBottom: Color(light: 0x111A2E, dark: 0x1D2943),
        heroInk: Color(hex: 0xEEF2FA),
        heroMuted: Color(hex: 0xA1AECB),
        heroFill: Color(hex: 0x4C6190),
        chartFill: Color(light: 0x6C82B4, dark: 0x4C6190),
        chartLine: Color(light: 0x17213A, dark: 0xEEF2FA),
        chartBand: Color(light: 0x1D2943, dark: 0xCFE1FF, lightOpacity: 0.14, darkOpacity: 0.22),
        chartNight: Color(light: 0x1D2943, dark: 0x0A1122, lightOpacity: 0.10, darkOpacity: 0.62),
        chartPast: Color(light: 0x1D2943, dark: 0x0A1122, lightOpacity: 0.06, darkOpacity: 0.30),
        chartBars: Color(light: 0x5B78B8, dark: 0xDCE8FF))
}

/// Colours that mean the same on both sides.
enum Signal {
    /// One code everywhere a thing is judged: green is good for the day, blue-grey so-so, red bad.
    /// Not amber for so-so: orange is kept for the best scores and the windows, and must never mean "meh".
    static let good = Color(light: 0x1E8A5A, dark: 0x5FC08D)
    static let fair = Color(light: 0x6B8496, dark: 0xA3B8C6)
    static let bad = Color(light: 0xCF3B2B, dark: 0xF0705F)

    /// Wind against the way a beach faces: from the land is good (green), along the beach so-so (blue-grey), from the sea bad (red).
    static func wind(_ kind: WindKind) -> Color {
        switch kind {
        case .offshore, .glassy: good
        case .cross: fair
        case .onshore: bad
        }
    }

    /// Wind on a mountain: light is good, a breeze so-so, strong bad.
    static func skiWind(_ level: SkiWindLevel) -> Color {
        switch level {
        case .light: good
        case .breezy: fair
        case .strong: bad
        }
    }

    static let sun = Color(hex: 0xF0C36D)
    static let water = Color(hex: 0x63A6C8)
    static let cold = Color(light: 0x5B7FC0, dark: 0x9DB8E8)
    static let freezing = Color(light: 0x66738D, dark: 0x7F90B2)
}

extension EnvironmentValues {
    /// The palette of the side being shown.
    @Entry var palette: Palette = .surf
}

extension Font {
    /// The display voice: wide and heavy, for the sentences that carry a verdict.
    static func display(_ style: Font.TextStyle) -> Font {
        .system(style, design: .default, weight: .heavy).width(.expanded)
    }

    /// Figures: condensed and bold, with digits that line up.
    static func figure(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .default, weight: weight).width(.condensed).monospacedDigit()
    }
}

extension Font.Weight {
    /// A score's own weight: from 5 up it grows a step with every point, so the good hours stand out by their
    /// weight as well as by their colour. Under 5 they are all alike.
    static func score(_ score: Double) -> Font.Weight {
        switch score {
        case ..<5: .regular
        case ..<6: .medium
        case ..<7: .semibold
        case ..<8: .bold
        case ..<9: .heavy
        default: .black
        }
    }
}

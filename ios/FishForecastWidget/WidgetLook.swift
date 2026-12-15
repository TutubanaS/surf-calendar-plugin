import SwiftUI

/// The colours of one side in one appearance. They mirror `Palette.surf` and `Palette.ski` in the app's
/// `Design/Palette.swift` (the widget shares no code with the app): change them there and here together.
struct WidgetLook {
    let ground: Color
    let ink: Color
    let muted: Color
    let line: Color
    // score bands as text on the ground
    let flat: Color
    let ok: Color
    let good: Color
    /// Orange at the sea, pink on the mountain: only for a score of 8 and up.
    let fire: Color
    /// The dot that marks a window.
    let dot: Color

    /// The colour of a score: the four steps of `Band` in the app.
    func band(_ score: Double, minScore: Double) -> Color {
        score >= 8 ? fire : score >= 6.5 ? good : score >= minScore ? ok : flat
    }

    static func of(_ world: String, dark: Bool) -> WidgetLook {
        func hex(_ light: UInt32, _ dark_: UInt32, opacity: Double = 1) -> Color {
            let value = dark ? dark_ : light
            return Color(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                         blue: Double(value & 0xFF) / 255, opacity: opacity)
        }
        if world == "ski" {
            return WidgetLook(ground: hex(0xE3E9F2, 0x111A2E), ink: hex(0x17213A, 0xEEF2FA), muted: hex(0x4E5B78, 0xA1AECB),
                              line: hex(0x1D2943, 0xEEF2FA, opacity: 0.16),
                              flat: hex(0x4E5B78, 0xA1AECB), ok: hex(0x3D6CAE, 0x79A6E3), good: hex(0x2B58A3, 0xCFE1FF),
                              fire: hex(0xC12E5A, 0xFF6B8B), dot: hex(0xE0436E, 0xFF6B8B))
        }
        return WidgetLook(ground: hex(0xDDE4E3, 0x0F252D), ink: hex(0x12303A, 0xE8F0EE), muted: hex(0x4F666C, 0x9BB3B4),
                          line: hex(0x18343F, 0xE8F0EE, opacity: 0.16),
                          flat: hex(0x4F666C, 0x9BB3B4), ok: hex(0x2C7D70, 0x5FB3A1), good: hex(0x1F6F7A, 0xB5EBD8),
                          fire: hex(0xBF4A0A, 0xFF7A2B), dot: hex(0xD9601A, 0xFF7A2B))
    }
}

// The app's two voices and the weight of a score, from `Design/Palette.swift`, at the fixed sizes a widget has room for.
extension Font {
    /// The display voice: wide and heavy.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.expanded)
    }

    /// Figures: condensed, with digits that line up.
    static func figure(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
}

extension Font.Weight {
    /// Alike under 5, a step heavier with every point from there.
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

/// Always one decimal: "7.0" (the app's `Num.one`).
func oneDecimal(_ x: Double) -> String {
    let tenths = Int((x * 10).rounded())
    return "\(tenths / 10).\(abs(tenths % 10))"
}

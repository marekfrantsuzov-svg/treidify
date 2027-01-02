import SwiftUI
import UIKit

/// Treidify brand tokens, taken from the website (web/src/app/globals.css): Galactic Violet #533FF5, Bubblegum Pink
/// #ED74CE, electric-blue ice accent, deep charcoal/black backgrounds. Dark is the default look, as on the web.
/// Green and red are reserved for profit/loss and bullish/bearish, never decoration.
enum Theme {
    // Backgrounds
    static let bg0 = Color(light: Color(hex: 0xF0F0F0), dark: Color(hex: 0x0B0A10))
    static let bg1 = Color(light: Color(hex: 0xEBE8F1), dark: Color(hex: 0x060509))
    static let glowA = Color(light: Color(hex: 0x533FF5, opacity: 0.13), dark: Color(hex: 0x533FF5, opacity: 0.26))
    static let glowB = Color(light: Color(hex: 0xED74CE, opacity: 0.14), dark: Color(hex: 0xED74CE, opacity: 0.11))
    static let glowIce = Color(light: Color(hex: 0x3B82FF, opacity: 0.08), dark: Color(hex: 0x3B82FF, opacity: 0.10))

    // Surfaces
    static let surface = Color(light: Color.white.opacity(0.78), dark: Color(hex: 0x14121B, opacity: 0.86))
    static let surfaceTop = Color(light: Color.white.opacity(0.94), dark: Color(hex: 0x221F2C, opacity: 0.86))
    static let surfaceInset = Color(light: Color(hex: 0xF3F1F8, opacity: 0.9), dark: Color.white.opacity(0.04))
    static let border = Color(light: Color(hex: 0x28185A, opacity: 0.08), dark: Color.white.opacity(0.07))
    static let borderStrong = Color(light: Color(hex: 0x28185A, opacity: 0.14), dark: Color.white.opacity(0.13))
    static let edge = Color(light: Color.white, dark: Color.white.opacity(0.07))

    // Text
    static let text = Color(light: Color(hex: 0x121019), dark: Color(hex: 0xF5F4F8))
    static let text2 = Color(light: Color(hex: 0x484456), dark: Color(hex: 0xB9B5C6))
    static let text3 = Color(light: Color(hex: 0x6F6A80), dark: Color(hex: 0x8A8599))

    // Brand
    static let violet = Color(hex: 0x533FF5)
    static let pink = Color(hex: 0xED74CE)
    static let accent = Color(light: Color(hex: 0x533FF5), dark: Color(hex: 0x8B7BFF))
    static let accent2 = Color(light: Color(hex: 0xED74CE), dark: Color(hex: 0xF08AD8))
    static let ice = Color(light: Color(hex: 0x3B6BFF), dark: Color(hex: 0x6EA8FF))
    static let accentSoft = Color(light: Color(hex: 0x533FF5, opacity: 0.09), dark: Color(hex: 0x8B7BFF, opacity: 0.16))
    static let gradient = LinearGradient(colors: [Color(hex: 0x4A36F0), Color(hex: 0x6D4DF7), Color(hex: 0xB45FE0), Color(hex: 0xED74CE)], startPoint: .leading, endPoint: .trailing)

    // Semantic
    static let up = Color(light: Color(hex: 0x12A36D), dark: Color(hex: 0x2FD08E))
    static let down = Color(light: Color(hex: 0xE0394A), dark: Color(hex: 0xFF5D6C))
    static let upSoft = Color(light: Color(hex: 0x12A36D, opacity: 0.11), dark: Color(hex: 0x2FD08E, opacity: 0.13))
    static let downSoft = Color(light: Color(hex: 0xE0394A, opacity: 0.09), dark: Color(hex: 0xFF5D6C, opacity: 0.13))
    static let warn = Color(light: Color(hex: 0xB7791F), dark: Color(hex: 0xF5B44A))
    static let warnSoft = Color(light: Color(hex: 0xD6901E, opacity: 0.13), dark: Color(hex: 0xF5B44A, opacity: 0.14))
    static let grid = Color(light: Color(hex: 0x28185A, opacity: 0.06), dark: Color.white.opacity(0.055))

    static func pnl(_ v: Double?) -> Color { guard let v else { return text2 }; return v > 0 ? up : v < 0 ? down : text2 }
    static func bias(_ b: String?) -> Color { b == "bullish" ? up : b == "bearish" ? down : text2 }
}

enum Space {
    static let xs: CGFloat = 6
    static let s: CGFloat = 10
    static let m: CGFloat = 16
    static let l: CGFloat = 22
    static let xl: CGFloat = 30
    static let screen: CGFloat = 16
}

enum Radius {
    static let card: CGFloat = 22
    static let inner: CGFloat = 14
    static let pill: CGFloat = 999
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

extension Font {
    /// Inter on the web; SF Pro on iPhone reads the same at these sizes and scales with Dynamic Type.
    static let tTitle = Font.system(.title2, design: .default).weight(.semibold)
    static let tHeadline = Font.system(.headline, design: .default).weight(.semibold)
    static let tBody = Font.system(.subheadline)
    static let tCaption = Font.system(.caption)
    static let tFigure = Font.system(.title, design: .rounded).weight(.semibold).monospacedDigit()
    static let tFigureSmall = Font.system(.headline, design: .rounded).weight(.semibold).monospacedDigit()
}

import SwiftUI

/// KTM 2024/2025 TFT Instrument Palette:
/// Exact factory match to the new KTM 1390 Super Duke / 990 / 390 Gen 3 widescreen TFT display.
struct KTMColors {
    // ─── Factory KTM Race Orange ───────────────────────────────────────
    static let orange = Color(red: 1.0, green: 0.333, blue: 0.0) // Pure KTM Race Orange #FF5500
    static let orangeDark = Color(red: 0.86, green: 0.26, blue: 0.0)
    static let orangeLight = Color(red: 1.0, green: 0.46, blue: 0.12)
    static let orangeSubtle = Color(red: 1.0, green: 0.333, blue: 0.0, opacity: 0.14)
    
    // ─── 2024 TFT Obsidian Dark Backgrounds ────────────────────────────
    static let black = Color(red: 0.04, green: 0.04, blue: 0.05) // OLED Deep Black (#090A0D)
    static let darkGray = Color(red: 0.09, green: 0.10, blue: 0.12) // 2024 TFT Matte Obsidian Tile (#16181E)
    static let surface = Color(red: 0.11, green: 0.12, blue: 0.15) // (#1C1E24)
    static let surfaceVariant = Color(red: 0.13, green: 0.14, blue: 0.18)
    static let surfaceElevated = Color(red: 0.16, green: 0.17, blue: 0.22)
    static let surfaceHighlight = Color(red: 0.20, green: 0.22, blue: 0.27)
    
    // ─── 2024 TFT High-Contrast Typography ────────────────────────────
    static let textPrimary = Color(white: 0.98) // Razor-sharp Crisp White (#FAFAFA)
    static let textSecondary = Color(red: 0.65, green: 0.68, blue: 0.74) // Cool Slate Gray (#A5ACB9)
    static let textTertiary = Color(red: 0.44, green: 0.47, blue: 0.54) // Dim Slate (#707888)
    
    // ─── 2024 TFT High-Vis Indicators ──────────────────────────────────
    static let success = Color(red: 0.17, green: 0.89, blue: 0.24) // 2024 Electric Lime Green (#2CE23E)
    static let tftNeutral = Color(red: 0.17, green: 0.89, blue: 0.24) // Electric Green Neutral 'N'
    static let warning = Color(red: 1.0, green: 0.62, blue: 0.0) // KTM Amber TC/ABS Warning (#FF9E00)
    static let error = Color(red: 1.0, green: 0.14, blue: 0.0) // 2024 Redline Fiery Orange/Red (#FF2400)
    static let info = Color(red: 0.18, green: 0.52, blue: 1.0)
    
    // ─── 2024 Digital Speedometer Specific Accents ────────────────────
    static let tftCard = Color(red: 0.08, green: 0.09, blue: 0.11)
    static let tftCardBorder = Color.white.opacity(0.12)
    static let tftDigitBox = Color(red: 0.12, green: 0.13, blue: 0.16)
    static let tftDigitUnlit = Color(red: 0.28, green: 0.30, blue: 0.36).opacity(0.35)
    static let tftRevGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.12, blue: 0.0), orange],
        startPoint: .leading, endPoint: .trailing
    )
    
    // ─── Gradients ───────────────────────────────────────────────────
    static let orangeGradient = LinearGradient(
        colors: [orangeLight, orange],
        startPoint: .leading, endPoint: .trailing
    )
    
    static let greenGradient = LinearGradient(
        colors: [success, Color(red: 0.0, green: 0.68, blue: 0.30)],
        startPoint: .leading, endPoint: .trailing
    )
    
    static let surfaceGradient = LinearGradient(
        colors: [surfaceVariant, darkGray],
        startPoint: .top, endPoint: .bottom
    )
}

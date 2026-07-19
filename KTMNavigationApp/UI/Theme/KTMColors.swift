import SwiftUI

/// KTM Premium palette: depth, rich blacks, metallic gradients.
struct KTMColors {
    static let orange = Color(red: 1.0, green: 0.4, blue: 0.0) // #FF6600
    static let orangeDark = Color(red: 0.9, green: 0.36, blue: 0.0)
    static let orangeLight = Color(red: 1.0, green: 0.52, blue: 0.2)
    static let orangeSubtle = Color(red: 1.0, green: 0.4, blue: 0.0, opacity: 0.12)
    
    static let black = Color(red: 0.02, green: 0.02, blue: 0.02) // OLED Black
    static let darkGray = Color(red: 0.06, green: 0.06, blue: 0.07) // Elevated Card Surfaces
    static let surface = Color(red: 0.08, green: 0.08, blue: 0.09)
    static let surfaceVariant = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let surfaceElevated = Color(red: 0.13, green: 0.13, blue: 0.15)
    static let surfaceHighlight = Color(red: 0.17, green: 0.17, blue: 0.19)
    
    static let textPrimary = Color(red: 0.94, green: 0.94, blue: 0.94)
    static let textSecondary = Color(red: 0.63, green: 0.63, blue: 0.65)
    static let textTertiary = Color(red: 0.46, green: 0.46, blue: 0.48)
    
    static let success = Color(red: 0.0, green: 0.9, blue: 0.46) // Neon green
    static let warning = Color(red: 1.0, green: 0.6, blue: 0.0) // Rich amber
    static let error = Color(red: 1.0, green: 0.16, blue: 0.16) // Neon red
    static let info = Color(red: 0.16, green: 0.47, blue: 1.0)
    
    static let orangeGradient = LinearGradient(
        colors: [orangeLight, orange],
        startPoint: .leading, endPoint: .trailing
    )
    
    static let greenGradient = LinearGradient(
        colors: [success, Color(red: 0.0, green: 0.64, blue: 0.33)],
        startPoint: .leading, endPoint: .trailing
    )
    
    static let surfaceGradient = LinearGradient(
        colors: [surfaceVariant, darkGray],
        startPoint: .top, endPoint: .bottom
    )
}

import SwiftUI

/// Typographical design system structured according to Apple San Francisco font guidelines:
/// 1. SF Pro Display -> Large headings and titles (>= 20pt)
/// 2. SF Pro Text    -> Body text, buttons, and labels (< 20pt)
/// 3. SF Pro Rounded -> Friendly, modern UI elements & badges
/// 4. SF Mono        -> Technical / code-style text & monospaced telemetry
struct KTMFonts {
    
    // ─── 1. SF Pro Display (Large Headings / Titles) ────────────────────
    
    /// SF Pro Display - Ultra Black (36pt)
    static func displayHero(size: CGFloat = 36) -> Font {
        .system(size: size, weight: .black, design: .default)
    }
    
    /// SF Pro Display - Black (24pt)
    static func titleLarge(size: CGFloat = 24) -> Font {
        .system(size: size, weight: .black, design: .default)
    }
    
    /// SF Pro Display - Heavy (20pt)
    static func titleMedium(size: CGFloat = 20) -> Font {
        .system(size: size, weight: .heavy, design: .default)
    }
    
    // ─── 2. SF Pro Text (Body Text, Buttons, Labels) ────────────────────
    
    /// SF Pro Text - Bold (16pt)
    static func bodyBold(size: CGFloat = 16) -> Font {
        .system(size: size, weight: .bold, design: .default)
    }
    
    /// SF Pro Text - Medium (16pt)
    static func bodyMedium(size: CGFloat = 16) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    
    /// SF Pro Text - Regular (14pt)
    static func bodyRegular(size: CGFloat = 14) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }
    
    /// SF Pro Text - Compact Bold Label (10pt)
    static func labelSmall(size: CGFloat = 10) -> Font {
        .system(size: size, weight: .bold, design: .default)
    }
    
    // ─── 3. SF Pro Rounded (Friendly, Modern UI) ────────────────────────
    
    /// SF Pro Rounded - Bold Title (18pt)
    static func roundedTitle(size: CGFloat = 18) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
    
    /// SF Pro Rounded - Medium Body (14pt)
    static func roundedBody(size: CGFloat = 14) -> Font {
        .system(size: size, weight: .medium, design: .rounded)
    }
    
    /// SF Pro Rounded - Compact Badge (11pt)
    static func roundedBadge(size: CGFloat = 11) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
    
    // ─── 4. SF Mono (Technical / Code-Style Text & Telemetry) ───────────
    
    /// SF Mono - Technical Code & Telemetry Logs (12pt)
    static func monoCode(size: CGFloat = 12) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
    
    /// SF Mono Monospaced Numeric Display (Zero horizontal jitter for Speedometer, Telemetry, ETA)
    static func numericDisplay(size: CGFloat = 32) -> Font {
        .system(size: size, weight: .bold, design: .monospaced).monospacedDigit()
    }
}

// ─── View Modifiers for Ultra-Polished Typography ─────────────────────

extension View {
    /// Applies high-contrast tracked section cap typography for uppercase headers using SF Pro Text
    func ktmSectionCap(tracking: CGFloat = 1.8) -> some View {
        self.font(KTMFonts.labelSmall(size: 11))
            .foregroundColor(KTMColors.textTertiary)
            .tracking(tracking)
    }
    
    /// Applies SF Mono monospaced digit formatting for stable numerical telemetry displays
    func ktmNumericDisplay(size: CGFloat = 28) -> some View {
        self.font(KTMFonts.numericDisplay(size: size))
            .foregroundColor(KTMColors.textPrimary)
    }
    
    /// Applies SF Pro Rounded typography for friendly modern badges
    func ktmRoundedBadge() -> some View {
        self.font(KTMFonts.roundedBadge())
    }
}



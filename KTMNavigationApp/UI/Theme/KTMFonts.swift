import SwiftUI
import CoreText

/// Typographical design system powered by the official KTM brand typeface:
/// **Blender Pro** (designed by Nik Thoenen / Binnenland).
///
/// Available weights:
/// - Heavy (`BlenderPro-Heavy`): Ultra-bold hero numerals, speedometer, and dial titles
/// - Bold (`BlenderPro-Bold`): High-contrast technical headings, cards, and prominent buttons
/// - Medium (`BlenderPro-Medium`): Telemetry stats, labels, and interactive chips
/// - Book (`BlenderPro-Book`): Clean, technical body text and descriptions
/// - Book Italic (`BlenderPro-BookItalic`): Captions, notes, and italicized metadata
struct KTMFonts {
    
    // ─── Font Registration ──────────────────────────────────────────────
    
    private static let registerOnce: Void = {
        let fontNames = [
            "BlenderPro-Heavy",
            "BlenderPro-Bold",
            "BlenderPro-Medium",
            "BlenderPro-Book",
            "BlenderPro-BookItalic"
        ]
        
        for name in fontNames {
            if let fontURL = Bundle.main.url(forResource: name, withExtension: "otf") ??
                             Bundle.main.url(forResource: name, withExtension: "otf", subdirectory: "Fonts") {
                var error: Unmanaged<CFError>?
                CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, &error)
            }
        }
    }()
    
    /// Explicitly trigger font registration (also performed lazily on first access)
    public static func registerFonts() {
        _ = registerOnce
    }
    
    // ─── Weights ────────────────────────────────────────────────────────
    
    enum BlenderWeight {
        case heavy
        case bold
        case medium
        case book
        case bookItalic
        
        var postscriptName: String {
            switch self {
            case .heavy: return "BlenderPro-Heavy"
            case .bold: return "BlenderPro-Bold"
            case .medium: return "BlenderPro-Medium"
            case .book: return "BlenderPro-Book"
            case .bookItalic: return "BlenderPro-BookItalic"
            }
        }
    }
    
    /// Core resolver for Blender Pro font with optical scale calibration
    public static func blender(_ weight: BlenderWeight, size: CGFloat) -> Font {
        _ = registerOnce
        // Blender Pro has a narrower, compact glyph geometry compared to standard iOS UI fonts.
        // Apply an optical sizing calibration so small captions, labels, and telemetry numerals remain crisp and legible.
        let adjustedSize: CGFloat
        if size <= 10.5 {
            adjustedSize = size + 2.0
        } else if size <= 14 {
            adjustedSize = size + 1.5
        } else if size <= 20 {
            adjustedSize = size + 1.0
        } else {
            adjustedSize = size
        }
        return Font.custom(weight.postscriptName, size: adjustedSize)
    }
    
    /// Core resolver returning UIKit UIFont for UIKit components or manual bounding box calculations
    public static func uiBlender(_ weight: BlenderWeight, size: CGFloat) -> UIFont {
        _ = registerOnce
        let adjustedSize: CGFloat
        if size <= 10.5 {
            adjustedSize = size + 2.0
        } else if size <= 14 {
            adjustedSize = size + 1.5
        } else if size <= 20 {
            adjustedSize = size + 1.0
        } else {
            adjustedSize = size
        }
        return UIFont(name: weight.postscriptName, size: adjustedSize) ?? .systemFont(ofSize: adjustedSize, weight: .bold)
    }
    
    // ─── 1. Headings & Hero Titles ──────────────────────────────────────
    
    /// Ultra-heavy hero title (e.g. App Logo, Big Splash headers)
    static func displayHero(size: CGFloat = 34) -> Font {
        blender(.heavy, size: size)
    }
    
    /// Large technical heading (e.g. "RIDECONNECT", bike model name, dialog headers)
    static func titleLarge(size: CGFloat = 22) -> Font {
        blender(.heavy, size: size)
    }
    
    /// Medium technical heading (e.g. section titles, card headers)
    static func titleMedium(size: CGFloat = 18) -> Font {
        blender(.bold, size: size)
    }
    
    // ─── 2. 2024 TFT Numeric & Telemetry Display ────────────────────────
    
    /// Tabular numeric values (Speedometer, Altitude, Heading, Temperature, Distance, Trip stats)
    static func numericDisplay(size: CGFloat = 24) -> Font {
        blender(.heavy, size: size)
    }
    
    /// Large speedometer / main dial readout
    static func tftSpeed(size: CGFloat = 38) -> Font {
        blender(.heavy, size: size)
    }
    
    /// Gear readout (Neutral 'N' or Gear number)
    static func tftGear(size: CGFloat = 40) -> Font {
        blender(.heavy, size: size)
    }
    
    // ─── 3. TFT Labels, Controls & Body ─────────────────────────────────
    
    /// Uppercase technical tag / status cap (e.g. "RIDE MODE", "MENU", "LIVE ECU")
    static func tftHeader(size: CGFloat = 11) -> Font {
        blender(.bold, size: size)
    }
    
    /// Active ride mode / profile name
    static func tftMode(size: CGFloat = 15) -> Font {
        blender(.heavy, size: size)
    }
    
    /// Compact label for stat cards and metadata
    static func labelSmall(size: CGFloat = 11.5) -> Font {
        blender(.medium, size: size)
    }
    
    /// Button and action control text
    static func bodyBold(size: CGFloat = 16) -> Font {
        blender(.bold, size: size)
    }
    
    /// Body medium for descriptions and instructions
    static func bodyMedium(size: CGFloat = 15) -> Font {
        blender(.medium, size: size)
    }
    
    /// Secondary body text
    static func bodyRegular(size: CGFloat = 14) -> Font {
        blender(.book, size: size)
    }
    
    /// Compact badge (12pt)
    static func roundedBadge(size: CGFloat = 12) -> Font {
        blender(.bold, size: size)
    }
    
    /// Medium body rounded / friendly (15pt)
    static func roundedBody(size: CGFloat = 15) -> Font {
        blender(.medium, size: size)
    }
    
    /// Technical code & telemetry logs (13pt)
    static func monoCode(size: CGFloat = 13) -> Font {
        blender(.medium, size: size)
    }
}

// ─── View Modifiers for Ultra-Polished Typography ─────────────────────

extension View {
    /// Applies high-contrast tracked section cap typography for uppercase headers using Blender Pro Bold
    func ktmSectionCap(tracking: CGFloat = 1.6) -> some View {
        self.font(KTMFonts.tftHeader(size: 10))
            .foregroundColor(KTMColors.textTertiary)
            .tracking(tracking)
    }
    
    /// Applies Blender Pro Heavy formatting for stable numerical telemetry displays
    func ktmNumericDisplay(size: CGFloat = 24) -> some View {
        self.font(KTMFonts.numericDisplay(size: size))
            .foregroundColor(KTMColors.textPrimary)
    }
    
    /// Applies Blender Pro typography for badges
    func ktmRoundedBadge() -> some View {
        self.font(KTMFonts.roundedBadge())
    }
}

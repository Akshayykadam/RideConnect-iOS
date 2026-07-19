import SwiftUI

/// Typographical definitions matching the font weight hierarchies.
struct KTMFonts {
    static func titleLarge(size: CGFloat = 24) -> Font {
        .system(size: size, weight: .black, design: .default)
    }
    
    static func titleMedium(size: CGFloat = 20) -> Font {
        .system(size: size, weight: .heavy, design: .default)
    }
    
    static func bodyBold(size: CGFloat = 16) -> Font {
        .system(size: size, weight: .bold, design: .default)
    }
    
    static func bodyMedium(size: CGFloat = 16) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    
    static func bodyRegular(size: CGFloat = 14) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }
    
    static func labelSmall(size: CGFloat = 10) -> Font {
        .system(size: size, weight: .bold, design: .default)
    }
}

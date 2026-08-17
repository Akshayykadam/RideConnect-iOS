import Foundation

public enum SquadCodeGenerator {
    private static let prefixes = ["KTM", "DUKE", "ADV", "RC", "RIDE", "SQUAD"]
    private static let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") // Excluded easily confused: I, O, 0, 1
    
    /// Generates a rider-friendly squad code like "KTM-4829" or "ADV-726".
    public static func generateCode() -> String {
        let prefix = prefixes.randomElement() ?? "KTM"
        let number = Int.random(in: 1000...9999)
        return "\(prefix)-\(number)"
    }
    
    /// Generates a 6-character uppercase alphanumeric code like "KTM789".
    public static func generateShortCode() -> String {
        var result = ""
        for _ in 0..<6 {
            if let char = chars.randomElement() {
                result.append(char)
            }
        }
        return result
    }
    
    /// Normalizes and cleans user-entered squad code (uppercase, trimmed, removes whitespace).
    public static func normalize(_ code: String) -> String {
        code.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
    }
    
    /// Validates if a squad code is well-formed.
    public static func isValid(_ code: String) -> Bool {
        let normalized = normalize(code)
        guard normalized.count >= 4 && normalized.count <= 12 else { return false }
        let regex = try? NSRegularExpression(pattern: "^[A-Z0-9-]+$")
        let range = NSRange(location: 0, length: normalized.utf16.count)
        return regex?.firstMatch(in: normalized, options: [], range: range) != nil
    }
}

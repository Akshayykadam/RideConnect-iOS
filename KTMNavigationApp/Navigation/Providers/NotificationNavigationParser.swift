import Foundation
import UserNotifications

/// Parses incoming navigation notifications from Google Maps, Apple Maps, Waze,
/// OsmAnd, Organic Maps, and Kurviger into structured `NavigationUpdate` models for the KTM TFT screen.
struct NotificationNavigationParser {
    
    static func parseNotification(content: UNNotificationContent) -> NavigationUpdate? {
        let title = content.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let subtitle = content.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = content.body.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let combined = [title, subtitle, body].filter { !$0.isEmpty }.joined(separator: " • ")
        guard !combined.isEmpty else { return nil }
        
        return parseText(title: title, subtitle: subtitle, body: body)
    }
    
    static func parseText(title: String, subtitle: String = "", body: String = "") -> NavigationUpdate? {
        let fullText = "\(title) \(subtitle) \(body)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fullText.isEmpty else { return nil }
        
        let lower = fullText.lowercased()
        let distanceMeters = extractDistanceMeters(from: fullText)
        
        // 1. Check for arrival ONLY IF distance is <= 35m or text explicitly states arrival
        let isExplicitArrivalText = lower.contains("you have arrived") || lower.contains("arrived at destination") || lower.contains("arrived at your destination")
        let containsDestinationClause = lower.contains("destination is on") || lower.contains("destination on the") || lower.contains("arrived")
        
        if isExplicitArrivalText || (containsDestinationClause && distanceMeters <= 35) {
            return NavigationUpdate(
                turnIcon: .end,
                distanceToTurnMeters: 0,
                turnInstruction: body.isEmpty ? title : body,
                turnExtraInfo: "Destination Reached",
                etaMinutes: 0,
                remainingDistanceMeters: 0,
                isActive: true,
                providerName: "External Nav"
            )
        }
        
        // 2. Extract Turn Direction / Icon
        let turnIcon = parseTurnIcon(from: fullText)
        
        // 3. Extract Clean Instruction & Road Name
        let instruction = cleanInstruction(title: title, body: body)
        let roadName = extractRoadName(from: fullText)
        
        return NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: distanceMeters,
            turnInstruction: instruction,
            turnExtraInfo: roadName,
            etaMinutes: max(1, Int(ceil(Double(distanceMeters) / 500.0))),
            remainingDistanceMeters: distanceMeters,
            isActive: true,
            providerName: "Google Maps / Navigation"
        )
    }
    
    // MARK: - Distance Extraction
    
    private static func extractDistanceMeters(from text: String) -> Int {
        // Match patterns like "in 200 m", "200m", "1.5 km", "500 ft", "2 mi"
        let pattern = #"(?:in\s+)?(\d+(?:[.,]\d+)?)\s*(km|kilometers?|m|meters?|mi|miles?|ft|feet)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) else {
            return 100 // default reasonable fallback
        }
        
        guard let numRange = Range(match.range(at: 1), in: text),
              let unitRange = Range(match.range(at: 2), in: text) else {
            return 100
        }
        
        let numStr = String(text[numRange]).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(numStr) else { return 100 }
        
        let unit = String(text[unitRange]).lowercased()
        if unit.hasPrefix("km") {
            return Int(value * 1000.0)
        } else if unit.hasPrefix("m") && !unit.hasPrefix("mi") {
            return Int(value)
        } else if unit.hasPrefix("mi") {
            return Int(value * 1609.34)
        } else if unit.hasPrefix("ft") {
            return Int(value * 0.3048)
        }
        
        return Int(value)
    }
    
    // MARK: - Turn Direction Extraction
    
    private static func parseTurnIcon(from text: String) -> TurnIcon {
        let lower = text.lowercased()
        
        // Destination side turn checks for non-arrival cases (distance > 35m)
        if lower.contains("destination is on the left") || lower.contains("destination on the left") {
            return .turnLeft
        }
        if lower.contains("destination is on the right") || lower.contains("destination on the right") {
            return .turnRight
        }
        
        // U-turns
        if lower.contains("u-turn") || lower.contains("uturn") {
            if lower.contains("left") { return .uturnLeft }
            return .uturnRight
        }
        
        // Roundabouts
        if lower.contains("roundabout") || lower.contains("rotary") || lower.contains("traffic circle") {
            let isLht = isLeftHandTraffic()
            if lower.contains("2nd exit") || lower.contains("second exit") {
                return isLht ? .roundaboutLhtExit2 : .roundaboutRhtExit2
            } else if lower.contains("3rd exit") || lower.contains("third exit") {
                return isLht ? .roundaboutLhtExit3 : .roundaboutRhtExit3
            } else if lower.contains("4th exit") || lower.contains("fourth exit") {
                return isLht ? .roundaboutLhtExit4 : .roundaboutRhtExit4
            }
            return isLht ? .roundaboutLhtExit1 : .roundaboutRhtExit1
        }
        
        // Sharp turns
        if lower.contains("sharp left") || lower.contains("hard left") {
            return .sharpLeft
        }
        if lower.contains("sharp right") || lower.contains("hard right") {
            return .turnRight
        }
        
        // Keep Left / Keep Right / Slight / Highway forks
        if lower.contains("slight left") || lower.contains("keep left") || lower.contains("stay left") || lower.contains("bear left") || lower.contains("fork left") || lower.contains("ramp left") || lower.contains("exit left") {
            return .keepLeft
        }
        if lower.contains("slight right") || lower.contains("keep right") || lower.contains("stay right") || lower.contains("bear right") || lower.contains("fork right") || lower.contains("ramp right") || lower.contains("exit right") {
            return .keepRight
        }
        
        // Standard & Contextual Left turns ("turn left", "take left", "make left", "left onto", "left on ", "left at", "1st left", "left towards")
        if lower.contains("turn left") || lower.contains("take left") || lower.contains("make left") || lower.contains("take a left") || lower.contains("take the left") || lower.contains("left onto") || lower.contains("left on ") || lower.contains("left at") || lower.contains("left towards") || lower.contains("left turn") || lower.range(of: "\\b\\d+(?:st|nd|rd|th)?\\s+left\\b", options: .regularExpression) != nil {
            return .turnLeft
        }
        
        // Standard & Contextual Right turns ("turn right", "take right", "make right", "right onto", "right on ", "right at", "1st right", "right towards")
        if lower.contains("turn right") || lower.contains("take right") || lower.contains("make right") || lower.contains("take a right") || lower.contains("take the right") || lower.contains("right onto") || lower.contains("right on ") || lower.contains("right at") || lower.contains("right towards") || lower.contains("right turn") || lower.range(of: "\\b\\d+(?:st|nd|rd|th)?\\s+right\\b", options: .regularExpression) != nil {
            return .turnRight
        }
        
        // Standalone 'left' or 'right' keyword fallback if no conflicting straight terms
        if lower.contains("left") && !lower.contains("right") && !lower.contains("straight") {
            return .turnLeft
        }
        if lower.contains("right") && !lower.contains("left") && !lower.contains("straight") {
            return .turnRight
        }
        
        // Head / Straight
        if lower.contains("head") || lower.contains("continue") || lower.contains("straight") || lower.contains("follow") {
            return .goStraight
        }
        
        return .goStraight
    }
    
    private static func cleanInstruction(title: String, body: String) -> String {
        if !body.isEmpty && body.count > 5 {
            return body
        }
        if !title.isEmpty {
            return title
        }
        return "Follow motorcycle route"
    }
    
    private static func extractRoadName(from text: String) -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"(?:onto|on|towards?|at|into|for|to)\s+([A-Z0-9\s/.-]+)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: clean, options: [], range: NSRange(clean.startIndex..., in: clean)),
           let roadRange = Range(match.range(at: 1), in: clean) {
            let candidate = String(clean[roadRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty && candidate.count < 32 {
                return candidate
            }
        }
        
        let lower = clean.lowercased()
        let isActionInstruction = lower.hasPrefix("turn") || lower.hasPrefix("take") || lower.hasPrefix("keep") || lower.hasPrefix("head") || lower.hasPrefix("continue") || lower.hasPrefix("slight") || lower.hasPrefix("sharp") || lower.hasPrefix("make") || lower.hasPrefix("bear") || lower.hasPrefix("follow") || lower.hasPrefix("merge")
        
        if !isActionInstruction && clean.count <= 30 && !clean.isEmpty {
            return clean
        }
        
        return "KTM Motorcycle Route"
    }
    
    private static func isLeftHandTraffic() -> Bool {
        let lhtCountries: Set<String> = [
            "IN", "GB", "UK", "AU", "NZ", "JP", "ZA", "IE", "TH", "ID", "MY", "SG", "PK", "BD", "LK", "NP", "CY", "MT", "KE", "JM", "BS"
        ]
        if let country = Locale.current.region?.identifier.uppercased(), lhtCountries.contains(country) {
            return true
        }
        return false
    }
}

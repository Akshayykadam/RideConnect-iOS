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
        let rawTexts = [title, subtitle, body].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !rawTexts.isEmpty else { return nil }
        
        let fullText = rawTexts.joined(separator: " ")
        let lower = fullText.lowercased()
        
        // 1. Maneuver Distance Extraction (Separate from trip summary)
        let turnDistance = parseTurnDistance(texts: rawTexts) ?? 100
        
        // 2. Check for arrival ONLY IF distance is <= 35m or text explicitly states arrival
        let isExplicitArrivalText = lower.contains("you have arrived") || lower.contains("arrived at destination") || lower.contains("arrived at your destination")
        let containsDestinationClause = lower.contains("destination is on") || lower.contains("destination on the") || lower.contains("arrived")
        
        if isExplicitArrivalText || (containsDestinationClause && turnDistance <= 35) {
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
        
        // 3. Extract Turn Direction / Icon
        let turnIcon = parseTurnIcon(from: fullText, texts: rawTexts)
        
        // 4. Extract Clean Instruction & Road Name
        let instruction = extractInstruction(texts: rawTexts, fullText: fullText)
        let roadName = extractRoadName(texts: rawTexts, fullText: fullText)
        
        // 5. Trip Summary (Remaining distance and ETA)
        let (remainingDist, parsedEta) = parseRemainingDistanceAndEta(texts: rawTexts, turnDistance: turnDistance)
        let finalEta = parsedEta > 0 ? parsedEta : max(1, Int(ceil(Double(remainingDist) / 500.0)))
        
        return NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: turnDistance,
            turnInstruction: instruction,
            turnExtraInfo: roadName,
            etaMinutes: finalEta,
            remainingDistanceMeters: remainingDist,
            isActive: true,
            providerName: "Google Maps / Navigation"
        )
    }
    
    // MARK: - Maneuver Distance Parsing
    
    private static func parseTurnDistance(texts: [String]) -> Int? {
        // 1. Check title/instruction lines (non-summary lines first)
        for text in texts {
            let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if isTripSummaryLine(lower) { continue }
            
            if let dist = parseManeuverDistanceFromString(lower) {
                return dist
            }
        }
        
        // 2. If no distance found in non-summary lines, check leading distance in summary line
        // (e.g. "20 m • ETA 2 min" -> 20m)
        if let summaryLine = texts.first(where: { isTripSummaryLine($0.lowercased()) }) {
            let parts = summaryLine.components(separatedBy: CharacterSet(charactersIn: "·•-–—"))
            if let firstPart = parts.first {
                if let dist = parseManeuverDistanceFromString(firstPart.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)) {
                    return dist
                }
            }
        }
        
        return nil
    }
    
    private static func parseManeuverDistanceFromString(_ text: String) -> Int? {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Immediate 0m keywords
        if lower == "now" || lower == "turn now" || lower == "immediately" || lower == "in 0 m" || lower == "0 m" || lower == "0m" {
            return 0
        }
        
        // Meters (e.g. "50 m", "in 50 m", "50m", "50 meters", "50m - turn left")
        let mPattern = #"(?:in\s+)?(\d+)\s*m(?!k)(?:\b|eter|etre)"#
        if let regex = try? NSRegularExpression(pattern: mPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
           let r = Range(match.range(at: 1), in: lower) {
            return Int(lower[r])
        }
        
        // Kilometers (e.g. "1.5 km", "in 1.5 km", "1,5 km")
        let kmPattern = #"(?:in\s+)?(\d+(?:[.,]\d+)?)\s*km\b"#
        if let regex = try? NSRegularExpression(pattern: kmPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
           let r = Range(match.range(at: 1), in: lower) {
            let numStr = String(lower[r]).replacingOccurrences(of: ",", with: ".")
            if let val = Double(numStr) {
                return Int(val * 1000.0)
            }
        }
        
        // Miles
        let miPattern = #"(?:in\s+)?(\d+(?:[.,]\d+)?)\s*mi(?:le|les)?\b"#
        if let regex = try? NSRegularExpression(pattern: miPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
           let r = Range(match.range(at: 1), in: lower) {
            let numStr = String(lower[r]).replacingOccurrences(of: ",", with: ".")
            if let val = Double(numStr) {
                return Int(val * 1609.34)
            }
        }
        
        // Feet
        let ftPattern = #"(?:in\s+)?(\d+(?:[.,]\d+)?)\s*ft(?:eet)?\b"#
        if let regex = try? NSRegularExpression(pattern: ftPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
           let r = Range(match.range(at: 1), in: lower) {
            let numStr = String(lower[r]).replacingOccurrences(of: ",", with: ".")
            if let val = Double(numStr) {
                return Int(val * 0.3048)
            }
        }
        
        return nil
    }
    
    private static func isTripSummaryLine(_ lower: String) -> Bool {
        let hasTime = lower.contains("min") || lower.contains("hr") || lower.contains("hour") || lower.contains("eta") || lower.contains("arriv")
        let hasDist = lower.range(of: #"\b\d+(?:[.,]\d+)?\s*(?:km|mi|m)\b"#, options: .regularExpression) != nil
        return hasTime || hasDist || lower.contains("remaining") || lower.contains("total")
    }
    
    // MARK: - Trip Remaining Distance & ETA Parsing
    
    private static func parseRemainingDistanceAndEta(texts: [String], turnDistance: Int) -> (remainingMeters: Int, etaMinutes: Int) {
        let allJoined = texts.joined(separator: " • ").lowercased()
        
        // 1. ETA Minutes extraction from ANY text line
        var etaMin = 0
        let hrPattern = #"(\d+)\s*(?:hr|hour)"#
        if let regex = try? NSRegularExpression(pattern: hrPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: allJoined, options: [], range: NSRange(allJoined.startIndex..., in: allJoined)),
           let r = Range(match.range(at: 1), in: allJoined),
           let hrs = Int(allJoined[r]) {
            etaMin += hrs * 60
        }
        let minPattern = #"(\d+)\s*min"#
        if let regex = try? NSRegularExpression(pattern: minPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: allJoined, options: [], range: NSRange(allJoined.startIndex..., in: allJoined)),
           let r = Range(match.range(at: 1), in: allJoined),
           let mins = Int(allJoined[r]) {
            etaMin += mins
        }
        
        // 2. Remaining Distance: Search across all lines
        var remDist: Int? = nil
        
        // Priority A: Explicit remaining/total distance keywords (e.g. "Remaining: 4.2 km" or "4.2 km remaining")
        let explicitRemPattern = #"(?:remaining|total|left|dest(?:ination)?)\s*[:•·\-]?\s*(\d+(?:[.,]\d+)?)\s*(km|mi|m)\b|(\d+(?:[.,]\d+)?)\s*(km|mi|m)\s*(?:remaining|left|total)"#
        if let regex = try? NSRegularExpression(pattern: explicitRemPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: allJoined, options: [], range: NSRange(allJoined.startIndex..., in: allJoined)) {
            var numStr: String?
            var unit: String?
            if let r1 = Range(match.range(at: 1), in: allJoined), !allJoined[r1].isEmpty,
               let r2 = Range(match.range(at: 2), in: allJoined), !allJoined[r2].isEmpty {
                numStr = String(allJoined[r1])
                unit = String(allJoined[r2]).lowercased()
            } else if let r3 = Range(match.range(at: 3), in: allJoined), !allJoined[r3].isEmpty,
                      let r4 = Range(match.range(at: 4), in: allJoined), !allJoined[r4].isEmpty {
                numStr = String(allJoined[r3])
                unit = String(allJoined[r4]).lowercased()
            }
            if let n = numStr?.replacingOccurrences(of: ",", with: "."), let val = Double(n) {
                if unit == "km" { remDist = Int(val * 1000.0) }
                else if unit == "mi" { remDist = Int(val * 1609.34) }
                else { remDist = Int(val) }
            }
        }
        
        // Priority B: Scan each line for km or mi values (total route is almost always in km/mi)
        if remDist == nil {
            for text in texts {
                let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let kmPattern = #"(\d+(?:[.,]\d+)?)\s*km\b"#
                if let regex = try? NSRegularExpression(pattern: kmPattern, options: .caseInsensitive),
                   let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
                   let r = Range(match.range(at: 1), in: lower) {
                    let numStr = String(lower[r]).replacingOccurrences(of: ",", with: ".")
                    if let val = Double(numStr) {
                        remDist = Int(val * 1000.0)
                        break
                    }
                }
                
                let miPattern = #"(\d+(?:[.,]\d+)?)\s*mi(?:le|les)?\b"#
                if let regex = try? NSRegularExpression(pattern: miPattern, options: .caseInsensitive),
                   let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
                   let r = Range(match.range(at: 1), in: lower) {
                    let numStr = String(lower[r]).replacingOccurrences(of: ",", with: ".")
                    if let val = Double(numStr) {
                        remDist = Int(val * 1609.34)
                        break
                    }
                }
            }
        }
        
        // Priority C: Check summary lines for meters (must be in a summary context, not a turn maneuver)
        if remDist == nil {
            for text in texts {
                let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                if (lower.contains("min") || lower.contains("eta") || lower.contains("·") || lower.contains("•")) &&
                   !lower.contains("turn") && !lower.contains("onto") && !lower.contains("take") {
                    let mPattern = #"(?:·|-|•|\()\s*(\d+)\s*m\b|(\d+)\s*m\s*(?:·|-|•|\))"#
                    if let regex = try? NSRegularExpression(pattern: mPattern, options: .caseInsensitive),
                       let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)) {
                        for i in 1...2 {
                            if let r = Range(match.range(at: i), in: lower), !lower[r].isEmpty, let m = Int(lower[r]) {
                                remDist = m
                                break
                            }
                        }
                    }
                }
                if remDist != nil { break }
            }
        }
        
        let finalRemaining = remDist ?? turnDistance
        let finalEta = etaMin > 0 ? etaMin : max(1, Int(ceil(Double(finalRemaining) / 500.0)))
        return (finalRemaining, finalEta)
    }
    
    // MARK: - Turn Direction Extraction
    
    private static func parseTurnIcon(from text: String, texts: [String]) -> TurnIcon {
        let lower = text.lowercased()
        
        // 1. Destination side turn checks for non-arrival cases
        if lower.contains("destination is on the left") || lower.contains("destination on the left") {
            return .turnLeft
        }
        if lower.contains("destination is on the right") || lower.contains("destination on the right") {
            return .turnRight
        }
        
        // 2. U-turns (use word boundary regex to prevent substring collisions)
        let isUturn = lower.range(of: #"\bu-?turn\b"#, options: .regularExpression) != nil
        if isUturn {
            if lower.contains("left") { return .uturnLeft }
            if lower.contains("right") { return .uturnRight }
            return isLeftHandTraffic() ? .uturnRight : .uturnLeft
        }
        
        // 3. Roundabouts
        // Only classify as roundabout if explicit roundabout keywords are present, or explicit ordinal roundabout exit phrasing
        let hasRoundaboutKeyword = lower.contains("roundabout") || lower.contains("rotary") || lower.contains("traffic circle") || lower.contains("round-about") || lower.contains("round about")
        let hasRoundaboutExitPhrase = lower.range(of: #"\btake\s+(?:the\s+)?(?:\d+(?:st|nd|rd|th)?|first|second|third|fourth|fifth|sixth)\s+exit\b"#, options: .regularExpression) != nil &&
            (hasRoundaboutKeyword || (!lower.contains("highway") && !lower.contains("freeway") && !lower.contains("expressway") && !lower.contains("motorway") && !lower.contains("off-ramp") && !lower.contains("off ramp")))
        
        if hasRoundaboutKeyword || hasRoundaboutExitPhrase {
            let isLht = isLeftHandTraffic()
            
            // Check for explicit directional clauses inside roundabout instruction first
            if lower.contains("turn left") || (lower.contains("left") && !lower.contains("right") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 1, isLht: true) : TurnIcon.forRoundabout(exitNumber: 3, isLht: false)
            }
            if lower.contains("turn right") || (lower.contains("right") && !lower.contains("left") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 3, isLht: true) : TurnIcon.forRoundabout(exitNumber: 1, isLht: false)
            }
            if lower.contains("continue straight") || lower.contains("go straight") || lower.contains("straight") {
                return TurnIcon.forRoundabout(exitNumber: 2, isLht: isLht)
            }
            
            // Parse exit number
            let pattern = #"(?:take\s+(?:the\s+)?(\d+)(?:st|nd|rd|th)?\s+exit|take\s+(\d+)\s+exit|(\d+)(?:st|nd|rd|th)?\s+exit|exit\s+(\d+))"#
            var exitNum: Int = 2 // default to straight-through exit 2 (Sector 8)
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)) {
                var exitStr: String?
                for idx in 1...4 {
                    if let r = Range(match.range(at: idx), in: lower), !lower[r].isEmpty {
                        exitStr = String(lower[r])
                        break
                    }
                }
                if let rawExit = exitStr.flatMap(Int.init) {
                    exitNum = rawExit
                }
            } else if lower.contains("1st") || lower.contains("first") || lower.contains(" 1 exit") {
                exitNum = 1
            } else if lower.contains("2nd") || lower.contains("second") || lower.contains(" 2 exit") {
                exitNum = 2
            } else if lower.contains("3rd") || lower.contains("third") || lower.contains(" 3 exit") {
                exitNum = 3
            } else if lower.contains("4th") || lower.contains("fourth") || lower.contains(" 4 exit") {
                exitNum = 4
            } else if lower.contains("5th") || lower.contains("fifth") || lower.contains(" 5 exit") {
                exitNum = 5
            } else if lower.contains("6th") || lower.contains("sixth") || lower.contains(" 6 exit") {
                exitNum = 6
            }
            return TurnIcon.forRoundabout(exitNumber: exitNum, isLht: isLht)
        }
        
        // 4. Highway Exits & Highway Forks (must be handled before generic turn keywords)
        if lower.contains("exit right") || lower.contains("take exit on the right") || lower.contains("take exit on right") || lower.contains("off-ramp") || lower.contains("off ramp") || lower.contains("take exit") || lower.contains("take the exit") || lower.range(of: #"\bexit\s+\d+\b"#, options: .regularExpression) != nil {
            if lower.contains("left") {
                return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
            }
            return .exitRight
        }
        if lower.contains("exit left") || lower.contains("take exit on the left") || lower.contains("take exit on left") {
            return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
        }
        if lower.contains("fork left") || lower.contains("lane fork left") {
            return .laneForkLeft
        }
        if lower.contains("fork right") || lower.contains("lane fork right") {
            return .laneForkRight
        }
        if lower.contains("three-way fork") || lower.contains("3-way fork") {
            return .forkThreeWay
        }
        
        // 5. Sharp turns
        if lower.contains("sharp left") || lower.contains("hard left") {
            return .sharpLeft
        }
        if lower.contains("sharp right") || lower.contains("hard right") {
            return .turnRight
        }
        
        // 6. Keep Left / Keep Right / Slight / Highway forks
        if lower.contains("slight left") || lower.contains("keep left") || lower.contains("stay left") || lower.contains("bear left") || lower.contains("ramp left") {
            return .keepLeft
        }
        if lower.contains("slight right") || lower.contains("keep right") || lower.contains("stay right") || lower.contains("bear right") || lower.contains("ramp right") {
            return .keepRight
        }
        
        // 7. Standard & Contextual Left turns (e.g. "take 2nd left", "turn left", "left onto")
        if lower.contains("turn left") || lower.contains("take left") || lower.contains("make left") || lower.contains("take a left") || lower.contains("take the left") || lower.contains("left onto") || lower.contains("left on ") || lower.contains("left at") || lower.contains("left towards") || lower.contains("left turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)left\b"#, options: .regularExpression) != nil {
            return .turnLeft
        }
        
        // 8. Standard & Contextual Right turns (e.g. "take 2nd right", "turn right", "right onto")
        if lower.contains("turn right") || lower.contains("take right") || lower.contains("make right") || lower.contains("take a right") || lower.contains("take the right") || lower.contains("right onto") || lower.contains("right on ") || lower.contains("right at") || lower.contains("right towards") || lower.contains("right turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)right\b"#, options: .regularExpression) != nil {
            return .turnRight
        }
        
        // 9. Standalone 'left' or 'right' keyword fallback if no conflicting straight terms
        if lower.contains("left") && !lower.contains("right") && !lower.contains("straight") {
            return .turnLeft
        }
        if lower.contains("right") && !lower.contains("left") && !lower.contains("straight") {
            return .turnRight
        }
        
        // 10. Merge / Lane / Head / Straight / Ferry
        if lower.contains("merge") || lower.contains("lane") || lower.contains("switch lane") {
            return .switchLane
        }
        if lower.contains("head") {
            return .headTo
        }
        if lower.contains("ferry") {
            return .ferry
        }
        if lower.contains("straight") || lower.contains("continue") || lower.contains("follow") {
            return .goStraight
        }
        
        return .goStraight
    }
    
    private static func cleanInstructionText(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip repeated leading distance tokens e.g. "420 m • 420 m • Turn left..." or "In 200m • Turn left..."
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[•·\-\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result.isEmpty ? text : result
    }

    private static func extractInstruction(texts: [String], fullText: String) -> String {
        // Priority 1: Text containing explicit direction words
        for text in texts {
            let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if isTripSummaryLine(lower) || isTimingOrDistanceOnly(lower) { continue }
            
            if lower.contains("left") || lower.contains("right") || lower.contains("straight") ||
               lower.contains("u-turn") || lower.contains("roundabout") || lower.contains("exit") ||
               lower.contains("keep") || lower.contains("head") || lower.contains("continue") ||
               lower.contains("merge") || lower.contains("destination") || lower.contains("arriving") ||
               lower.contains("arrived") || lower.contains("onto") || lower.contains("toward") {
                return cleanInstructionText(text)
            }
        }
        
        // Priority 2: Text containing road keywords
        for text in texts {
            let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if isTripSummaryLine(lower) || isTimingOrDistanceOnly(lower) { continue }
            
            if lower.contains("road") || lower.contains("street") || lower.contains("ave") ||
               lower.contains("highway") || lower.contains("hwy") || lower.contains("dr") ||
               lower.contains("way") || lower.contains("blvd") || lower.contains("lane") ||
               lower.contains("rd") || lower.contains("marg") || lower.contains("path") {
                return cleanInstructionText(text)
            }
        }
        
        // Priority 3: First text that is not just timing or distance
        for text in texts {
            let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if !isTripSummaryLine(lower) && !isTimingOrDistanceOnly(lower) {
                return cleanInstructionText(text)
            }
        }
        
        return texts.first.map(cleanInstructionText) ?? "Follow motorcycle route"
    }
    
    private static func extractRoadName(texts: [String], fullText: String) -> String {
        let clean = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"(?:onto|on|towards?|at|into|for|to)\s+([A-Z0-9\s/.-]+)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: clean, options: [], range: NSRange(clean.startIndex..., in: clean)),
           let roadRange = Range(match.range(at: 1), in: clean) {
            let candidate = String(clean[roadRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty && candidate.count < 32 {
                return candidate
            }
        }
        
        for text in texts {
            let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if isTripSummaryLine(lower) || isTimingOrDistanceOnly(lower) { continue }
            let isAction = lower.hasPrefix("turn") || lower.hasPrefix("take") || lower.hasPrefix("keep") || lower.hasPrefix("head") || lower.hasPrefix("continue")
            if !isAction && text.count <= 30 && !text.isEmpty {
                return text
            }
        }
        
        return "KTM Motorcycle Route"
    }
    
    private static func isTimingOrDistanceOnly(_ lower: String) -> Bool {
        return lower == "now" || lower == "turn now" || lower == "immediately" ||
               lower.range(of: #"^(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)$"#, options: .regularExpression) != nil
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


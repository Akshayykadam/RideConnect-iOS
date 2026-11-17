import Foundation
import os.log

/// Encodes domain objects into byte payloads for KTM TFT BLE characteristics.
///
/// Payloads are then encrypted by AESChallengeAuth.encryptPayload() which adds
/// the 16-byte random header + AES block padding + encryption. The encoder itself
/// must produce the SAME raw bytes as the Android KtmProtocolEncoder — no double-wrapping.
struct KTMProtocolEncoder {
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "ProtocolEncoder")
    
    // ─── Navigation State (0703) ─────────────────────────────────────
    
    /// Raw 2-byte navigation state. encryptPayload will wrap + encrypt.
    static func encodeNavigationState(_ state: NavigationStateData) -> Data {
        state.data
    }
    
    // ─── Turn Icon (0704) ────────────────────────────────────────────
    
    /// Encodes a turn icon with visibility byte prefix.
    /// Layout: [0x03 (visible), iconCode] or [0x01 (hidden)]
    /// Inverts left/right icons if `invert_turn_icons` user preference is enabled (for KTM TFT SW 4.1 / Gen 2).
    static func encodeTurnIcon(_ icon: TurnIcon, inverted: Bool? = nil) -> Data {
        let shouldInvert = inverted ?? UserDefaults.standard.bool(forKey: "invert_turn_icons")
        let effectiveIcon = shouldInvert ? icon.inverted : icon
        if effectiveIcon == .none {
            return Data([0x01]) // Hidden/NONE
        }
        return Data([0x03, UInt8(effectiveIcon.rawValue)]) // Visible + icon code
    }
    
    // ─── Turn Distance (0705) ────────────────────────────────────────
    
    /// Encodes distance-to-turn as formatted string with visibility byte.
    /// Layout: [0x03 (visible), ASCII "150 m"] or [0x01 (hidden)]
    static func encodeTurnDistance(_ distanceMeters: Int) -> Data {
        if distanceMeters < 0 {
            return Data([0x01]) // Hidden/NONE
        }
        let str = DistanceQuantizer.formatTurnDistanceForTft(distanceMeters)
        return encodeStringWithVisibility(str)
    }
    
    // ─── Turn Extra Info (0706) ──────────────────────────────────────
    
    /// Encodes extra info text with visibility byte, max 16 chars.
    static func encodeTurnExtraInfo(_ text: String) -> Data {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return Data([0x01]) // Hidden/NONE
        }
        let truncated = trimmed.count > 16 ? String(trimmed.prefix(14)) + ".." : trimmed
        return encodeStringWithVisibility(truncated)
    }
    
    // ─── Turn Info (0707) ────────────────────────────────────
    
    /// Encodes turn instruction text with visibility byte, max 30 chars.
    static func encodeTurnInfo(_ text: String) -> Data {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return Data([0x01]) // Hidden/NONE
        }
        let truncated = trimmed.count > 30 ? String(trimmed.prefix(27)) + "..." : trimmed
        return encodeStringWithVisibility(truncated)
    }
    
    // ─── ETA (0708) ──────────────────────────────────────────────────
    
    /// Encodes ETA as formatted string with visibility byte.
    static func encodeEta(_ etaMinutes: Int) -> Data {
        if etaMinutes < 0 {
            return Data([0x01]) // Hidden/NONE
        }
        let str: String
        if etaMinutes == 0 {
            str = "0 min"
        } else if etaMinutes >= 60 {
            let hours = etaMinutes / 60
            let mins = etaMinutes % 60
            str = mins > 0 ? "\(hours) h \(mins) m" : "\(hours) h"
        } else {
            str = "\(etaMinutes) min"
        }
        return encodeStringWithVisibility(str)
    }
    
    // ─── Remaining Distance (0709) ───────────────────────────────────
    
    /// Encodes remaining distance as formatted string with visibility byte.
    static func encodeRemainingDistance(_ distanceMeters: Int) -> Data {
        if distanceMeters < 0 {
            return Data([0x01]) // Hidden/NONE
        }
        let str = DistanceQuantizer.formatRemainingDistanceForTft(distanceMeters)
        return encodeStringWithVisibility(str)
    }
    
    // ─── TBT Response (070C) ─────────────────────────────────────────
    
    /// Response code sent to TFT for TBT command acknowledgement.
    /// Android sends 1 byte: [responseCode.toByte()]
    static func encodeTbtResponse(_ responseCode: Int) -> Data {
        Data([UInt8(responseCode & 0xFF)])
    }
    
    // ─── Notification Forwarding (070A) ──────────────────────────────
    
    /// Encodes a notification string for the TFT display.
    static func encodeNotification(_ text: String) -> Data {
        let cleanTitle = text.count > 16 ? String(text.prefix(14)) + ".." : text
        let titleBytes = encodeStringToAscii(cleanTitle)
        var result = Data([0x03, 0x01]) // Visible + icon type
        result.append(titleBytes)
        return result
    }
    
    // ─── PRPC Telemetry Encoding ─────────────────────────────────────
    
    /// Encode PRPC Subscribe payload.
    static func encodePrpcSubscribe(datapointId: Int16, intervalMs: Int32, transactionId: UInt8) -> Data {
        var data = Data(count: 10)
        data[0] = 3 // Action 3 = Subscribe
        data[1] = 0
        data[2] = transactionId
        data[3] = 6 // Payload length: 2 (ID) + 4 (interval)
        
        var dpId = datapointId
        data.replaceSubrange(4..<6, with: Data(bytes: &dpId, count: 2))
        
        var interval = intervalMs
        data.replaceSubrange(6..<10, with: Data(bytes: &interval, count: 4))
        
        return data
    }
    
    /// Encode PRPC Start payload.
    static func encodePrpcStart(transactionId: UInt8) -> Data {
        Data([4, 0, transactionId, 0])
    }
    
    // ═══ Internal Helpers ════════════════════════════════════════════
    
    /// Encodes a string with a visibility prefix byte, matching Android's encodeStringWithVisibility.
    /// Layout: [0x03 (visible), ASCII bytes...] or [0x01 (hidden)]
    private static func encodeStringWithVisibility(_ value: String?) -> Data {
        guard let value = value, !value.isEmpty else {
            return Data([0x01]) // Hidden/NONE
        }
        let asciiBytes = encodeStringToAscii(value)
        var result = Data([0x03]) // Visible/FULL
        result.append(asciiBytes)
        return result
    }
    
    /// Converts a string to pure ASCII bytes, stripping diacritics.
    private static func encodeStringToAscii(_ input: String) -> Data {
        Data(normalizeToAscii(input, maxLength: 100).utf8)
    }
    
    /// Formats distance for the TFT display, matching Android's formatDistanceForTft and respecting user unit preference.
    private static func formatDistanceForTft(_ distanceMeters: Int) -> String {
        if distanceMeters < 0 {
            return "-- m"
        }
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        if useMetric {
            if distanceMeters >= 1000 {
                return String(format: "%.1f km", Double(distanceMeters) / 1000.0)
            }
            return "\(distanceMeters) m"
        } else {
            let feet = Double(distanceMeters) * 3.28084
            let miles = feet / 5280.0
            if miles >= 0.5 {
                return String(format: "%.1f mi", miles)
            }
            return "\(Int(feet)) ft"
        }
    }
    
    /// Normalizes a string to ASCII for the KTM TFT display.
    /// Strips diacritics, replaces special chars, truncates to maxLength.
    static func normalizeToAscii(_ input: String, maxLength: Int) -> String {
        let folded = input.folding(options: .diacriticInsensitive, locale: .current)
        
        var result = ""
        for char in folded {
            if char.asciiValue != nil {
                result.append(char)
            } else {
                switch char {
                case "\u{00E4}", "\u{00E0}", "\u{00E1}", "\u{00E2}", "\u{00E3}", "\u{00E5}": result.append("a")
                case "\u{00C4}", "\u{00C0}", "\u{00C1}", "\u{00C2}", "\u{00C3}", "\u{00C5}": result.append("A")
                case "\u{00F6}", "\u{00F2}", "\u{00F3}", "\u{00F4}", "\u{00F5}": result.append("o")
                case "\u{00D6}", "\u{00D2}", "\u{00D3}", "\u{00D4}", "\u{00D5}": result.append("O")
                case "\u{00FC}", "\u{00F9}", "\u{00FA}", "\u{00FB}": result.append("u")
                case "\u{00DC}", "\u{00D9}", "\u{00DA}", "\u{00DB}": result.append("U")
                case "\u{00EB}", "\u{00E8}", "\u{00E9}", "\u{00EA}": result.append("e")
                case "\u{00C8}", "\u{00C9}", "\u{00CA}", "\u{00CB}": result.append("E")
                case "\u{00EF}", "\u{00EC}", "\u{00ED}", "\u{00EE}": result.append("i")
                case "\u{00CC}", "\u{00CD}", "\u{00CE}", "\u{00CF}": result.append("I")
                case "\u{00F1}": result.append("n")
                case "\u{00D1}": result.append("N")
                case "\u{00DF}": result.append("ss")
                case "\u{00E7}": result.append("c")
                case "\u{00C7}": result.append("C")
                case "\u{2014}", "\u{2013}": result.append("-")
                case "\u{2018}", "\u{2019}": result.append("'")
                case "\u{2022}", "\u{00B7}": result.append(" - ")
                case "\u{2192}", "\u{2191}", "\u{2190}", "\u{2193}": result.append(" ")
                case "\u{00A0}", "\u{2007}", "\u{202F}", "\u{2002}", "\u{2003}", "\u{2009}":
                    result.append(" ")
                default: result.append(" ")
                }
            }
        }
        
        // Clean up multi-space artifacts
        while result.contains("  ") {
            result = result.replacingOccurrences(of: "  ", with: " ")
        }
        
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > maxLength {
            return String(trimmed.prefix(maxLength))
        }
        
        return trimmed
    }
}

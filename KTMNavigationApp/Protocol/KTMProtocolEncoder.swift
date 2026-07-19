import Foundation
import os.log

/// Encodes domain objects into byte payloads for KTM TFT BLE characteristics.
///
/// All payloads must match the Android implementation byte-for-byte.
/// Navigation characteristics (0703-0709) require:
///   - 16-byte random header prefix
///   - ASCII text (normalized, diacritics stripped)
///   - Padding to 16-byte AES block boundary
struct KTMProtocolEncoder {
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "ProtocolEncoder")
    
    // ─── Turn Icon (0704) ────────────────────────────────────────────
    
    /// Encodes a turn icon code into a padded 16+ byte payload.
    /// Layout: [16 random bytes] [1 byte icon code] [padding to 16-byte boundary] [1 byte pad length]
    static func encodeTurnIcon(_ icon: TurnIcon) -> Data {
        wrapNavPayload(Data([UInt8(icon.rawValue)]))
    }
    
    // ─── Turn Distance (0705) ────────────────────────────────────────
    
    /// Encodes distance-to-turn in meters as 4-byte little-endian Int32.
    static func encodeTurnDistance(_ distanceMeters: Int) -> Data {
        var value = Int32(distanceMeters)
        let bytes = Data(bytes: &value, count: 4)
        return wrapNavPayload(bytes)
    }
    
    // ─── Turn Extra Info (0706) - max 16 chars ───────────────────────
    
    static func encodeTurnExtraInfo(_ text: String) -> Data {
        let ascii = normalizeToAscii(text, maxLength: 16)
        return wrapNavPayload(Data(ascii.utf8))
    }
    
    // ─── Turn Info (0707) - max 30 chars ─────────────────────────────
    
    static func encodeTurnInfo(_ text: String) -> Data {
        let ascii = normalizeToAscii(text, maxLength: 30)
        return wrapNavPayload(Data(ascii.utf8))
    }
    
    // ─── ETA (0708) ──────────────────────────────────────────────────
    
    /// Encodes ETA in minutes as 4-byte little-endian Int32.
    static func encodeEta(_ etaMinutes: Int) -> Data {
        var value = Int32(etaMinutes)
        let bytes = Data(bytes: &value, count: 4)
        return wrapNavPayload(bytes)
    }
    
    // ─── Remaining Distance (0709) ───────────────────────────────────
    
    /// Encodes remaining distance in meters as 4-byte little-endian Int32.
    static func encodeRemainingDistance(_ distanceMeters: Int) -> Data {
        var value = Int32(distanceMeters)
        let bytes = Data(bytes: &value, count: 4)
        return wrapNavPayload(bytes)
    }
    
    // ─── Navigation State (0703) ─────────────────────────────────────
    
    /// Navigation state is raw 2-byte (no wrapper).
    /// But when sent via nav pipeline, needs 16-byte prefix.
    static func encodeNavigationState(_ state: NavigationStateData) -> Data {
        wrapNavPayload(state.data)
    }
    
    // ─── TBT Response (070C) ─────────────────────────────────────────
    
    /// Response code sent to TFT for TBT command acknowledgement.
    static func encodeTbtResponse(_ responseCode: Int) -> Data {
        var value = Int32(responseCode)
        return Data(bytes: &value, count: 4)
    }
    
    // ─── Notification Forwarding (070A) ──────────────────────────────
    
    /// Encodes a notification string for the TFT display.
    static func encodeNotification(_ text: String) -> Data {
        let ascii = normalizeToAscii(text, maxLength: 100)
        return wrapNavPayload(Data(ascii.utf8))
    }
    
    // ─── PRPC Telemetry Encoding ─────────────────────────────────────
    
    /// Encode PRPC Subscribe payload.
    /// Layout: [2-byte action=3] [1-byte txn] [1-byte payload len] [2-byte datapoint ID] [4-byte interval ms]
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
    /// Layout: [2-byte action=4] [1-byte txn] [1-byte 0]
    static func encodePrpcStart(transactionId: UInt8) -> Data {
        Data([4, 0, transactionId, 0])
    }
    
    // ═══ Internal Helpers ════════════════════════════════════════════
    
    /// Wraps a raw payload with the 16-byte random header and AES block padding.
    ///
    /// Layout: [16 random bytes] [payload bytes] [random padding] [1 byte = padding length]
    /// Total length is always a multiple of 16.
    private static func wrapNavPayload(_ payload: Data) -> Data {
        var result = Data(count: 16)
        // Fill header with random bytes
        _ = SecRandomCopyBytes(kSecRandomDefault, 16, &result[result.startIndex])
        
        result.append(payload)
        
        // Pad to 16-byte boundary (the last byte stores the padding count)
        let contentLength = result.count + 1 // +1 for the pad-length byte itself
        let paddingNeeded = (16 - (contentLength % 16)) % 16
        
        if paddingNeeded > 0 {
            var randomPadding = Data(count: paddingNeeded)
            _ = SecRandomCopyBytes(kSecRandomDefault, paddingNeeded, &randomPadding[randomPadding.startIndex])
            result.append(randomPadding)
        }
        
        result.append(UInt8(paddingNeeded))
        return result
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
                // Common replacements
                switch char {
                case "ä", "à", "á", "â", "ã", "å": result.append("a")
                case "Ä", "À", "Á", "Â", "Ã", "Å": result.append("A")
                case "ö", "ò", "ó", "ô", "õ": result.append("o")
                case "Ö", "Ò", "Ó", "Ô", "Õ": result.append("O")
                case "ü", "ù", "ú", "û": result.append("u")
                case "Ü", "Ù", "Ú", "Û": result.append("U")
                case "ë", "è", "é", "ê": result.append("e")
                case "È", "É", "Ê", "Ë": result.append("E")
                case "ï", "ì", "í", "î": result.append("i")
                case "Ì", "Í", "Î", "Ï": result.append("I")
                case "ñ": result.append("n")
                case "Ñ": result.append("N")
                case "ß": result.append("ss")
                case "ç": result.append("c")
                case "Ç": result.append("C")
                case "—", "–": result.append("-")
                case "'", "'", "‛": result.append("'")
                case "\u{00A0}", "\u{2007}", "\u{202F}", "\u{2002}", "\u{2003}", "\u{2009}":
                    result.append(" ")
                default: result.append("?")
                }
            }
        }
        
        // Truncate
        if result.count > maxLength {
            result = String(result.prefix(maxLength))
        }
        
        return result
    }
}

import Foundation
import os.log

/// Decodes byte payloads received from the KTM TFT into domain objects.
struct KTMProtocolDecoder {
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "ProtocolDecoder")
    
    /// Decode a TBT navigation request command (070B) from the bike.
    static func decodeTbtCommand(_ data: Data) -> UInt8? {
        guard data.count >= 1 else { return nil }
        let command = data[0]
        logger.debug("Decoded TBT command: 0x\(String(format: "%02x", command))")
        return command
    }
    
    /// Decode a navigation state response from 0703.
    static func decodeNavigationState(_ data: Data) -> NavigationStateData? {
        NavigationStateData.decode(from: data)
    }
    
    /// Extract the payload from a navigation characteristic (strip 16-byte header and padding).
    static func unwrapNavPayload(_ data: Data) -> Data? {
        guard data.count >= 17 else {
            logger.warning("Payload too short to unwrap: \(data.count) bytes")
            return nil
        }
        
        let paddingLength = Int(data[data.count - 1])
        let payloadEnd = data.count - 1 - paddingLength
        let payloadStart = 16 // Skip 16-byte random header
        
        guard payloadStart < payloadEnd else {
            logger.warning("Invalid padding: paddingLength=\(paddingLength), total=\(data.count)")
            return nil
        }
        
        return data.subdata(in: payloadStart..<payloadEnd)
    }
    
    /// Decode a turn icon from 0704 payload.
    static func decodeTurnIcon(_ data: Data) -> TurnIcon? {
        guard let payload = unwrapNavPayload(data), payload.count >= 1 else { return nil }
        return TurnIcon.fromCode(Int(payload[0]))
    }
    
    /// Decode a 4-byte little-endian Int32 from a nav payload.
    static func decodeInt32Payload(_ data: Data) -> Int? {
        guard let payload = unwrapNavPayload(data), payload.count >= 4 else { return nil }
        return payload.withUnsafeBytes { $0.load(as: Int32.self) }.littleEndian |> { Int($0) }
    }
    
    /// Decode a text payload from a nav characteristic.
    static func decodeTextPayload(_ data: Data) -> String? {
        guard let payload = unwrapNavPayload(data) else { return nil }
        return String(data: payload, encoding: .utf8)
    }
}

// Helper for pipe-forward (used in decodeInt32Payload)
infix operator |>: AdditionPrecedence
private func |><T, U>(value: T, transform: (T) -> U) -> U { transform(value) }

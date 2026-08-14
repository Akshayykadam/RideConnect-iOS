import Foundation
import CoreLocation

/// Pure Swift decoder for Google's Open Location Code (Plus Codes).
/// Resolves full global codes (e.g. "8FW4V75V+85", "7JVW52GR+2V") as well as
/// local/short codes (e.g. "CQ78+C48", "V75V+85") given reference proximity coordinates.
public enum PlusCodeDecoder {
    
    private static let codeAlphabet = "23456789CFGHJMPQRVWX"
    private static let separator: Character = "+"
    private static let padding: Character = "0"
    private static let encodingBase = 20.0
    private static let latitudeMax = 90.0
    private static let longitudeMax = 180.0
    private static let pairCodeLength = 10
    private static let gridRows = 5.0
    private static let gridColumns = 4.0
    
    // Regex matching global Plus Codes (e.g., 8FW4V75V+85, 7JVW52GR+2V, 7JCMCQ78+C48)
    private static let fullCodeRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s/?,&=:;\"'()<>])([23456789CFGHJMPQRVWX]{8}\+[23456789CFGHJMPQRVWX]{2,6})(?:[\s/?,&=:;\"'()<>]|$)"#,
        options: .caseInsensitive
    )
    
    // Regex matching short Plus Codes (e.g., CQ78+C48, 8F6C+2F, V75V+85)
    private static let shortCodeRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s/?,&=:;\"'()<>])([23456789CFGHJMPQRVWX]{2,6}\+[23456789CFGHJMPQRVWX]{2,4})(?:[\s/?,&=:;\"'()<>]|$)"#,
        options: .caseInsensitive
    )
    
    public struct CodeArea {
        public let southLatitude: Double
        public let westLongitude: Double
        public let northLatitude: Double
        public let eastLongitude: Double
        public let centerLatitude: Double
        public let centerLongitude: Double
        
        public init(southLatitude: Double, westLongitude: Double, northLatitude: Double, eastLongitude: Double) {
            self.southLatitude = southLatitude
            self.westLongitude = westLongitude
            self.northLatitude = northLatitude
            self.eastLongitude = eastLongitude
            self.centerLatitude = (southLatitude + northLatitude) / 2.0
            self.centerLongitude = (westLongitude + eastLongitude) / 2.0
        }
        
        public init(southLatitude: Double, westLongitude: Double, northLatitude: Double, eastLongitude: Double, centerLatitude: Double, centerLongitude: Double) {
            self.southLatitude = southLatitude
            self.westLongitude = westLongitude
            self.northLatitude = northLatitude
            self.eastLongitude = eastLongitude
            self.centerLatitude = centerLatitude
            self.centerLongitude = centerLongitude
        }
        
        public var coordinate: CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: centerLatitude, longitude: centerLongitude)
        }
    }
    
    public static func findFullCode(in text: String) -> String? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = fullCodeRegex.firstMatch(in: text, range: nsRange),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let code = String(text[range])
        return isFull(code) ? code : nil
    }
    
    public static func findShortCode(in text: String) -> String? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = shortCodeRegex.firstMatch(in: text, range: nsRange),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let code = String(text[range])
        return isShort(code) ? code : nil
    }
    
    public static func isFull(_ code: String) -> Bool {
        let clean = code.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sepIdx = clean.firstIndex(of: separator) else { return false }
        let sepPos = clean.distance(from: clean.startIndex, to: sepIdx)
        if sepPos != 8 { return false }
        let codeChars = clean.filter { $0 != separator && $0 != padding }
        return codeChars.count >= 2 && codeChars.allSatisfy { codeAlphabet.contains($0) }
    }
    
    public static func isShort(_ code: String) -> Bool {
        let clean = code.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sepIdx = clean.firstIndex(of: separator) else { return false }
        let sepPos = clean.distance(from: clean.startIndex, to: sepIdx)
        if sepPos != 4 && sepPos != 6 && sepPos != 2 { return false }
        let codeChars = clean.filter { $0 != separator }
        return codeChars.count >= 4 && codeChars.allSatisfy { codeAlphabet.contains($0) }
    }
    
    public static func decode(_ code: String) -> CodeArea? {
        let clean = code.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard isFull(clean) else { return nil }
        
        let stripped = clean.filter { $0 != padding && $0 != separator }
        guard stripped.count >= 2 else { return nil }
        
        var south = -latitudeMax
        var west = -longitudeMax
        var latRes = 20.0 * 20.0
        var lngRes = 20.0 * 20.0
        
        let pairCount = min(stripped.count / 2, pairCodeLength / 2)
        let chars = Array(stripped)
        var i = 0
        while i < pairCount * 2 {
            latRes /= encodingBase
            lngRes /= encodingBase
            guard let latIdx = codeAlphabet.firstIndex(of: chars[i]),
                  let lngIdx = codeAlphabet.firstIndex(of: chars[i + 1]) else { return nil }
            let latVal = Double(codeAlphabet.distance(from: codeAlphabet.startIndex, to: latIdx))
            let lngVal = Double(codeAlphabet.distance(from: codeAlphabet.startIndex, to: lngIdx))
            south += latVal * latRes
            west += lngVal * lngRes
            i += 2
        }
        
        var north = south + latRes
        var east = west + lngRes
        
        if stripped.count > pairCodeLength {
            var rowRes = latRes
            var colRes = lngRes
            for j in pairCodeLength..<min(stripped.count, 15) {
                rowRes /= gridRows
                colRes /= gridColumns
                guard let valIdx = codeAlphabet.firstIndex(of: chars[j]) else { return nil }
                let val = codeAlphabet.distance(from: codeAlphabet.startIndex, to: valIdx)
                let row = Double(val / Int(gridColumns))
                let col = Double(val % Int(gridColumns))
                south += row * rowRes
                west += col * colRes
            }
            north = south + rowRes
            east = west + colRes
        }
        
        return CodeArea(southLatitude: south, westLongitude: west, northLatitude: north, eastLongitude: east)
    }
    
    /// Recovers a full global Plus Code from a short code (e.g. "CQ78+C48") given reference proximity coordinates.
    public static func recoverNearest(shortCode: String, referenceLat: Double, referenceLng: Double) -> CodeArea? {
        let clean = shortCode.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if isFull(clean) { return decode(clean) }
        guard let sepIdx = clean.firstIndex(of: separator) else { return nil }
        let sepPos = clean.distance(from: clean.startIndex, to: sepIdx)
        guard sepPos == 4 || sepPos == 6 else { return nil }
        
        if sepPos == 4 {
            let lat1 = Int(max(0, min(19, floor((referenceLat + 90.0) / 20.0))))
            let lng1 = Int(max(0, min(19, floor((referenceLng + 180.0) / 20.0))))
            let lat2 = Int(max(0, min(19, floor(fmod(referenceLat + 90.0, 20.0)))))
            let lng2 = Int(max(0, min(19, floor(fmod(referenceLng + 180.0, 20.0)))))
            
            let chars = Array(codeAlphabet)
            let prefix = "\(chars[lat1])\(chars[lng1])\(chars[lat2])\(chars[lng2])"
            let candidateCode = prefix + clean
            guard let area = decode(candidateCode) else { return nil }
            
            var lat = area.centerLatitude
            var lng = area.centerLongitude
            
            if lat - referenceLat > 0.5 { lat -= 1.0 }
            else if referenceLat - lat > 0.5 { lat += 1.0 }
            
            if lng - referenceLng > 0.5 { lng -= 1.0 }
            else if referenceLng - lng > 0.5 { lng += 1.0 }
            
            return CodeArea(
                southLatitude: lat - 0.0005,
                westLongitude: lng - 0.0005,
                northLatitude: lat + 0.0005,
                eastLongitude: lng + 0.0005,
                centerLatitude: lat,
                centerLongitude: lng
            )
        }
        
        return nil
    }
}

import Foundation
import SwiftUI

/// Central unit conversion and formatting utility respecting `use_metric` UserDefaults/AppStorage setting.
struct UnitFormatter {
    static var useMetric: Bool {
        UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
    }
    
    // ─── Distance Formatting ──────────────────────────────────────────
    
    /// Format meters to display string (e.g. "250 m" or "820 ft" for short, "12.4 km" or "7.7 mi" for long)
    static func formatDistance(meters: Int) -> String {
        guard meters >= 0 else { return "--" }
        if useMetric {
            if meters >= 1000 {
                return String(format: "%.1f km", Double(meters) / 1000.0)
            }
            return "\(meters) m"
        } else {
            let feet = Double(meters) * 3.28084
            let miles = feet / 5280.0
            if miles >= 0.5 {
                return String(format: "%.1f mi", miles)
            }
            return "\(Int(feet)) ft"
        }
    }
    
    /// Format kilometers to display string (e.g. "12.4 km" or "7.7 mi")
    static func formatKilometers(_ km: Double, decimals: Int = 1) -> String {
        guard !km.isNaN && !km.isInfinite else { return "--" }
        if useMetric {
            return String(format: "%.\(decimals)f km", km)
        } else {
            let miles = km * 0.621371
            return String(format: "%.\(decimals)f mi", miles)
        }
    }
    
    // ─── Speed Formatting ─────────────────────────────────────────────
    
    /// Format speed in km/h to display string (e.g. "65 km/h" or "40 mph")
    static func formatSpeed(kmh: Double, decimals: Int = 0) -> String {
        guard !kmh.isNaN && !kmh.isInfinite else { return "--" }
        if useMetric {
            return String(format: "%.\(decimals)f km/h", kmh)
        } else {
            let mph = kmh * 0.621371
            return String(format: "%.\(decimals)f mph", mph)
        }
    }
    
    /// Format speed in m/s to display string
    static func formatSpeedMs(_ ms: Double, decimals: Int = 0) -> String {
        let kmh = ms * 3.6
        return formatSpeed(kmh: kmh, decimals: decimals)
    }
    
    // ─── Altitude / Elevation Formatting ─────────────────────────────
    
    /// Format altitude in meters to display string (e.g. "450 m" or "1476 ft")
    static func formatAltitude(meters: Double, decimals: Int = 0) -> String {
        guard !meters.isNaN && !meters.isInfinite else { return "--" }
        if useMetric {
            return String(format: "%.\(decimals)f m", meters)
        } else {
            let feet = meters * 3.28084
            return String(format: "%.\(decimals)f ft", feet)
        }
    }
    
    // ─── Duration & Time Formatting ──────────────────────────────────
    
    /// Format seconds to display string (e.g. "45 min" or "2h 15m")
    static func formatDuration(seconds: Int) -> String {
        guard seconds > 0 else { return "--" }
        let mins = (seconds + 30) / 60
        if mins < 60 {
            return "\(mins) min"
        } else {
            let hours = mins / 60
            let remainMins = mins % 60
            return "\(hours)h \(remainMins)m"
        }
    }
    
    /// Format ETA minutes to display string (e.g. "18 min" or "1h 20m")
    static func formatEta(minutes: Int) -> String {
        formatDuration(seconds: minutes * 60)
    }
    
    // ─── Unit Strings ────────────────────────────────────────────────
    
    static var distanceUnit: String { useMetric ? "km" : "mi" }
    static var shortDistanceUnit: String { useMetric ? "m" : "ft" }
    static var speedUnit: String { useMetric ? "km/h" : "mph" }
    static var altitudeUnit: String { useMetric ? "m" : "ft" }
}

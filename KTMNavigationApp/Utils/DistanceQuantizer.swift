import Foundation

/// Universal distance quantizer and formatter for motorcycle navigation on iOS.
///
/// Implements OEM-grade stepped distance brackets (matching KTM stock, Garmin Zumo,
/// and BMW Motorrad Connected) across all map navigation providers.
///
/// Prevents rapid 1-meter flickering on the TFT display, eliminates red-light
/// GPS jitter oscillations, and optimizes BLE packet transmission.
struct DistanceQuantizer {

    /// Quantizes the distance-to-next-turn (in meters) into human-readable stepped milestones.
    ///
    /// Stepping Curve:
    /// - >= 10,000m : 1,000m (1 km) steps
    /// - 1,000m - 9,999m : 100m (0.1 km) steps
    /// - 500m - 999m : 50m steps
    /// - 200m - 499m : 25m steps
    /// - 50m - 199m : 10m steps
    /// - 10m - 49m : 5m steps (KTM Stock)
    /// - < 10m : 0m / 5m milestone
    static func quantizeTurnDistance(_ meters: Int) -> Int {
        if meters <= 0 { return 0 }

        switch meters {
        case 10_000...:
            // Round to nearest 1,000 meters
            return ((meters + 500) / 1000) * 1000
        case 1_000..<10_000:
            // Round to nearest 100 meters
            return ((meters + 50) / 100) * 100
        case 500..<1_000:
            // Round to nearest 50 meters
            return ((meters + 25) / 50) * 50
        case 200..<500:
            // Round to nearest 25 meters
            return ((meters + 12) / 25) * 25
        case 50..<200:
            // Round to nearest 10 meters
            return ((meters + 5) / 10) * 10
        case 10..<50:
            // Round to nearest 5 meters (KTM stock behavior)
            let rounded = ((meters + 2) / 5) * 5
            return max(10, rounded)
        case 5..<10:
            return 5
        default:
            return 0
        }
    }

    /// Quantizes total remaining trip distance (in meters).
    static func quantizeRemainingDistance(_ meters: Int) -> Int {
        if meters <= 0 { return 0 }

        switch meters {
        case 100_000...:
            return ((meters + 500) / 1000) * 1000
        case 10_000..<100_000:
            return ((meters + 250) / 500) * 500
        case 1_000..<10_000:
            return ((meters + 50) / 100) * 100
        case 500..<1_000:
            return ((meters + 25) / 50) * 50
        default:
            return ((meters + 12) / 25) * 25
        }
    }

    /// Formats distance-to-next-turn into a concise, standardized string for the KTM TFT display.
    static func formatTurnDistanceForTft(_ distanceMeters: Int) -> String {
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        return formatTurnDistanceForTft(distanceMeters, useMetric: useMetric)
    }

    /// Formats distance-to-next-turn into a concise, standardized string for the KTM TFT display with explicit metric unit flag.
    static func formatTurnDistanceForTft(_ distanceMeters: Int, useMetric: Bool) -> String {
        if distanceMeters < 0 {
            return useMetric ? "-- m" : "-- ft"
        }

        let quantizedMeters = quantizeTurnDistance(distanceMeters)

        if useMetric {
            switch quantizedMeters {
            case 10_000...:
                return "\(quantizedMeters / 1000) km"
            case 1_000..<10_000:
                return String(format: "%.1f km", Double(quantizedMeters) / 1000.0)
            default:
                return "\(quantizedMeters) m"
            }
        } else {
            let totalFeet = Int((Double(distanceMeters) * 3.28084).rounded())
            let totalMiles = Double(totalFeet) / 5280.0

            if totalMiles >= 5.0 {
                let roundedMiles = Int(totalMiles.rounded())
                return "\(roundedMiles) mi"
            } else if totalMiles >= 0.5 {
                let roundedTenths = (totalMiles * 10.0).rounded() / 10.0
                return String(format: "%.1f mi", roundedTenths)
            } else if totalFeet >= 500 {
                let roundedFeet = ((totalFeet + 50) / 100) * 100
                return "\(roundedFeet) ft"
            } else if totalFeet >= 150 {
                let roundedFeet = ((totalFeet + 25) / 50) * 50
                return "\(roundedFeet) ft"
            } else if totalFeet >= 50 {
                let roundedFeet = ((totalFeet + 12) / 25) * 25
                return "\(roundedFeet) ft"
            } else if totalFeet >= 15 {
                let roundedFeet = ((totalFeet + 5) / 10) * 10
                return "\(roundedFeet) ft"
            } else {
                return "0 ft"
            }
        }
    }

    /// Formats total remaining trip distance for the KTM TFT display.
    static func formatRemainingDistanceForTft(_ distanceMeters: Int) -> String {
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        return formatRemainingDistanceForTft(distanceMeters, useMetric: useMetric)
    }

    /// Formats total remaining trip distance for the KTM TFT display with explicit metric unit flag.
    static func formatRemainingDistanceForTft(_ distanceMeters: Int, useMetric: Bool) -> String {
        if distanceMeters < 0 {
            return useMetric ? "-- m" : "-- ft"
        }

        let quantizedMeters = quantizeRemainingDistance(distanceMeters)

        if useMetric {
            switch quantizedMeters {
            case 10_000...:
                return String(format: "%.0f km", Double(quantizedMeters) / 1000.0)
            case 1_000..<10_000:
                return String(format: "%.1f km", Double(quantizedMeters) / 1000.0)
            default:
                return "\(quantizedMeters) m"
            }
        } else {
            let totalFeet = Int((Double(distanceMeters) * 3.28084).rounded())
            let totalMiles = Double(totalFeet) / 5280.0

            if totalMiles >= 10.0 {
                return String(format: "%.0f mi", totalMiles)
            } else if totalMiles >= 0.5 {
                return String(format: "%.1f mi", totalMiles)
            } else {
                let roundedFeet = ((totalFeet + 25) / 50) * 50
                return "\(roundedFeet) ft"
            }
        }
    }
}

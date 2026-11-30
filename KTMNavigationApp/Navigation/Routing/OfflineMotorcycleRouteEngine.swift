import Foundation
import CoreLocation

/// Fail-safe on-device offline motorcycle route generator using spherical trigonometry.
/// Densifies geodesic segments every ~500 meters and synthesizes turn maneuvers for KTM TFT BLE.
public final class OfflineMotorcycleRouteEngine {
    private static let earthRadiusMeters = 6_371_000.0
    private static let stepSpacingMeters = 500.0

    public init() {}

    public func buildGeodesicRoute(waypoints: [GeoLatLng], destinationTitle: String = "Destination") -> MapRoute? {
        guard waypoints.count >= 2 else { return nil }

        var allCoords: [GeoLatLng] = []
        var totalDistMeters = 0.0
        var steps: [NavRouteStep] = []

        for i in 0..<(waypoints.count - 1) {
            let start = waypoints[i]
            let end = waypoints[i + 1]
            let segDist = haversineDistance(from: start, to: end)
            totalDistMeters += segDist

            let interpolated = interpolateGeodesic(from: start, to: end, segmentDistance: segDist)
            if allCoords.isEmpty {
                allCoords.append(contentsOf: interpolated)
            } else {
                allCoords.append(contentsOf: interpolated.dropFirst())
            }

            let isLastLeg = (i == waypoints.count - 2)
            let instr: String
            if i == 0 {
                instr = "Head toward \(isLastLeg ? destinationTitle : "Stop \(i + 1)")"
            } else {
                let prev = waypoints[i - 1]
                let b1 = bearing(from: prev, to: start)
                let b2 = bearing(from: start, to: end)
                let delta = normalizeAngle(b2 - b1)
                if delta > 25 {
                    instr = "Turn right toward \(isLastLeg ? destinationTitle : "Stop \(i + 1)")"
                } else if delta < -25 {
                    instr = "Turn left toward \(isLastLeg ? destinationTitle : "Stop \(i + 1)")"
                } else {
                    instr = "Continue straight toward \(isLastLeg ? destinationTitle : "Stop \(i + 1)")"
                }
            }

            steps.append(NavRouteStep(
                instructions: instr,
                distance: segDist,
                notice: "Offline Geodesic",
                coordinates: interpolated.map { $0.coordinate }
            ))
        }

        if let last = allCoords.last {
            steps.append(NavRouteStep(
                instructions: "Arrive at \(destinationTitle)",
                distance: 0,
                notice: "Destination",
                coordinates: [last.coordinate]
            ))
        }

        // Estimate ~45 km/h average motorcycle speed
        let estSeconds = max(60.0, totalDistMeters / 12.5)
        return MapRoute(
            geometry: allCoords,
            totalDistanceMeters: totalDistMeters,
            totalDurationSeconds: estSeconds,
            provider: "Offline Geodesic",
            summary: "Offline Direct Route",
            routeLabel: "Offline • Direct Bearing",
            trafficSpans: [],
            navSteps: steps
        )
    }

    private func interpolateGeodesic(from p1: GeoLatLng, to p2: GeoLatLng, segmentDistance: Double) -> [GeoLatLng] {
        let count = max(1, Int(ceil(segmentDistance / Self.stepSpacingMeters)))
        let delta = segmentDistance / Self.earthRadiusMeters
        guard delta > 1e-7 else { return [p1, p2] }

        let lat1 = p1.latitude * .pi / 180.0
        let lon1 = p1.longitude * .pi / 180.0
        let lat2 = p2.latitude * .pi / 180.0
        let lon2 = p2.longitude * .pi / 180.0
        let sinDelta = sin(delta)

        var points: [GeoLatLng] = []
        points.reserveCapacity(count + 1)

        for step in 0...count {
            let f = Double(step) / Double(count)
            let a = sin((1.0 - f) * delta) / sinDelta
            let b = sin(f * delta) / sinDelta

            let x = a * cos(lat1) * cos(lon1) + b * cos(lat2) * cos(lon2)
            let y = a * cos(lat1) * sin(lon1) + b * cos(lat2) * sin(lon2)
            let z = a * sin(lat1) + b * sin(lat2)

            let latI = atan2(z, sqrt(x * x + y * y)) * 180.0 / .pi
            let lonI = atan2(y, x) * 180.0 / .pi
            points.append(GeoLatLng(latitude: latI, longitude: lonI))
        }
        return points
    }

    private func haversineDistance(from p1: GeoLatLng, to p2: GeoLatLng) -> Double {
        let loc1 = CLLocation(latitude: p1.latitude, longitude: p1.longitude)
        let loc2 = CLLocation(latitude: p2.latitude, longitude: p2.longitude)
        return loc1.distance(from: loc2)
    }

    private func bearing(from p1: GeoLatLng, to p2: GeoLatLng) -> Double {
        let lat1 = p1.latitude * .pi / 180.0
        let lat2 = p2.latitude * .pi / 180.0
        let dLon = (p2.longitude - p1.longitude) * .pi / 180.0
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return atan2(y, x) * 180.0 / .pi
    }

    private func normalizeAngle(_ angle: Double) -> Double {
        var a = angle
        while a > 180 { a -= 360 }
        while a < -180 { a += 360 }
        return a
    }
}

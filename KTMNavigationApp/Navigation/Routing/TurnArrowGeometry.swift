import Foundation
import CoreLocation

/// Generates directional maneuver turn arrow geometry on the road surface
/// (25 meters before/after upcoming turn + barbed arrowhead wings at ±150° with 6m span).
public enum TurnArrowGeometry {
    public struct ArrowSegments {
        public let shaftCoordinates: [CLLocationCoordinate2D]
        public let arrowheadCoordinates: [CLLocationCoordinate2D]
    }

    public static func buildArrow(
        routeCoordinates: [CLLocationCoordinate2D],
        turnCoordinate: CLLocationCoordinate2D
    ) -> ArrowSegments? {
        guard routeCoordinates.count >= 2 else { return nil }

        // Find closest vertex on route to turnCoordinate
        var closestIdx = 0
        var minDist = Double.greatestFiniteMagnitude
        let turnLoc = CLLocation(latitude: turnCoordinate.latitude, longitude: turnCoordinate.longitude)

        for (i, c) in routeCoordinates.enumerated() {
            let d = turnLoc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
            if d < minDist {
                minDist = d
                closestIdx = i
            }
        }

        // Collect ~25m before and ~25m after the turn vertex
        var beforeCoords: [CLLocationCoordinate2D] = []
        var accDist = 0.0
        var i = closestIdx
        while i > 0 && accDist < 25.0 {
            let curr = routeCoordinates[i]
            let prev = routeCoordinates[i - 1]
            accDist += CLLocation(latitude: curr.latitude, longitude: curr.longitude)
                .distance(from: CLLocation(latitude: prev.latitude, longitude: prev.longitude))
            beforeCoords.insert(prev, at: 0)
            i -= 1
        }

        var afterCoords: [CLLocationCoordinate2D] = [routeCoordinates[closestIdx]]
        accDist = 0.0
        var j = closestIdx
        while j < routeCoordinates.count - 1 && accDist < 25.0 {
            let curr = routeCoordinates[j]
            let next = routeCoordinates[j + 1]
            accDist += CLLocation(latitude: curr.latitude, longitude: curr.longitude)
                .distance(from: CLLocation(latitude: next.latitude, longitude: next.longitude))
            afterCoords.append(next)
            j += 1
        }

        let shaft = beforeCoords + afterCoords
        guard shaft.count >= 2,
              let tip = shaft.last,
              let prev = shaft.dropLast().last else {
            return nil
        }

        let tipBearing = bearingDegrees(from: prev, to: tip)
        let leftWing = destinationCoordinate(from: tip, bearingDegrees: tipBearing + 150.0, distanceMeters: 6.0)
        let rightWing = destinationCoordinate(from: tip, bearingDegrees: tipBearing - 150.0, distanceMeters: 6.0)

        return ArrowSegments(
            shaftCoordinates: shaft,
            arrowheadCoordinates: [leftWing, tip, rightWing]
        )
    }

    private static func bearingDegrees(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180.0
        let lat2 = b.latitude * .pi / 180.0
        let dLon = (b.longitude - a.longitude) * .pi / 180.0
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return atan2(y, x) * 180.0 / .pi
    }

    private static func destinationCoordinate(from start: CLLocationCoordinate2D, bearingDegrees: Double, distanceMeters: Double) -> CLLocationCoordinate2D {
        let earthRadius = 6_371_000.0
        let angularDist = distanceMeters / earthRadius
        let brng = bearingDegrees * .pi / 180.0
        let lat1 = start.latitude * .pi / 180.0
        let lon1 = start.longitude * .pi / 180.0

        let lat2 = asin(sin(lat1) * cos(angularDist) + cos(lat1) * sin(angularDist) * cos(brng))
        let lon2 = lon1 + atan2(sin(brng) * sin(angularDist) * cos(lat1), cos(angularDist) - sin(lat1) * sin(lat2))

        return CLLocationCoordinate2D(latitude: lat2 * 180.0 / .pi, longitude: lon2 * 180.0 / .pi)
    }
}

import Foundation

public final class HybridRouteService {
    private let valhalla = ValhallaRoutingService()
    private let osrm = OsrmRoutingService()

    public init() {}

    public func calculateRoutes(waypoints: [GeoLatLng]) async throws -> [MapRoute] {
        // Parallel execution using Swift async let
        async let valhallaTask = (try? await valhalla.calculateRoutes(waypoints: waypoints)) ?? []
        async let osrmTask = (try? await osrm.calculateRoutes(waypoints: waypoints)) ?? []

        let (valhallaRoutes, osrmRoutes) = await (valhallaTask, osrmTask)

        var combined: [MapRoute] = []
        let valhallaPrimary = valhallaRoutes.first
        let osrmPrimary = osrmRoutes.first

        // Worldwide Topology Error Consensus:
        // If OSRM finds a corridor < 78% of Valhalla's distance, an OSM topology glitch detoured Valhalla.
        if let osrmP = osrmPrimary, let valhallaP = valhallaPrimary,
           osrmP.totalDistanceMeters < valhallaP.totalDistanceMeters * 0.78 {
            KTMLogCollector.shared.add("[HYBRID] OSM topology consensus triggered: OSRM \(Int(osrmP.totalDistanceMeters))m < 78% of Valhalla \(Int(valhallaP.totalDistanceMeters))m")
            combined.append(osrmP)
            for vr in valhallaRoutes where abs(vr.totalDistanceMeters - osrmP.totalDistanceMeters) > 1500.0 {
                if combined.count < 3 { combined.append(vr) }
            }
        } else if !valhallaRoutes.isEmpty {
            combined.append(contentsOf: valhallaRoutes)
            if let osrmP = osrmPrimary, combined.count < 3,
               combined.allSatisfy({ abs($0.totalDistanceMeters - osrmP.totalDistanceMeters) > 1500.0 }) {
                combined.append(osrmP)
            }
        } else if !osrmRoutes.isEmpty {
            combined.append(contentsOf: osrmRoutes)
        }

        guard !combined.isEmpty else {
            throw NSError(domain: "HybridRouter", code: 404, userInfo: [NSLocalizedDescriptionKey: "No viable motorcycle routes found"])
        }

        combined.sort { $0.totalDurationSeconds < $1.totalDurationSeconds }
        return enrichLabels(combined)
    }

    private func enrichLabels(_ routes: [MapRoute]) -> [MapRoute] {
        guard let fastest = routes.first else { return routes }
        return routes.enumerated().map { idx, route in
            var updated = route
            let viaSuffix = route.summary.isEmpty ? "Main Route" : route.summary
            if idx == 0 {
                updated.routeLabel = viaSuffix.hasPrefix("via ") ? "Fastest • \(viaSuffix)" : "Fastest • via \(viaSuffix)"
            } else {
                let diffSec = max(60.0, route.totalDurationSeconds - fastest.totalDurationSeconds)
                let diffMin = max(1, Int(round(diffSec / 60.0)))
                updated.routeLabel = viaSuffix.hasPrefix("via ") ? "+\(diffMin) min • \(viaSuffix)" : "+\(diffMin) min • Alternate"
            }
            return updated
        }
    }
}

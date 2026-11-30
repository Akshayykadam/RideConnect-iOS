import SwiftUI
import MapLibre
import CoreLocation

/// Lightweight MapLibre vector map for displaying recorded ride traces with optional speed heatmap.
struct RideTraceMapView: UIViewRepresentable {
    let coordinates: [CLLocationCoordinate2D]
    var speedsKmh: [Double] = []
    var isInteractive: Bool = false
    var lineWidth: CGFloat = 4.0

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> MLNMapView {
        let styleUrl = Bundle.main.url(forResource: "ktm_style_night", withExtension: "json")
        let mapView = MLNMapView(frame: .zero, styleURL: styleUrl)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = context.coordinator
        mapView.attributionButton.isHidden = true
        mapView.logoView.isHidden = true
        mapView.compassView.isHidden = true
        mapView.isUserInteractionEnabled = isInteractive
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateTrace(on: mapView)
    }

    class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: RideTraceMapView
        private let casingSourceId = "ride-trace-casing-source"
        private let casingLayerId = "ride-trace-casing-layer"
        private let sourceId = "ride-trace-source"
        private let layerId = "ride-trace-layer"
        private let endpointsSourceId = "ride-trace-endpoints-source"
        private let endpointsLayerId = "ride-trace-endpoints-layer"
        private var lastRenderedKey: String = ""

        init(_ parent: RideTraceMapView) {
            self.parent = parent
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            // 1. Dark casing underneath so route pops off orange highways
            let casingSource = MLNShapeSource(identifier: casingSourceId, shape: nil, options: nil)
            style.addSource(casingSource)
            let casingLayer = MLNLineStyleLayer(identifier: casingLayerId, source: casingSource)
            casingLayer.lineColor = NSExpression(forConstantValue: UIColor.black.withAlphaComponent(0.8))
            casingLayer.lineWidth = NSExpression(forConstantValue: parent.lineWidth + 4.0)
            casingLayer.lineCap = NSExpression(forConstantValue: "round")
            casingLayer.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(casingLayer)

            // 2. Colored speed-heatmap segments (or bright cyan-blue fallback)
            let source = MLNShapeSource(identifier: sourceId, shape: nil, options: nil)
            style.addSource(source)
            let layer = MLNLineStyleLayer(identifier: layerId, source: source)
            layer.lineColor = NSExpression(forKeyPath: "color")
            layer.lineWidth = NSExpression(forConstantValue: parent.lineWidth)
            layer.lineCap = NSExpression(forConstantValue: "round")
            layer.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(layer)

            // 3. Start (green) & End (red) endpoint markers
            let endpointsSource = MLNShapeSource(identifier: endpointsSourceId, shape: nil, options: nil)
            style.addSource(endpointsSource)
            let endpointsLayer = MLNCircleStyleLayer(identifier: endpointsLayerId, source: endpointsSource)
            endpointsLayer.circleColor = NSExpression(forKeyPath: "color")
            endpointsLayer.circleRadius = NSExpression(forConstantValue: parent.isInteractive ? 7.0 : 5.0)
            endpointsLayer.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            endpointsLayer.circleStrokeWidth = NSExpression(forConstantValue: 2.0)
            style.addLayer(endpointsLayer)

            lastRenderedKey = ""
            updateTrace(on: mapView)
        }

        func updateTrace(on mapView: MLNMapView) {
            guard let style = mapView.style,
                  let casingSource = style.source(withIdentifier: casingSourceId) as? MLNShapeSource,
                  let source = style.source(withIdentifier: sourceId) as? MLNShapeSource,
                  let endpointsSource = style.source(withIdentifier: endpointsSourceId) as? MLNShapeSource else { return }

            let coords = parent.coordinates
            guard coords.count >= 2 else {
                casingSource.shape = nil
                source.shape = nil
                endpointsSource.shape = nil
                return
            }

            let key = "\(coords.count)_\(coords.first!.latitude)_\(coords.last!.latitude)_\(parent.speedsKmh.count)"
            guard key != lastRenderedKey else { return }
            lastRenderedKey = key

            // Casing polyline
            var mutableCoords = coords
            casingSource.shape = MLNPolylineFeature(coordinates: &mutableCoords, count: UInt(mutableCoords.count))

            // Speed heatmap segments
            let hasSpeeds = parent.speedsKmh.count == coords.count
            let maxSpeed = max(20.0, parent.speedsKmh.max() ?? 60.0)

            var segmentFeatures: [MLNPolylineFeature] = []
            segmentFeatures.reserveCapacity(coords.count - 1)
            for i in 0..<(coords.count - 1) {
                var seg = [coords[i], coords[i + 1]]
                let feature = MLNPolylineFeature(coordinates: &seg, count: 2)
                if hasSpeeds {
                    let avgSpeed = max(0.0, (parent.speedsKmh[i] + parent.speedsKmh[i + 1]) * 0.5)
                    let ratio = min(1.0, avgSpeed / maxSpeed)
                    feature.attributes = ["color": Self.heatmapHex(for: ratio)]
                } else {
                    feature.attributes = ["color": "#00D1F2"]
                }
                segmentFeatures.append(feature)
            }
            source.shape = MLNShapeCollectionFeature(shapes: segmentFeatures)

            // Start & End markers
            let startFeat = MLNPointFeature()
            startFeat.coordinate = coords.first!
            startFeat.attributes = ["color": "#00E676"]

            let endFeat = MLNPointFeature()
            endFeat.coordinate = coords.last!
            endFeat.attributes = ["color": "#FF3B30"]
            endpointsSource.shape = MLNShapeCollectionFeature(shapes: [startFeat, endFeat])

            // Fit camera bounds
            var minLat = coords[0].latitude, maxLat = coords[0].latitude
            var minLon = coords[0].longitude, maxLon = coords[0].longitude
            for c in coords {
                minLat = min(minLat, c.latitude)
                maxLat = max(maxLat, c.latitude)
                minLon = min(minLon, c.longitude)
                maxLon = max(maxLon, c.longitude)
            }
            let bounds = MLNCoordinateBounds(
                sw: CLLocationCoordinate2D(latitude: minLat, longitude: minLon),
                ne: CLLocationCoordinate2D(latitude: maxLat, longitude: maxLon)
            )
            let padding = parent.isInteractive
                ? UIEdgeInsets(top: 100, left: 36, bottom: 110, right: 36)
                : UIEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)

            if mapView.bounds.size.width > 0 && mapView.bounds.size.height > 0 {
                mapView.setVisibleCoordinateBounds(bounds, edgePadding: padding, animated: false, completionHandler: nil)
            } else {
                DispatchQueue.main.async {
                    mapView.setVisibleCoordinateBounds(bounds, edgePadding: padding, animated: false, completionHandler: nil)
                }
            }
        }

        /// Maps normalized speed [0..1] to Green -> Yellow -> Red heatmap hex.
        private static func heatmapHex(for ratio: Double) -> String {
            let t = max(0.0, min(1.0, ratio))
            let r: Int
            let g: Int
            let b: Int
            if t < 0.5 {
                // Green (#00E676) -> Yellow (#FFD600)
                let p = t / 0.5
                r = Int(0 + (255 - 0) * p)
                g = Int(230 + (214 - 230) * p)
                b = Int(118 + (0 - 118) * p)
            } else {
                // Yellow (#FFD600) -> Red (#FF1744)
                let p = (t - 0.5) / 0.5
                r = 255
                g = Int(214 + (23 - 214) * p)
                b = Int(0 + (68 - 0) * p)
            }
            return String(format: "#%02X%02X%02X", r, g, b)
        }
    }
}

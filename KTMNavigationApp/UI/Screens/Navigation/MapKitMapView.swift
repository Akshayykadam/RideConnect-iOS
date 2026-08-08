import SwiftUI
import MapKit

struct MapKitMapView: UIViewRepresentable {
    let destinationCoordinate: CLLocationCoordinate2D?
    let destinationTitle: String?
    let routePolylineCoordinates: [CLLocationCoordinate2D]
    let isPickingDestination: Bool
    let isSatellite: Bool
    let showsTraffic: Bool
    let recenterTrigger: Int
    let onSelectCoordinate: (CLLocationCoordinate2D) -> Void
    
    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        context.coordinator.mapView = mapView
        mapView.showsUserLocation = true
        mapView.userTrackingMode = .followWithHeading
        mapView.showsCompass = false
        mapView.showsScale = true
        mapView.isPitchEnabled = false // Strictly 2D mode for motorcycle navigation
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        mapView.addGestureRecognizer(tapGesture)
        
        return mapView
    }
    
    private func hideAttributionSubviews(in view: UIView) {
        for subview in view.subviews {
            let name = String(describing: type(of: subview))
            if name.contains("Attribution") || name.contains("MKAttribution") || name.contains("Legal") {
                subview.isHidden = true
                subview.alpha = 0
            }
            hideAttributionSubviews(in: subview)
        }
    }
    
    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.mapView = mapView
        
        // 1. Update Map Type & Traffic Overlays
        mapView.mapType = isSatellite ? .hybrid : .standard
        mapView.showsTraffic = showsTraffic
        mapView.isPitchEnabled = false // Enforce 2D view
        
        // Hide Apple Maps attribution logo & legal subviews
        hideAttributionSubviews(in: mapView)
        
        // 2. Handle Recenter Trigger
        if context.coordinator.lastRecenterTrigger != recenterTrigger {
            context.coordinator.lastRecenterTrigger = recenterTrigger
            if mapView.userLocation.location != nil {
                mapView.setUserTrackingMode(.followWithHeading, animated: true)
            }
        }
        
        // 3. Update Annotations (Destination Pin)
        let currentAnnotations = mapView.annotations.filter { !($0 is MKUserLocation) }
        mapView.removeAnnotations(currentAnnotations)
        
        if let dest = destinationCoordinate {
            let annotation = MKPointAnnotation()
            annotation.coordinate = dest
            annotation.title = destinationTitle ?? "Destination"
            mapView.addAnnotation(annotation)
        }
        
        // 4. Update Route Polyline (Trimming support & Foreground restore)
        context.coordinator.refreshPolylineOverlay(on: mapView)
        
        // 5. Single Pin Camera Focus
        if let dest = destinationCoordinate, routePolylineCoordinates.isEmpty {
            let region = MKCoordinateRegion(center: dest, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
            mapView.setRegion(region, animated: true)
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapKitMapView
        weak var mapView: MKMapView?
        var lastRecenterTrigger: Int = 0
        var lastRouteCount: Int = 0
        
        init(_ parent: MapKitMapView) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(handleForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        
        deinit {
            NotificationCenter.default.removeObserver(self)
        }
        
        @objc func handleForeground() {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let mv = self.mapView else { return }
                self.refreshPolylineOverlay(on: mv)
            }
        }
        
        func refreshPolylineOverlay(on mapView: MKMapView) {
            mapView.removeOverlays(mapView.overlays)
            if !parent.routePolylineCoordinates.isEmpty {
                let polyline = MKPolyline(coordinates: parent.routePolylineCoordinates, count: parent.routePolylineCoordinates.count)
                mapView.addOverlay(polyline)
                
                if lastRouteCount != parent.routePolylineCoordinates.count {
                    lastRouteCount = parent.routePolylineCoordinates.count
                    let rect = polyline.boundingMapRect
                    mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 80, left: 40, bottom: 120, right: 40), animated: true)
                }
            }
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard parent.isPickingDestination, let mapView = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: mapView)
            let coord = mapView.convert(point, toCoordinateFrom: mapView)
            parent.onSelectCoordinate(coord)
        }
        
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let polyline = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = UIColor(red: 1.0, green: 0.4, blue: 0.0, alpha: 0.95) // KTM Orange
                renderer.lineWidth = 7.0
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
        
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard !(annotation is MKUserLocation) else { return nil }
            
            let reuseId = "DestinationPin"
            var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? MKMarkerAnnotationView
            if pinView == nil {
                pinView = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseId)
                pinView?.canShowCallout = true
            } else {
                pinView?.annotation = annotation
            }
            pinView?.markerTintColor = UIColor(red: 1.0, green: 0.4, blue: 0.0, alpha: 1.0) // KTM Orange
            pinView?.glyphImage = UIImage(systemName: "flag.fill")
            return pinView
        }
    }
}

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
    var isMapDark: Bool = true
    var focusParkedTrigger: Int = 0
    var parkedLocation: ParkedLocation? = nil
    let onSelectCoordinate: (CLLocationCoordinate2D) -> Void
    
    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        context.coordinator.mapView = mapView
        mapView.showsUserLocation = true
        mapView.userTrackingMode = .followWithHeading
        mapView.showsCompass = false
        mapView.showsScale = true
        mapView.showsBuildings = false // Disable 3D building triangulation log spam
        mapView.isPitchEnabled = false // Strictly 2D mode for motorcycle navigation
        mapView.overrideUserInterfaceStyle = isMapDark ? .dark : .light
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        mapView.addGestureRecognizer(tapGesture)
        
        hideAttributionSubviews(in: mapView)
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
        guard mapView.bounds.width > 0 && mapView.bounds.height > 0 else { return }
        
        context.coordinator.parent = self
        context.coordinator.mapView = mapView
        
        // 0. Update Map Interface Style (Dark / Light Mode)
        let style: UIUserInterfaceStyle = isMapDark ? .dark : .light
        if mapView.overrideUserInterfaceStyle != style {
            mapView.overrideUserInterfaceStyle = style
        }
        
        // 1. Update Map Type & Traffic Overlays
        if mapView.mapType != (isSatellite ? .hybrid : .standard) {
            mapView.mapType = isSatellite ? .hybrid : .standard
        }
        if mapView.showsTraffic != showsTraffic {
            mapView.showsTraffic = showsTraffic
        }
        
        // 2. Handle Recenter Trigger
        if context.coordinator.lastRecenterTrigger != recenterTrigger {
            context.coordinator.lastRecenterTrigger = recenterTrigger
            if mapView.userLocation.location != nil {
                mapView.setUserTrackingMode(.followWithHeading, animated: true)
            }
        }
        
        // 2b. Handle Parked Bike Focus Trigger
        if context.coordinator.lastFocusParkedTrigger != focusParkedTrigger, let parked = parkedLocation {
            context.coordinator.lastFocusParkedTrigger = focusParkedTrigger
            let region = MKCoordinateRegion(center: parked.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005))
            mapView.setRegion(region, animated: true)
        }
        
        // 3. Update Annotations (Destination Pin & Parked Location Pin)
        context.coordinator.updateAnnotations(on: mapView, coordinate: destinationCoordinate, title: destinationTitle, parked: parkedLocation)
        
        // 4. Update Route Polyline — Diffing check
        context.coordinator.refreshPolylineOverlayIfNeeded(on: mapView)
        
        // 5. Single Pin Camera Focus
        if let dest = destinationCoordinate, routePolylineCoordinates.isEmpty {
            if context.coordinator.lastFocusedDestination == nil ||
                context.coordinator.lastFocusedDestination?.latitude != dest.latitude ||
                context.coordinator.lastFocusedDestination?.longitude != dest.longitude {
                context.coordinator.lastFocusedDestination = dest
                let region = MKCoordinateRegion(center: dest, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
                mapView.setRegion(region, animated: true)
            }
        } else if routePolylineCoordinates.isEmpty {
            context.coordinator.lastFocusedDestination = nil
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapKitMapView
        weak var mapView: MKMapView?
        var lastRecenterTrigger: Int = 0
        var lastFocusParkedTrigger: Int = 0
        var lastRouteCount: Int = 0
        var lastFirstCoord: CLLocationCoordinate2D?
        var lastLastCoord: CLLocationCoordinate2D?
        var lastAnnotationCoord: CLLocationCoordinate2D?
        var lastAnnotationTitle: String?
        var lastParkedCoord: CLLocationCoordinate2D?
        var lastFocusedDestination: CLLocationCoordinate2D?
        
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
                self.forceRefreshPolylineOverlay(on: mv)
            }
        }
        
        func updateAnnotations(on mapView: MKMapView, coordinate: CLLocationCoordinate2D?, title: String?, parked: ParkedLocation?) {
            let destChanged = (lastAnnotationCoord?.latitude != coordinate?.latitude || lastAnnotationCoord?.longitude != coordinate?.longitude || lastAnnotationTitle != title)
            let parkedChanged = (lastParkedCoord?.latitude != parked?.latitude || lastParkedCoord?.longitude != parked?.longitude)
            
            guard destChanged || parkedChanged else { return }
            
            lastAnnotationCoord = coordinate
            lastAnnotationTitle = title
            lastParkedCoord = parked?.coordinate
            
            let currentAnnotations = mapView.annotations.filter { !($0 is MKUserLocation) }
            mapView.removeAnnotations(currentAnnotations)
            
            if let dest = coordinate {
                let annotation = MKPointAnnotation()
                annotation.coordinate = dest
                annotation.title = title ?? "Destination"
                mapView.addAnnotation(annotation)
            }
            
            if let p = parked {
                let annotation = ParkedBikeAnnotation()
                annotation.coordinate = p.coordinate
                annotation.title = "\(p.displayName) Parked"
                annotation.subtitle = p.address
                mapView.addAnnotation(annotation)
            }
        }
        
        func refreshPolylineOverlayIfNeeded(on mapView: MKMapView) {
            let coords = parent.routePolylineCoordinates
            if coords.isEmpty {
                if !mapView.overlays.isEmpty {
                    mapView.removeOverlays(mapView.overlays)
                    lastRouteCount = 0
                    lastFirstCoord = nil
                    lastLastCoord = nil
                }
                return
            }
            
            let firstCoord = coords.first
            let lastCoord = coords.last
            
            let countUnchanged = (lastRouteCount == coords.count)
            let firstUnchanged = (lastFirstCoord?.latitude == firstCoord?.latitude && lastFirstCoord?.longitude == firstCoord?.longitude)
            let lastUnchanged = (lastLastCoord?.latitude == lastCoord?.latitude && lastLastCoord?.longitude == lastCoord?.longitude)
            
            if countUnchanged && firstUnchanged && lastUnchanged && !mapView.overlays.isEmpty {
                return // No change in polyline overlay, skip redundant re-creation
            }
            
            forceRefreshPolylineOverlay(on: mapView)
        }
        
        func forceRefreshPolylineOverlay(on mapView: MKMapView) {
            let coords = parent.routePolylineCoordinates
            mapView.removeOverlays(mapView.overlays)
            if !coords.isEmpty {
                let polyline = MKPolyline(coordinates: coords, count: coords.count)
                mapView.addOverlay(polyline)
                
                let isNewRoute = (lastRouteCount != coords.count && abs(lastRouteCount - coords.count) > 10)
                lastRouteCount = coords.count
                lastFirstCoord = coords.first
                lastLastCoord = coords.last
                
                if isNewRoute {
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
            
            if annotation is ParkedBikeAnnotation {
                let reuseId = "ParkedBikePin"
                var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? MKMarkerAnnotationView
                if pinView == nil {
                    pinView = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseId)
                    pinView?.canShowCallout = true
                } else {
                    pinView?.annotation = annotation
                }
                pinView?.markerTintColor = UIColor(red: 1.0, green: 0.4, blue: 0.0, alpha: 1.0) // KTM Orange
                pinView?.glyphImage = UIImage(systemName: "motorcycle")
                return pinView
            }
            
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

final class ParkedBikeAnnotation: MKPointAnnotation {}

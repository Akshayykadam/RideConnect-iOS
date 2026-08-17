import SwiftUI
import MapKit

struct MapKitMapView: UIViewRepresentable {
    var originCoordinate: CLLocationCoordinate2D? = nil
    var originTitle: String? = nil
    let destinationCoordinate: CLLocationCoordinate2D?
    let destinationTitle: String?
    let routePolylineCoordinates: [CLLocationCoordinate2D]
    let isPickingDestination: Bool
    var isPickingOrigin: Bool = false
    let isSatellite: Bool
    let showsTraffic: Bool
    let recenterTrigger: Int
    var isMapDark: Bool = true
    var focusParkedTrigger: Int = 0
    var parkedLocation: ParkedLocation? = nil
    var squadMembers: [SquadMember] = []
    var focusMemberTrigger: Int = 0
    var focusedMemberCoordinate: CLLocationCoordinate2D? = nil
    var fitAllSquadTrigger: Int = 0
    @Binding var mapCenterCoordinate: CLLocationCoordinate2D
    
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
        
        // 2c. Handle Squad Member Focus Trigger
        if context.coordinator.lastFocusMemberTrigger != focusMemberTrigger, let target = focusedMemberCoordinate {
            context.coordinator.lastFocusMemberTrigger = focusMemberTrigger
            let region = MKCoordinateRegion(center: target, span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008))
            mapView.setRegion(region, animated: true)
        }
        
        // 3. Update Origin, Destination and Parked Bike Annotations
        context.coordinator.updateStaticAnnotations(
            on: mapView,
            origin: originCoordinate,
            originTitle: originTitle,
            destination: destinationCoordinate,
            destinationTitle: destinationTitle,
            parked: parkedLocation
        )
        
        // 3b. Update Squad Member Annotations
        context.coordinator.updateSquadAnnotations(on: mapView, members: squadMembers)
        
        // 4. Update Route Polyline — Diffing check
        context.coordinator.refreshPolylineOverlayIfNeeded(on: mapView)
        
        // 5. Camera Framing
        if let dest = destinationCoordinate, routePolylineCoordinates.isEmpty {
            if let orig = originCoordinate {
                // Frame both origin and destination
                let minLat = min(orig.latitude, dest.latitude)
                let maxLat = max(orig.latitude, dest.latitude)
                let minLon = min(orig.longitude, dest.longitude)
                let maxLon = max(orig.longitude, dest.longitude)
                let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
                let span = MKCoordinateSpan(latitudeDelta: max(abs(maxLat - minLat) * 1.5, 0.02), longitudeDelta: max(abs(maxLon - minLon) * 1.5, 0.02))
                let region = MKCoordinateRegion(center: center, span: span)
                mapView.setRegion(region, animated: true)
            } else {
                if context.coordinator.lastFocusedDestination == nil ||
                    context.coordinator.lastFocusedDestination?.latitude != dest.latitude ||
                    context.coordinator.lastFocusedDestination?.longitude != dest.longitude {
                    context.coordinator.lastFocusedDestination = dest
                    let region = MKCoordinateRegion(center: dest, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
                    mapView.setRegion(region, animated: true)
                }
            }
        } else if routePolylineCoordinates.isEmpty {
            context.coordinator.lastFocusedDestination = nil
        }
        
        // Fit all squad members camera animation
        if fitAllSquadTrigger > 0 && fitAllSquadTrigger != context.coordinator.lastFitAllSquadTrigger {
            context.coordinator.lastFitAllSquadTrigger = fitAllSquadTrigger
            var points: [CLLocationCoordinate2D] = []
            if let userLoc = mapView.userLocation.location?.coordinate {
                points.append(userLoc)
            }
            let validMembers = squadMembers.filter { $0.lat != 0.0 && $0.lng != 0.0 }
            points.append(contentsOf: validMembers.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) })
            
            if points.count == 1 {
                let region = MKCoordinateRegion(center: points[0], span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
                mapView.setRegion(region, animated: true)
            } else if points.count > 1 {
                var minLat = points[0].latitude
                var maxLat = points[0].latitude
                var minLng = points[0].longitude
                var maxLng = points[0].longitude
                for pt in points {
                    minLat = min(minLat, pt.latitude)
                    maxLat = max(maxLat, pt.latitude)
                    minLng = min(minLng, pt.longitude)
                    maxLng = max(maxLng, pt.longitude)
                }
                let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLng + maxLng) / 2)
                let span = MKCoordinateSpan(latitudeDelta: max(abs(maxLat - minLat) * 1.5, 0.02), longitudeDelta: max(abs(maxLng - minLng) * 1.5, 0.02))
                let region = MKCoordinateRegion(center: center, span: span)
                mapView.setRegion(region, animated: true)
            }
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
        var lastFocusMemberTrigger: Int = 0
        var lastFitAllSquadTrigger: Int = 0
        var lastRouteCount: Int = 0
        var lastFirstCoord: CLLocationCoordinate2D?
        var lastLastCoord: CLLocationCoordinate2D?
        var lastAnnotationCoord: CLLocationCoordinate2D?
        var lastAnnotationTitle: String?
        var lastOriginCoord: CLLocationCoordinate2D?
        var lastOriginTitle: String?
        var lastParkedCoord: CLLocationCoordinate2D?
        var lastFocusedDestination: CLLocationCoordinate2D?
        
        var squadAnnotationsMap: [String: SquadRiderAnnotation] = [:]
        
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
        
        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            parent.mapCenterCoordinate = mapView.centerCoordinate
        }
        
        func updateStaticAnnotations(
            on mapView: MKMapView,
            origin: CLLocationCoordinate2D?,
            originTitle: String?,
            destination: CLLocationCoordinate2D?,
            destinationTitle: String?,
            parked: ParkedLocation?
        ) {
            let origChanged = (lastOriginCoord?.latitude != origin?.latitude || lastOriginCoord?.longitude != origin?.longitude || lastOriginTitle != originTitle)
            let destChanged = (lastAnnotationCoord?.latitude != destination?.latitude || lastAnnotationCoord?.longitude != destination?.longitude || lastAnnotationTitle != destinationTitle)
            let parkedChanged = (lastParkedCoord?.latitude != parked?.latitude || lastParkedCoord?.longitude != parked?.longitude)
            
            guard origChanged || destChanged || parkedChanged else { return }
            
            lastOriginCoord = origin
            lastOriginTitle = originTitle
            lastAnnotationCoord = destination
            lastAnnotationTitle = destinationTitle
            lastParkedCoord = parked?.coordinate
            
            let staticAnnotations = mapView.annotations.filter {
                !($0 is MKUserLocation) && !($0 is SquadRiderAnnotation)
            }
            mapView.removeAnnotations(staticAnnotations)
            
            if let orig = origin {
                let annotation = StartPointAnnotation()
                annotation.coordinate = orig
                annotation.title = originTitle ?? "Start Location"
                mapView.addAnnotation(annotation)
            }
            
            if let dest = destination {
                let annotation = DestinationPointAnnotation()
                annotation.coordinate = dest
                annotation.title = destinationTitle ?? "Destination"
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
        
        func updateSquadAnnotations(on mapView: MKMapView, members: [SquadMember]) {
            let currentUserId = SquadManager.shared.myUserId
            let activeMembers = members.filter { $0.id != currentUserId && $0.lat != 0.0 && $0.lng != 0.0 }
            let activeIds = Set(activeMembers.map { $0.id })
            
            // Remove any SquadRiderAnnotations from the map that are no longer active
            let currentSquadAnnotations = mapView.annotations.compactMap { $0 as? SquadRiderAnnotation }
            for annotation in currentSquadAnnotations where !activeIds.contains(annotation.memberId) {
                mapView.removeAnnotation(annotation)
                squadAnnotationsMap.removeValue(forKey: annotation.memberId)
            }
            
            for (id, annotation) in squadAnnotationsMap where !activeIds.contains(id) {
                mapView.removeAnnotation(annotation)
                squadAnnotationsMap.removeValue(forKey: id)
            }
            
            guard !activeMembers.isEmpty else {
                let allSquadOnMap = mapView.annotations.compactMap { $0 as? SquadRiderAnnotation }
                mapView.removeAnnotations(allSquadOnMap)
                squadAnnotationsMap.removeAll()
                return
            }
            
            // Add or update annotations
            for member in activeMembers {
                if let existing = squadAnnotationsMap[member.id] {
                    existing.member = member
                    if existing.coordinate.latitude != member.lat || existing.coordinate.longitude != member.lng {
                        UIView.animate(withDuration: 0.8, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: {
                            existing.coordinate = member.coordinate
                        })
                    }
                    if let annotationView = mapView.view(for: existing) as? SquadRiderAnnotationView {
                        annotationView.update(with: member)
                    }
                } else {
                    let annotation = SquadRiderAnnotation(member: member)
                    squadAnnotationsMap[member.id] = annotation
                    mapView.addAnnotation(annotation)
                }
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
                return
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
                    mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 140, left: 40, bottom: 140, right: 40), animated: true)
                }
            }
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            // Dismiss keyboard on tap — no random pin placement on map touches
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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
            
            if let squadAnnotation = annotation as? SquadRiderAnnotation {
                let reuseId = "SquadRiderPin"
                var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? SquadRiderAnnotationView
                if pinView == nil {
                    pinView = SquadRiderAnnotationView(annotation: squadAnnotation, reuseIdentifier: reuseId)
                } else {
                    pinView?.annotation = squadAnnotation
                }
                pinView?.update(with: squadAnnotation.member)
                return pinView
            }
            
            if annotation is StartPointAnnotation {
                let reuseId = "StartPointPin"
                var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? MKMarkerAnnotationView
                if pinView == nil {
                    pinView = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseId)
                    pinView?.canShowCallout = true
                } else {
                    pinView?.annotation = annotation
                }
                pinView?.markerTintColor = UIColor(red: 0.0, green: 0.82, blue: 0.95, alpha: 1.0) // Cyan Start Marker
                pinView?.glyphImage = UIImage(systemName: "location.north.circle.fill")
                return pinView
            }
            
            if annotation is DestinationPointAnnotation || (annotation is MKPointAnnotation && !(annotation is ParkedBikeAnnotation)) {
                let reuseId = "DestinationPin"
                var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? MKMarkerAnnotationView
                if pinView == nil {
                    pinView = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseId)
                    pinView?.canShowCallout = true
                } else {
                    pinView?.annotation = annotation
                }
                pinView?.markerTintColor = UIColor(red: 1.0, green: 0.4, blue: 0.0, alpha: 1.0)
                pinView?.glyphImage = UIImage(systemName: "flag.fill")
                return pinView
            }
            
            if annotation is ParkedBikeAnnotation {
                let reuseId = "ParkedBikePin"
                var pinView = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) as? MKMarkerAnnotationView
                if pinView == nil {
                    pinView = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseId)
                    pinView?.canShowCallout = true
                } else {
                    pinView?.annotation = annotation
                }
                pinView?.markerTintColor = UIColor(red: 1.0, green: 0.4, blue: 0.0, alpha: 1.0)
                pinView?.glyphImage = UIImage(systemName: "motorcycle")
                return pinView
            }
            
            return nil
        }
    }
}

// MARK: - Specific Annotation Classes

final class StartPointAnnotation: MKPointAnnotation {}
final class DestinationPointAnnotation: MKPointAnnotation {}
final class ParkedBikeAnnotation: MKPointAnnotation {}

// MARK: - Squad Rider Annotation & Find-My Style View

final class SquadRiderAnnotation: NSObject, MKAnnotation {
    let memberId: String
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var member: SquadMember
    
    init(member: SquadMember) {
        self.memberId = member.id
        self.coordinate = member.coordinate
        self.member = member
        super.init()
    }
    
    var title: String? {
        member.name
    }
    
    var subtitle: String? {
        "\(member.bikeModel) · \(Int(member.speed)) km/h"
    }
}

final class SquadRiderAnnotationView: MKAnnotationView {
    private let haloView = UIView()
    private let puckView = UIView()
    private let initialsLabel = UILabel()
    private let pillContainer = UIView()
    private let pillLabel = UILabel()
    
    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        setupViews()
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setupViews()
    }
    
    private func setupViews() {
        canShowCallout = false
        frame = CGRect(x: 0, y: 0, width: 80, height: 70)
        centerOffset = CGPoint(x: 0, y: -20)
        
        // 1. Halo View
        haloView.frame = CGRect(x: 20, y: 0, width: 40, height: 40)
        haloView.layer.cornerRadius = 20
        haloView.alpha = 0.25
        addSubview(haloView)
        
        // 2. Puck View
        puckView.frame = CGRect(x: 24, y: 4, width: 32, height: 32)
        puckView.layer.cornerRadius = 16
        puckView.layer.borderWidth = 2.5
        puckView.layer.borderColor = UIColor.white.cgColor
        puckView.layer.shadowColor = UIColor.black.cgColor
        puckView.layer.shadowOpacity = 0.4
        puckView.layer.shadowOffset = CGSize(width: 0, height: 3)
        puckView.layer.shadowRadius = 4
        addSubview(puckView)
        
        // 3. Initials Label
        initialsLabel.frame = puckView.bounds
        initialsLabel.textAlignment = .center
        initialsLabel.textColor = .white
        initialsLabel.font = .systemFont(ofSize: 12, weight: .black)
        puckView.addSubview(initialsLabel)
        
        // 4. Pill Container
        pillContainer.frame = CGRect(x: 0, y: 40, width: 80, height: 18)
        pillContainer.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 0.92)
        pillContainer.layer.cornerRadius = 9
        pillContainer.layer.borderWidth = 1.0
        addSubview(pillContainer)
        
        // 5. Pill Label
        pillLabel.frame = pillContainer.bounds
        pillLabel.textAlignment = .center
        pillLabel.textColor = .white
        pillLabel.font = .systemFont(ofSize: 9, weight: .bold)
        pillContainer.addSubview(pillLabel)
    }
    
    func update(with member: SquadMember) {
        let riderColor = UIColor(hexString: member.color)
        
        haloView.backgroundColor = riderColor
        puckView.backgroundColor = riderColor
        pillContainer.layer.borderColor = riderColor.cgColor
        
        initialsLabel.text = String(member.name.prefix(2)).uppercased()
        
        let rolePrefix: String
        switch member.getRiderRole() {
        case .leader: rolePrefix = "★ "
        case .sweeper: rolePrefix = "SWEEPER: "
        default: rolePrefix = ""
        }
        
        let extraStr: String
        if let dist = SquadManager.shared.distanceToMemberMeters(member) {
            if dist < 10 {
                extraStr = " · Nearby"
            } else if dist < 1000 {
                extraStr = " · \(Int(dist))m"
            } else {
                extraStr = String(format: " · %.1fkm", dist / 1000.0)
            }
        } else if member.speed > 2 {
            extraStr = " · \(Int(member.speed)) km/h"
        } else {
            extraStr = ""
        }
        
        let fullText = "\(rolePrefix)\(member.name)\(extraStr)"
        pillLabel.text = fullText
        
        // Resize pill to fit text
        let font = UIFont.systemFont(ofSize: 9, weight: .bold)
        let textSize = (fullText as NSString).size(withAttributes: [.font: font])
        let pillWidth = max(textSize.width + 14, 50)
        pillContainer.frame = CGRect(x: (bounds.width - pillWidth) / 2, y: 40, width: pillWidth, height: 18)
        pillLabel.frame = pillContainer.bounds
    }
}

// MARK: - UIColor Hex Helper

extension UIColor {
    convenience init(hexString: String) {
        let cleanHex = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleanHex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleanHex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 255, 102, 0)
        }
        self.init(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
    }
}

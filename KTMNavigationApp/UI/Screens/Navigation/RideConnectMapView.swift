import SwiftUI
import MapLibre
import CoreLocation
import Network

final class MapNetworkMonitor: ObservableObject {
    static let shared = MapNetworkMonitor()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.ktmnav.mapNetworkMonitor")
    @Published private(set) var isOnline: Bool = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = (path.status == .satisfied)
            DispatchQueue.main.async {
                if self?.isOnline != satisfied {
                    self?.isOnline = satisfied
                }
            }
        }
        monitor.start(queue: queue)
    }
}

struct RideConnectMapView: UIViewRepresentable {
    var originCoordinate: CLLocationCoordinate2D? = nil
    var originTitle: String? = nil
    var waypoints: [WaypointItem] = []
    let destinationCoordinate: CLLocationCoordinate2D?
    let destinationTitle: String?
    let routePolylineCoordinates: [CLLocationCoordinate2D]
    var allRoutes: [NavRoute] = []
    var selectedRouteIndex: Int = 0
    var upcomingTurnCoordinate: CLLocationCoordinate2D? = nil
    var poiMarkers: [PhotonSearchResult] = []
    var onSelectRoute: ((Int) -> Void)? = nil
    var onSelectCoordinate: ((CLLocationCoordinate2D) -> Void)? = nil
    var onSelectPOI: ((PhotonSearchResult) -> Void)? = nil
    var currentHeading: Int = 0
    let isPickingDestination: Bool
    var isPickingOrigin: Bool = false
    let isSatellite: Bool
    let showsTraffic: Bool
    var isNavigating: Bool = false
    let recenterTrigger: Int
    var isMapDark: Bool = true
    var focusParkedTrigger: Int = 0
    var parkedLocation: ParkedLocation? = nil
    var squadMembers: [SquadMember] = []
    var focusMemberTrigger: Int = 0
    var focusedMemberCoordinate: CLLocationCoordinate2D? = nil
    var fitAllSquadTrigger: Int = 0
    @Binding var mapCenterCoordinate: CLLocationCoordinate2D

    @ObservedObject private var networkMonitor = MapNetworkMonitor.shared

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    static func resolveStyleURL(isDark: Bool, isOnline: Bool) -> URL? {
        let styleName = isDark ? "ktm_style_night" : "ktm_style_day"
        return Bundle.main.url(forResource: styleName, withExtension: "json")
    }

    func makeUIView(context: Context) -> MLNMapView {
        let isOnline = networkMonitor.isOnline
        let styleUrl = Self.resolveStyleURL(isDark: isMapDark, isOnline: isOnline)

        let mapView = MLNMapView(frame: .zero, styleURL: styleUrl)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = context.coordinator
        context.coordinator.mapView = mapView
        context.coordinator.currentIsMapDark = isMapDark
        context.coordinator.currentIsOnline = isOnline

        mapView.showsUserLocation = false // Custom topmost GPU-rendered KTM chevron / pulse marker
        mapView.attributionButton.isHidden = true
        mapView.logoView.isHidden = true
        mapView.compassView.isHidden = true
        mapView.allowsTilting = true
        mapView.allowsRotating = true

        if let initialLoc = DeviceSensorProvider.shared.location,
           initialLoc.coordinate.latitude != 0,
           initialLoc.coordinate.longitude != 0 {
            mapView.setCenter(initialLoc.coordinate, zoomLevel: 15.0, animated: false)
            context.coordinator.hasCenteredOnUserLocation = true
            DispatchQueue.main.async {
                mapCenterCoordinate = initialLoc.coordinate
            }
        } else {
            mapView.setCenter(mapCenterCoordinate, zoomLevel: 13.0, animated: false)
        }

        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tapGesture.cancelsTouchesInView = false
        mapView.addGestureRecognizer(tapGesture)

        let longPressGesture = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPressGesture.minimumPressDuration = 0.45
        mapView.addGestureRecognizer(longPressGesture)

        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.mapView = mapView

        // 0. Dynamic Day/Night Style Switching + Online/Offline Google POI Overlay
        let isOnline = networkMonitor.isOnline
        if context.coordinator.currentIsMapDark != isMapDark {
            context.coordinator.currentIsMapDark = isMapDark
            context.coordinator.resetChangeGates()
            if let styleUrl = Self.resolveStyleURL(isDark: isMapDark, isOnline: isOnline) {
                mapView.styleURL = styleUrl
            }
        }
        if context.coordinator.currentIsOnline != isOnline {
            context.coordinator.currentIsOnline = isOnline
            context.coordinator.refreshGooglePOIOverlayIfNeeded(on: mapView, force: true)
        }

        // 1. Update Navigation 3D Mode & DisplayLink Smooth Follow-Camera
        let wasNavigating = context.coordinator.wasNavigating
        context.coordinator.wasNavigating = isNavigating

        if isNavigating && !wasNavigating {
            context.coordinator.isUserTrackingNavigation = true
            context.coordinator.startDisplayLink()
        } else if !isNavigating && wasNavigating {
            context.coordinator.isUserTrackingNavigation = false
            context.coordinator.stopDisplayLink()
            let resetCam = mapView.camera
            resetCam.pitch = 0.0
            resetCam.heading = 0.0
            mapView.setCamera(resetCam, withDuration: 0.45, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
        }

        // 2. Recenter trigger
        if recenterTrigger != context.coordinator.lastRecenterTrigger {
            context.coordinator.lastRecenterTrigger = recenterTrigger
            context.coordinator.isUserTrackingNavigation = true
            context.coordinator.resetSmoothCameraState()
            if isNavigating {
                context.coordinator.startDisplayLink()
            } else if let loc = DeviceSensorProvider.shared.location?.coordinate {
                let cam = MLNMapCamera(lookingAtCenter: loc, altitude: 1200.0, pitch: 0.0, heading: 0.0)
                mapView.setCamera(cam, withDuration: 0.45, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
            }
        }

        // 3. Focus Parked Bike
        if focusParkedTrigger != context.coordinator.lastFocusParkedTrigger, let parked = parkedLocation {
            context.coordinator.lastFocusParkedTrigger = focusParkedTrigger
            context.coordinator.isUserTrackingNavigation = false
            let cam = MLNMapCamera(lookingAtCenter: parked.coordinate, altitude: 600.0, pitch: 0.0, heading: 0.0)
            mapView.setCamera(cam, withDuration: 0.5, animationTimingFunction: nil)
        }

        // 4. Focus Squad Member
        if focusMemberTrigger != context.coordinator.lastFocusMemberTrigger, let coord = focusedMemberCoordinate {
            context.coordinator.lastFocusMemberTrigger = focusMemberTrigger
            context.coordinator.isUserTrackingNavigation = false
            let cam = MLNMapCamera(lookingAtCenter: coord, altitude: 800.0, pitch: 0.0, heading: 0.0)
            mapView.setCamera(cam, withDuration: 0.5, animationTimingFunction: nil)
        }

        // 5. Fit All Squad Members
        if fitAllSquadTrigger != context.coordinator.lastFitAllSquadTrigger {
            context.coordinator.lastFitAllSquadTrigger = fitAllSquadTrigger
            context.coordinator.fitAllSquad(on: mapView)
        }

        // 6. Change-Gated Layer, Traffic, Satellite, POI, and Annotation Updates
        context.coordinator.updateStyleToggles(on: mapView)
        context.coordinator.updateLayersDataIfNeeded(on: mapView)
        context.coordinator.updatePOILayerIfNeeded(on: mapView)
        context.coordinator.updateAnnotationsIfNeeded(on: mapView)
        context.coordinator.updateSquadAnnotations(on: mapView, members: squadMembers)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: RideConnectMapView
        weak var mapView: MLNMapView?

        var currentIsMapDark = true
        var currentIsOnline = true
        var hasCenteredOnUserLocation = false
        var wasNavigating = false
        var isUserTrackingNavigation = false

        var lastRecenterTrigger = 0
        var lastFocusParkedTrigger = 0
        var lastFocusMemberTrigger = 0
        var lastFitAllSquadTrigger = 0

        // Change gates to avoid redundant GeoJSON re-tessellation
        private var lastFittedRouteId: String?
        private var lastAllRoutesCount = -1
        private var lastSelectedRouteIndex = -1
        private var lastActiveCoordCount = -1
        private var lastActiveFirstLat: Double = 0
        private var lastTurnCoord: CLLocationCoordinate2D?
        private var lastPOIIds: [String] = []
        private var lastAnnotationKey: String = ""
        private var lastFocusedDestKey: String = ""
        private var lastShowsTraffic: Bool?
        private var lastIsSatellite: Bool?
        private var lastUserLat: Double = 0
        private var lastUserLon: Double = 0
        private var lastSquadKey: String = ""
        private var regionDebounceWorkItem: DispatchWorkItem?
        private var squadAnnotationsMap: [String: SquadMLNAnnotation] = [:]

        // 120Hz DisplayLink smooth camera interpolation state
        private var displayLink: CADisplayLink?
        private var lastDisplayTick: CFTimeInterval = 0
        private var smoothLat: Double = .nan
        private var smoothLon: Double = .nan
        private var smoothBearing: Double = .nan
        private var smoothZoom: Double = .nan
        private var smoothSpeedMps: Double = 0

        // Layer & Source IDs
        private let satelliteSourceId = "esri-satellite-source"
        private let satelliteLayerId = "esri-satellite-layer"

        private let liveTrafficSourceId = "live-traffic-raster-source"
        private let liveTrafficLayerId = "live-traffic-raster-layer"

        private let altSourceId = "alt-route-source"
        private let altCasingId = "alt-route-casing"
        private let altInnerId = "alt-route-inner"

        private let activeSourceId = "active-route-source"
        private let activeCasingId = "active-route-casing"
        private let activeInnerId = "active-route-inner"

        private let trafficSourceId = "traffic-spans-source"
        private let trafficLayerId = "traffic-spans-layer"

        private let turnArrowSourceId = "turn-arrow-source"
        private let turnArrowCasingId = "turn-arrow-casing"
        private let turnArrowCoreId = "turn-arrow-core"

        private let poiSourceId = "poi-markers-source"
        private let poiCircleLayerId = "poi-circles-layer"
        private let poiLabelLayerId = "poi-labels-layer"

        private let googlePoisSourceId = "google-pois-source"
        private let googlePoisCircleLayerId = "google-pois-circle-layer"
        private let googlePoisLabelLayerId = "google-pois-label-layer"
        private var googlePOIMarkers: [PhotonSearchResult] = []
        private var lastGooglePOIFetchCoord: CLLocationCoordinate2D?
        private var googlePOIFetchTask: Task<Void, Never>?

        private let userSourceId = "user-location-source"
        private let userPulseLayerId = "user-location-pulse"
        private let userDotLayerId = "user-location-dot"

        // Google live-traffic keyless raster tile template (congestion + incidents)
        private static let liveTrafficTileURL =
            "https://www.google.com/maps/vt/pb=!1m4!1m3!1i{z}!2i{x}!3i{y}!2m9!1e2!2straffic!3i999999" +
            "!4m2!1sincidents!2s1!4m2!1sincidents_text!2s1!3m8!2sen!3sus!5e1105!12m4!1e68!2m2!1sset!2sRoadmap!4e0!5m1!1e0"

        // Esri World Imagery satellite tiles
        private static let satelliteTileURL =
            "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"

        init(_ parent: RideConnectMapView) {
            self.parent = parent
        }

        deinit {
            displayLink?.invalidate()
        }

        func resetChangeGates() {
            lastAllRoutesCount = -1
            lastSelectedRouteIndex = -1
            lastActiveCoordCount = -1
            lastTurnCoord = nil
            lastPOIIds = []
            lastAnnotationKey = ""
            lastShowsTraffic = nil
            lastIsSatellite = nil
            lastUserLat = 0
            lastUserLon = 0
            lastSquadKey = ""
        }

        func resetSmoothCameraState() {
            smoothLat = .nan
            smoothLon = .nan
            smoothBearing = .nan
            smoothZoom = .nan
        }

        // MARK: - 120Hz DisplayLink Smooth Camera & Puck

        func startDisplayLink() {
            guard displayLink == nil else { return }
            lastDisplayTick = CACurrentMediaTime()
            let link = CADisplayLink(target: self, selector: #selector(onDisplayTick(_:)))
            if #available(iOS 15.0, *) {
                link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            }
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func stopDisplayLink() {
            displayLink?.invalidate()
            displayLink = nil
            resetSmoothCameraState()
        }

        @objc private func onDisplayTick(_ link: CADisplayLink) {
            guard let mapView = mapView, parent.isNavigating else {
                stopDisplayLink()
                return
            }

            let now = link.timestamp
            let dt = min(0.05, max(0.001, now - lastDisplayTick))
            lastDisplayTick = now

            guard let loc = DeviceSensorProvider.shared.location,
                  loc.coordinate.latitude != 0,
                  loc.coordinate.longitude != 0 else { return }

            // Update puck position immediately on GPU layer
            if let style = mapView.style,
               let userSource = style.source(withIdentifier: userSourceId) as? MLNShapeSource {
                let pt = MLNPointFeature()
                pt.coordinate = loc.coordinate
                userSource.shape = pt
            }

            guard isUserTrackingNavigation else { return }

            let targetLat = loc.coordinate.latitude
            let targetLon = loc.coordinate.longitude
            let targetBearing: Double = {
                if loc.course >= 0 { return loc.course }
                let h = DeviceSensorProvider.shared.heading
                if h != 0 { return Double(h) }
                if parent.currentHeading != 0 { return Double(parent.currentHeading) }
                return mapView.camera.heading
            }()

            let speedMps = max(0.0, loc.speed)
            smoothSpeedMps += (speedMps - smoothSpeedMps) * (1.0 - exp(-dt / 0.6))
            // Speed-adaptive zoom (17.5 at low speed -> 15.2 at highway speed)
            let speedFrac = min(1.0, smoothSpeedMps / 30.0)
            let targetZoom = 17.5 - speedFrac * 2.3

            if smoothLat.isNaN {
                smoothLat = targetLat
                smoothLon = targetLon
                smoothBearing = targetBearing
                smoothZoom = targetZoom
            } else {
                let alpha = 1.0 - exp(-dt / 0.14)
                smoothLat += (targetLat - smoothLat) * alpha
                smoothLon += (targetLon - smoothLon) * alpha
                smoothZoom += (targetZoom - smoothZoom) * (1.0 - exp(-dt / 0.35))

                var deltaB = targetBearing - smoothBearing
                while deltaB > 180 { deltaB -= 360 }
                while deltaB < -180 { deltaB += 360 }
                smoothBearing = (smoothBearing + deltaB * alpha + 360).truncatingRemainder(dividingBy: 360)
            }

            let center = CLLocationCoordinate2D(latitude: smoothLat, longitude: smoothLon)
            let altitude = MLNAltitudeForZoomLevel(smoothZoom, 55.0, center.latitude, mapView.bounds.size)
            let cam = MLNMapCamera(
                lookingAtCenter: center,
                altitude: max(120.0, altitude),
                pitch: 55.0,
                heading: smoothBearing
            )
            mapView.setCamera(cam, animated: false)
        }

        // MARK: - MLNStyle Setup

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            setupLayers(style: style)
            resetChangeGates()
            updateStyleToggles(on: mapView)
            updateLayersDataIfNeeded(on: mapView)
            updatePOILayerIfNeeded(on: mapView)
        }

        private func setupLayers(style: MLNStyle) {
            // 1. 3D Building Extrusions (shown at close zoom >= 15.5 for 60/120fps panning)
            if let existing3D = style.layer(withIdentifier: "building-3d") as? MLNFillExtrusionStyleLayer {
                existing3D.minimumZoomLevel = 15.5
                existing3D.fillExtrusionColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor(hex: "#1D2C3B") : UIColor(hex: "#D0D3CA"))
                existing3D.fillExtrusionOpacity = NSExpression(forConstantValue: 0.78)
            } else if let openmaptilesSource = style.source(withIdentifier: "openmaptiles") {
                let extrusionLayer = MLNFillExtrusionStyleLayer(identifier: "3d-buildings", source: openmaptilesSource)
                extrusionLayer.sourceLayerIdentifier = "building"
                extrusionLayer.minimumZoomLevel = 15.5
                extrusionLayer.fillExtrusionColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor(hex: "#1D2C3B") : UIColor(hex: "#D0D3CA"))
                extrusionLayer.fillExtrusionHeight = NSExpression(format: "mln_coalesce({render_height, height, 12.0})")
                extrusionLayer.fillExtrusionBase = NSExpression(format: "mln_coalesce({render_min_height, min_height, 0.0})")
                extrusionLayer.fillExtrusionOpacity = NSExpression(forConstantValue: 0.78)
                style.addLayer(extrusionLayer)
            }

            // 2. Alternative Route Sources & Layers (Muted Slate-Gray)
            let altSource = MLNShapeSource(identifier: altSourceId, shape: nil, options: nil)
            style.addSource(altSource)

            let altCasing = MLNLineStyleLayer(identifier: altCasingId, source: altSource)
            altCasing.lineColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor(hex: "#1E293B") : UIColor(hex: "#475569"))
            altCasing.lineWidth = NSExpression(forConstantValue: 8.0)
            altCasing.lineCap = NSExpression(forConstantValue: "round")
            altCasing.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(altCasing)

            let altInner = MLNLineStyleLayer(identifier: altInnerId, source: altSource)
            altInner.lineColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor(hex: "#64748B") : UIColor(hex: "#94A3B8"))
            altInner.lineWidth = NSExpression(forConstantValue: 5.5)
            altInner.lineCap = NSExpression(forConstantValue: "round")
            altInner.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(altInner)

            // 3 & 4. Active Route Sources & Layers (Google Maps Navigation Blue)
            let activeSource = MLNShapeSource(identifier: activeSourceId, shape: nil, options: nil)
            style.addSource(activeSource)

            let activeCasing = MLNLineStyleLayer(identifier: activeCasingId, source: activeSource)
            activeCasing.lineColor = NSExpression(forConstantValue: UIColor(hex: "#1558D6"))
            activeCasing.lineWidth = NSExpression(forConstantValue: 9.5)
            activeCasing.lineCap = NSExpression(forConstantValue: "round")
            activeCasing.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(activeCasing)

            let activeInner = MLNLineStyleLayer(identifier: activeInnerId, source: activeSource)
            activeInner.lineColor = NSExpression(forConstantValue: UIColor(hex: "#4285F4"))
            activeInner.lineWidth = NSExpression(forConstantValue: 6.5)
            activeInner.lineCap = NSExpression(forConstantValue: "round")
            activeInner.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(activeInner)

            // 5. Route Traffic Congestion Spans
            let trafficSource = MLNShapeSource(identifier: trafficSourceId, shape: nil, options: nil)
            style.addSource(trafficSource)

            let trafficLayer = MLNLineStyleLayer(identifier: trafficLayerId, source: trafficSource)
            trafficLayer.lineColor = NSExpression(
                format: "TERNARY(level == 3, %@, TERNARY(level == 2, %@, %@))",
                UIColor(hex: "#A50E0E"),
                UIColor(hex: "#EA4335"),
                UIColor(hex: "#FBBC04")
            )
            trafficLayer.lineWidth = NSExpression(forConstantValue: 6.5)
            trafficLayer.lineCap = NSExpression(forConstantValue: "round")
            trafficLayer.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(trafficLayer)

            // 6. Dynamic Maneuver Turn Arrow (White on Deep Blue)
            let arrowSource = MLNShapeSource(identifier: turnArrowSourceId, shape: nil, options: nil)
            style.addSource(arrowSource)

            let arrowCasing = MLNLineStyleLayer(identifier: turnArrowCasingId, source: arrowSource)
            arrowCasing.lineColor = NSExpression(forConstantValue: UIColor(hex: "#0F44A8"))
            arrowCasing.lineWidth = NSExpression(forConstantValue: 7.0)
            arrowCasing.lineCap = NSExpression(forConstantValue: "round")
            arrowCasing.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(arrowCasing)

            let arrowCore = MLNLineStyleLayer(identifier: turnArrowCoreId, source: arrowSource)
            arrowCore.lineColor = NSExpression(forConstantValue: UIColor.white)
            arrowCore.lineWidth = NSExpression(forConstantValue: 4.5)
            arrowCore.lineCap = NSExpression(forConstantValue: "round")
            arrowCore.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(arrowCore)

            // 6b. GPU-Rendered Interactive POI Pins
            let poiSource = MLNShapeSource(identifier: poiSourceId, shape: nil, options: nil)
            style.addSource(poiSource)

            let poiCircles = MLNCircleStyleLayer(identifier: poiCircleLayerId, source: poiSource)
            poiCircles.circleRadius = NSExpression(forConstantValue: 10.0)
            poiCircles.circleColor = NSExpression(forConstantValue: UIColor(hex: "#FF6600"))
            poiCircles.circleStrokeWidth = NSExpression(forConstantValue: 2.0)
            poiCircles.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            style.addLayer(poiCircles)

            let poiLabels = MLNSymbolStyleLayer(identifier: poiLabelLayerId, source: poiSource)
            poiLabels.text = NSExpression(forKeyPath: "title")
            poiLabels.textFontSize = NSExpression(forConstantValue: 11.0)
            poiLabels.textColor = NSExpression(forConstantValue: UIColor.white)
            poiLabels.textHaloColor = NSExpression(forConstantValue: UIColor.black.withAlphaComponent(0.85))
            poiLabels.textHaloWidth = NSExpression(forConstantValue: 1.5)
            poiLabels.textAnchor = NSExpression(forConstantValue: "top")
            poiLabels.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.1)))
            poiLabels.textAllowsOverlap = NSExpression(forConstantValue: false)
            style.addLayer(poiLabels)

            // 6b. Google Maps (Vela) POI Overlay (when online)
            let googleSource = MLNShapeSource(identifier: googlePoisSourceId, shape: nil, options: nil)
            style.addSource(googleSource)

            let googleCircles = MLNCircleStyleLayer(identifier: googlePoisCircleLayerId, source: googleSource)
            googleCircles.circleRadius = NSExpression(forConstantValue: 4.5)
            googleCircles.circleColor = NSExpression(forKeyPath: "color")
            googleCircles.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            googleCircles.circleStrokeWidth = NSExpression(forConstantValue: 1.5)
            style.addLayer(googleCircles)

            let googleLabels = MLNSymbolStyleLayer(identifier: googlePoisLabelLayerId, source: googleSource)
            googleLabels.text = NSExpression(forKeyPath: "title")
            googleLabels.textFontSize = NSExpression(forConstantValue: 11.0)
            googleLabels.textColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor.white.withAlphaComponent(0.92) : UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.95))
            googleLabels.textHaloColor = NSExpression(forConstantValue: parent.isMapDark ? UIColor.black.withAlphaComponent(0.88) : UIColor.white.withAlphaComponent(0.92))
            googleLabels.textHaloWidth = NSExpression(forConstantValue: 1.5)
            googleLabels.textAnchor = NSExpression(forConstantValue: "top")
            googleLabels.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 0.8)))
            googleLabels.textAllowsOverlap = NSExpression(forConstantValue: false)
            googleLabels.maximumTextWidth = NSExpression(forConstantValue: 10.0)
            style.addLayer(googleLabels)

            // 7. Topmost User Location Marker (KTM Orange Pulsing Dot)
            let userSource = MLNShapeSource(identifier: userSourceId, shape: nil, options: nil)
            style.addSource(userSource)

            let pulseLayer = MLNCircleStyleLayer(identifier: userPulseLayerId, source: userSource)
            pulseLayer.circleRadius = NSExpression(forConstantValue: 16.0)
            pulseLayer.circleColor = NSExpression(forConstantValue: UIColor(hex: "#FF6600").withAlphaComponent(0.28))
            pulseLayer.circlePitchAlignment = NSExpression(forConstantValue: "map")
            style.addLayer(pulseLayer)

            let dotLayer = MLNCircleStyleLayer(identifier: userDotLayerId, source: userSource)
            dotLayer.circleRadius = NSExpression(forConstantValue: 7.5)
            dotLayer.circleColor = NSExpression(forConstantValue: UIColor(hex: "#FF6600"))
            dotLayer.circleStrokeWidth = NSExpression(forConstantValue: 2.5)
            dotLayer.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            dotLayer.circlePitchAlignment = NSExpression(forConstantValue: "map")
            style.addLayer(dotLayer)

            refreshGooglePOIOverlayIfNeeded(on: mapView, force: true)
        }

        func refreshGooglePOIOverlayIfNeeded(on mapView: MLNMapView?, force: Bool) {
            guard let mapView = mapView,
                  let style = mapView.style,
                  let googleSource = style.source(withIdentifier: googlePoisSourceId) as? MLNShapeSource else { return }

            guard currentIsOnline else {
                googlePOIFetchTask?.cancel()
                googlePOIMarkers = []
                googleSource.shape = nil
                return
            }

            guard mapView.zoomLevel >= 13.0 else {
                googleSource.shape = nil
                return
            }

            let center = mapView.centerCoordinate
            if !force, let last = lastGooglePOIFetchCoord {
                let dist = CLLocation(latitude: center.latitude, longitude: center.longitude)
                    .distance(from: CLLocation(latitude: last.latitude, longitude: last.longitude))
                if dist < 250 { return }
            }
            lastGooglePOIFetchCoord = center

            googlePOIFetchTask?.cancel()
            googlePOIFetchTask = Task { [weak self, weak mapView] in
                let pois = await PhotonSearchService.shared.fetchVelaViewportPOIs(center: center)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self = self, let mv = mapView,
                          let src = mv.style?.source(withIdentifier: self.googlePoisSourceId) as? MLNShapeSource else { return }
                    self.googlePOIMarkers = pois
                    let features: [MLNPointFeature] = pois.map { poi in
                        let f = MLNPointFeature()
                        f.coordinate = poi.coordinate
                        f.attributes = [
                            "id": poi.id,
                            "title": poi.title,
                            "color": Self.googlePOIColorHex(for: poi.osmValue)
                        ]
                        return f
                    }
                    src.shape = MLNShapeCollectionFeature(shapes: features)
                }
            }
        }

        private static func googlePOIColorHex(for osmValue: String?) -> String {
            switch osmValue {
            case "fuel": return "#FF6600"
            case "cafe": return "#F59E0B"
            case "restaurant": return "#EF4444"
            case "hotel": return "#8B5CF6"
            case "hospital", "pharmacy": return "#10B981"
            default: return "#38BDF8"
            }
        }

        func updateStyleToggles(on mapView: MLNMapView) {
            guard let style = mapView.style else { return }

            if lastShowsTraffic != parent.showsTraffic {
                lastShowsTraffic = parent.showsTraffic
                if parent.showsTraffic {
                    if style.layer(withIdentifier: liveTrafficLayerId) == nil {
                        let src = MLNRasterTileSource(
                            identifier: liveTrafficSourceId,
                            tileURLTemplates: [Self.liveTrafficTileURL],
                            options: [.tileSize: 256, .minimumZoomLevel: 6, .maximumZoomLevel: 19]
                        )
                        style.addSource(src)
                        let layer = MLNRasterStyleLayer(identifier: liveTrafficLayerId, source: src)
                        layer.rasterOpacity = NSExpression(forConstantValue: 0.88)
                        if let altCasing = style.layer(withIdentifier: altCasingId) {
                            style.insertLayer(layer, below: altCasing)
                        } else {
                            style.addLayer(layer)
                        }
                    } else {
                        style.layer(withIdentifier: liveTrafficLayerId)?.isVisible = true
                    }
                } else {
                    if let layer = style.layer(withIdentifier: liveTrafficLayerId) {
                        style.removeLayer(layer)
                    }
                    if let src = style.source(withIdentifier: liveTrafficSourceId) {
                        style.removeSource(src)
                    }
                }
            }

            if lastIsSatellite != parent.isSatellite {
                lastIsSatellite = parent.isSatellite
                if parent.isSatellite {
                    if style.layer(withIdentifier: satelliteLayerId) == nil {
                        let satSource = MLNRasterTileSource(
                            identifier: satelliteSourceId,
                            tileURLTemplates: [Self.satelliteTileURL],
                            options: [.tileSize: 256, .maximumZoomLevel: 19]
                        )
                        style.addSource(satSource)
                        let satLayer = MLNRasterStyleLayer(identifier: satelliteLayerId, source: satSource)
                        if let waterLayer = style.layer(withIdentifier: "water") {
                            style.insertLayer(satLayer, above: waterLayer)
                        } else {
                            style.addLayer(satLayer)
                        }
                    } else {
                        style.layer(withIdentifier: satelliteLayerId)?.isVisible = true
                    }
                } else {
                    if let layer = style.layer(withIdentifier: satelliteLayerId) {
                        style.removeLayer(layer)
                    }
                    if let src = style.source(withIdentifier: satelliteSourceId) {
                        style.removeSource(src)
                    }
                }
            }
        }

        func updateLayersDataIfNeeded(on mapView: MLNMapView) {
            guard let style = mapView.style else { return }

            let activeCoords: [CLLocationCoordinate2D] = {
                if parent.allRoutes.count > 1, parent.selectedRouteIndex < parent.allRoutes.count {
                    return parent.allRoutes[parent.selectedRouteIndex].polylineCoordinates
                }
                return parent.routePolylineCoordinates
            }()

            let firstLat = activeCoords.first?.latitude ?? 0
            let routesChanged = (lastAllRoutesCount != parent.allRoutes.count) ||
                (lastSelectedRouteIndex != parent.selectedRouteIndex) ||
                (lastActiveCoordCount != activeCoords.count) ||
                (lastActiveFirstLat != firstLat)

            if routesChanged {
                lastAllRoutesCount = parent.allRoutes.count
                lastSelectedRouteIndex = parent.selectedRouteIndex
                lastActiveCoordCount = activeCoords.count
                lastActiveFirstLat = firstLat

                // Alternative routes
                if let altSource = style.source(withIdentifier: altSourceId) as? MLNShapeSource {
                    if parent.allRoutes.count > 1 {
                        let altFeatures: [MLNPolylineFeature] = parent.allRoutes.enumerated().compactMap { idx, route in
                            guard idx != parent.selectedRouteIndex, route.polylineCoordinates.count >= 2 else { return nil }
                            var coords = route.polylineCoordinates
                            return MLNPolylineFeature(coordinates: &coords, count: UInt(coords.count))
                        }
                        altSource.shape = MLNShapeCollectionFeature(shapes: altFeatures)
                    } else {
                        altSource.shape = nil
                    }
                }

                // Active route
                if let activeSource = style.source(withIdentifier: activeSourceId) as? MLNShapeSource {
                    if activeCoords.count >= 2 {
                        var coords = activeCoords
                        activeSource.shape = MLNPolylineFeature(coordinates: &coords, count: UInt(coords.count))
                    } else {
                        activeSource.shape = nil
                    }
                }

                // Fit bounds when new route is previewed
                let currentRouteKey = parent.allRoutes.first?.id ?? (activeCoords.isEmpty ? nil : "\(activeCoords.count)_\(firstLat)")
                if !parent.isNavigating,
                   let key = currentRouteKey,
                   key != lastFittedRouteId,
                   activeCoords.count >= 2 {
                    lastFittedRouteId = key
                    var allPts = activeCoords
                    for r in parent.allRoutes { allPts.append(contentsOf: r.polylineCoordinates) }
                    if let bounds = boundsForCoordinates(allPts) {
                        let insets = UIEdgeInsets(top: 140, left: 45, bottom: 230, right: 45)
                        mapView.setVisibleCoordinateBounds(bounds, edgePadding: insets, animated: true, completionHandler: nil)
                    }
                } else if currentRouteKey == nil {
                    lastFittedRouteId = nil
                }

                // Traffic spans along active route
                if let trafficSource = style.source(withIdentifier: trafficSourceId) as? MLNShapeSource {
                    if parent.showsTraffic,
                       parent.selectedRouteIndex < parent.allRoutes.count,
                       !parent.allRoutes[parent.selectedRouteIndex].trafficSpans.isEmpty {
                        let spans = parent.allRoutes[parent.selectedRouteIndex].trafficSpans
                        trafficSource.shape = MLNShapeCollectionFeature(shapes: buildTrafficFeatures(coords: activeCoords, spans: spans))
                    } else {
                        trafficSource.shape = nil
                    }
                }
            }

            // Dynamic maneuver turn arrow (change-gated)
            let turnChanged = (lastTurnCoord?.latitude != parent.upcomingTurnCoordinate?.latitude) ||
                (lastTurnCoord?.longitude != parent.upcomingTurnCoordinate?.longitude) ||
                routesChanged
            if turnChanged {
                lastTurnCoord = parent.upcomingTurnCoordinate
                if let arrowSource = style.source(withIdentifier: turnArrowSourceId) as? MLNShapeSource {
                    if parent.isNavigating,
                       let turnCoord = parent.upcomingTurnCoordinate,
                       CLLocationCoordinate2DIsValid(turnCoord),
                       let arrow = TurnArrowGeometry.buildArrow(routeCoordinates: activeCoords, turnCoordinate: turnCoord) {
                        var shaft = arrow.shaftCoordinates
                        var head = arrow.arrowheadCoordinates
                        let f1 = MLNPolylineFeature(coordinates: &shaft, count: UInt(shaft.count))
                        let f2 = MLNPolylineFeature(coordinates: &head, count: UInt(head.count))
                        arrowSource.shape = MLNShapeCollectionFeature(shapes: [f1, f2])
                    } else {
                        arrowSource.shape = nil
                    }
                }
            }

            // Static user location update when not navigating (change-gated)
            if !parent.isNavigating,
               let loc = DeviceSensorProvider.shared.location?.coordinate,
               loc.latitude != 0, loc.longitude != 0,
               (abs(loc.latitude - lastUserLat) > 0.00002 || abs(loc.longitude - lastUserLon) > 0.00002),
               let userSource = style.source(withIdentifier: userSourceId) as? MLNShapeSource {
                lastUserLat = loc.latitude
                lastUserLon = loc.longitude
                let pt = MLNPointFeature()
                pt.coordinate = loc
                userSource.shape = pt
            }
        }

        func updatePOILayerIfNeeded(on mapView: MLNMapView) {
            let newIds = parent.poiMarkers.map { $0.id }
            guard newIds != lastPOIIds,
                  let style = mapView.style,
                  let poiSource = style.source(withIdentifier: poiSourceId) as? MLNShapeSource else { return }

            lastPOIIds = newIds
            let features: [MLNPointFeature] = parent.poiMarkers.map { poi in
                let pt = MLNPointFeature()
                pt.coordinate = poi.coordinate
                pt.attributes = ["id": poi.id, "title": poi.title]
                return pt
            }
            poiSource.shape = features.isEmpty ? nil : MLNShapeCollectionFeature(shapes: features)

            if !parent.poiMarkers.isEmpty && !parent.isNavigating,
               let bounds = boundsForCoordinates(parent.poiMarkers.map { $0.coordinate }) {
                let insets = UIEdgeInsets(top: 150, left: 45, bottom: 200, right: 45)
                mapView.setVisibleCoordinateBounds(bounds, edgePadding: insets, animated: true, completionHandler: nil)
            }
        }

        private func buildTrafficFeatures(coords: [CLLocationCoordinate2D], spans: [TrafficSpan]) -> [MLNPolylineFeature] {
            guard coords.count >= 2 else { return [] }
            var cumDist: [Double] = [0.0]
            for i in 1..<coords.count {
                let d = CLLocation(latitude: coords[i - 1].latitude, longitude: coords[i - 1].longitude)
                    .distance(from: CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude))
                cumDist.append(cumDist[i - 1] + d)
            }

            var features: [MLNPolylineFeature] = []
            for span in spans where span.level >= 1 && span.lengthMeters > 0 {
                let startM = span.startMeters
                let endM = startM + span.lengthMeters
                var spanCoords = coords.enumerated().compactMap { (i, c) -> CLLocationCoordinate2D? in
                    (cumDist[i] >= startM && cumDist[i] <= endM) ? c : nil
                }
                if spanCoords.count >= 2 {
                    let feat = MLNPolylineFeature(coordinates: &spanCoords, count: UInt(spanCoords.count))
                    feat.attributes = ["level": span.level]
                    features.append(feat)
                }
            }
            return features
        }

        private func boundsForCoordinates(_ coords: [CLLocationCoordinate2D]) -> MLNCoordinateBounds? {
            guard let first = coords.first else { return nil }
            var minLat = first.latitude, maxLat = first.latitude
            var minLon = first.longitude, maxLon = first.longitude
            for c in coords {
                minLat = min(minLat, c.latitude)
                maxLat = max(maxLat, c.latitude)
                minLon = min(minLon, c.longitude)
                maxLon = max(maxLon, c.longitude)
            }
            return MLNCoordinateBounds(
                sw: CLLocationCoordinate2D(latitude: minLat, longitude: minLon),
                ne: CLLocationCoordinate2D(latitude: maxLat, longitude: maxLon)
            )
        }

        // MARK: - Change-Gated Annotations

        func updateAnnotationsIfNeeded(on mapView: MLNMapView) {
            let key = "\(parent.originCoordinate?.latitude ?? 0),\(parent.waypoints.count),\(parent.destinationCoordinate?.latitude ?? 0),\(parent.parkedLocation?.latitude ?? 0)"
            guard key != lastAnnotationKey else { return }
            lastAnnotationKey = key

            let existingStatic = (mapView.annotations ?? []).filter { !($0 is SquadMLNAnnotation) }
            mapView.removeAnnotations(existingStatic)

            var toAdd: [MLNAnnotation] = []
            if let origin = parent.originCoordinate {
                let ann = RoleMLNAnnotation(role: .origin)
                ann.coordinate = origin
                ann.title = parent.originTitle ?? "Start"
                toAdd.append(ann)
            }
            for (idx, wp) in parent.waypoints.enumerated() {
                if let coord = wp.coordinate {
                    let ann = RoleMLNAnnotation(role: .waypoint(idx + 1))
                    ann.coordinate = coord
                    ann.title = wp.title.isEmpty ? "Stop \(idx + 1)" : wp.title
                    toAdd.append(ann)
                }
            }
            if let dest = parent.destinationCoordinate {
                let ann = RoleMLNAnnotation(role: .destination)
                ann.coordinate = dest
                ann.title = parent.destinationTitle ?? "Destination"
                toAdd.append(ann)
            }
            if let parked = parent.parkedLocation {
                let ann = RoleMLNAnnotation(role: .parked)
                ann.coordinate = parked.coordinate
                ann.title = "\(parked.displayName) Parked"
                ann.subtitle = parked.address
                toAdd.append(ann)
            }
            if !toAdd.isEmpty {
                mapView.addAnnotations(toAdd)
            }

            // Zoom & frame the selected/tapped place above the bottom Place Details card
            if let dest = parent.destinationCoordinate {
                let destKey = "\(dest.latitude),\(dest.longitude)"
                if destKey != lastFocusedDestKey {
                    lastFocusedDestKey = destKey
                    if !parent.isNavigating && parent.routePolylineCoordinates.isEmpty {
                        let span = 0.0035
                        let bounds = MLNCoordinateBounds(
                            sw: CLLocationCoordinate2D(latitude: dest.latitude - span, longitude: dest.longitude - span),
                            ne: CLLocationCoordinate2D(latitude: dest.latitude + span, longitude: dest.longitude + span)
                        )
                        let insets = UIEdgeInsets(top: 130, left: 50, bottom: 320, right: 50)
                        mapView.setVisibleCoordinateBounds(bounds, edgePadding: insets, animated: true, completionHandler: nil)
                    }
                }
            } else {
                lastFocusedDestKey = ""
            }
        }

        func updateSquadAnnotations(on mapView: MLNMapView, members: [SquadMember]) {
            let currentUserId = SquadManager.shared.myUserId
            let activeMembers = members.filter { $0.id != currentUserId && $0.lat != 0.0 && $0.lng != 0.0 }
            let squadKey = activeMembers.map { "\($0.id):\($0.lat):\($0.lng)" }.joined(separator: "|")
            guard squadKey != lastSquadKey else { return }
            lastSquadKey = squadKey

            let activeIds = Set(activeMembers.map { $0.id })

            for (id, ann) in squadAnnotationsMap where !activeIds.contains(id) {
                mapView.removeAnnotation(ann)
                squadAnnotationsMap.removeValue(forKey: id)
            }

            for member in activeMembers {
                if let existing = squadAnnotationsMap[member.id] {
                    existing.member = member
                    existing.coordinate = member.coordinate
                } else {
                    let ann = SquadMLNAnnotation(member: member)
                    squadAnnotationsMap[member.id] = ann
                    mapView.addAnnotation(ann)
                }
            }
        }

        func fitAllSquad(on mapView: MLNMapView) {
            var coords = parent.squadMembers
                .filter { $0.lat != 0.0 && $0.lng != 0.0 }
                .map { $0.coordinate }
            if let myLoc = DeviceSensorProvider.shared.location?.coordinate {
                coords.append(myLoc)
            }
            guard let bounds = boundsForCoordinates(coords) else { return }
            let insets = UIEdgeInsets(top: 120, left: 50, bottom: 160, right: 50)
            mapView.setVisibleCoordinateBounds(bounds, edgePadding: insets, animated: true, completionHandler: nil)
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            if let squadAnn = annotation as? SquadMLNAnnotation {
                let reuseId = "SquadPin"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId) ?? MLNAnnotationView(annotation: squadAnn, reuseIdentifier: reuseId)
                view.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
                view.backgroundColor = UIColor(hex: "#00D1F2")
                view.layer.cornerRadius = 16
                view.layer.borderColor = UIColor.white.cgColor
                view.layer.borderWidth = 2
                return view
            }

            guard let roleAnn = annotation as? RoleMLNAnnotation else { return nil }
            let reuseId = roleAnn.role.reuseIdentifier
            let existing = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId)
            let view = existing ?? MLNAnnotationView(annotation: roleAnn, reuseIdentifier: reuseId)

            if case .parked = roleAnn.role {
                view.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
                view.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 0.96)
                view.layer.cornerRadius = 16
                view.layer.borderColor = UIColor(hex: "#FF6600").cgColor
                view.layer.borderWidth = 2.5
                view.layer.shadowColor = UIColor.black.cgColor
                view.layer.shadowOpacity = 0.45
                view.layer.shadowRadius = 4
                view.layer.shadowOffset = CGSize(width: 0, height: 2)

                if view.viewWithTag(901) == nil {
                    let cfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .bold)
                    let icon = UIImageView(image: UIImage(systemName: "parkingsign", withConfiguration: cfg))
                    icon.tag = 901
                    icon.tintColor = .white
                    icon.contentMode = .scaleAspectFit
                    icon.frame = CGRect(x: 6, y: 6, width: 20, height: 20)
                    view.addSubview(icon)
                }
                return view
            }

            if case .destination = roleAnn.role {
                let w: CGFloat = 34
                let h: CGFloat = 42
                view.bounds = CGRect(x: 0, y: 0, width: w, height: h)
                view.backgroundColor = .clear
                view.layer.cornerRadius = 0
                view.layer.borderWidth = 0
                view.centerOffset = CGVector(dx: 0, dy: -h / 2)

                if view.viewWithTag(902) == nil {
                    let pinView = UIView(frame: CGRect(x: 0, y: 0, width: w, height: h))
                    pinView.tag = 902
                    pinView.isUserInteractionEnabled = false

                    let r = (w / 2.0) - 2.0
                    let cx = w / 2.0
                    let cy = (w / 2.0)
                    let tip = CGPoint(x: cx, y: h - 2.0)

                    let rightAngle: CGFloat = .pi * 0.18
                    let leftAngle: CGFloat = .pi * 0.82
                    let pRight = CGPoint(x: cx + r * cos(rightAngle), y: cy + r * sin(rightAngle))
                    let pLeft = CGPoint(x: cx + r * cos(leftAngle), y: cy + r * sin(leftAngle))

                    let path = UIBezierPath()
                    path.addArc(withCenter: CGPoint(x: cx, y: cy), radius: r, startAngle: leftAngle, endAngle: rightAngle, clockwise: true)
                    // Smooth tangent curve from right edge down to tip
                    path.addCurve(
                        to: tip,
                        controlPoint1: CGPoint(x: pRight.x - sin(rightAngle) * r * 0.55, y: pRight.y + cos(rightAngle) * r * 0.55),
                        controlPoint2: CGPoint(x: cx + r * 0.14, y: tip.y - r * 0.45)
                    )
                    // Smooth tangent curve from tip up to left edge
                    path.addCurve(
                        to: pLeft,
                        controlPoint1: CGPoint(x: cx - r * 0.14, y: tip.y - r * 0.45),
                        controlPoint2: CGPoint(x: pLeft.x + sin(rightAngle) * r * 0.55, y: pLeft.y + cos(rightAngle) * r * 0.55)
                    )
                    path.close()

                    let shape = CAShapeLayer()
                    shape.path = path.cgPath
                    shape.fillColor = UIColor(hex: "#FF6600").cgColor
                    shape.strokeColor = UIColor.white.cgColor
                    shape.lineWidth = 2.0
                    shape.shadowColor = UIColor.black.cgColor
                    shape.shadowOpacity = 0.45
                    shape.shadowRadius = 4
                    shape.shadowOffset = CGSize(width: 0, height: 2)
                    pinView.layer.addSublayer(shape)

                    let dotSize: CGFloat = 10
                    let innerDot = UIView(frame: CGRect(
                        x: (w - dotSize) / 2,
                        y: cy - dotSize / 2,
                        width: dotSize,
                        height: dotSize
                    ))
                    innerDot.backgroundColor = .white
                    innerDot.layer.cornerRadius = dotSize / 2
                    pinView.addSubview(innerDot)

                    view.addSubview(pinView)
                }
                return view
            }

            view.bounds = CGRect(x: 0, y: 0, width: 24, height: 24)
            view.layer.cornerRadius = 12
            view.layer.borderColor = UIColor.white.cgColor
            view.layer.borderWidth = 2.5

            switch roleAnn.role {
            case .origin:
                view.backgroundColor = UIColor(hex: "#00D1F2")
            case .waypoint:
                view.backgroundColor = UIColor(hex: "#3B82F6")
            case .destination, .parked:
                break
            }
            return view
        }

        // MARK: - Gestures & Region Tracking

        func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            if reason == .gesturePan || reason == .gesturePinch || reason == .gestureRotate || reason == .gestureTilt {
                if parent.isNavigating {
                    isUserTrackingNavigation = false
                }
            }
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            regionDebounceWorkItem?.cancel()
            let newCenter = mapView.centerCoordinate
            let delay = (parent.isPickingDestination || parent.isPickingOrigin) ? 0.12 : 0.35
            let item = DispatchWorkItem { [weak self] in
                self?.parent.mapCenterCoordinate = newCenter
                self?.refreshGooglePOIOverlayIfNeeded(on: mapView, force: false)
            }
            regionDebounceWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            guard let mv = mapView else { return }
            let point = gesture.location(in: mv)

            // 0. Check if user tapped a GPU-rendered Overpass POI pin
            let hitRect = CGRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32)
            let hitFeatures = mv.visibleFeatures(in: hitRect, styleLayerIdentifiers: [poiCircleLayerId])
            if let firstFeature = hitFeatures.first,
               let poiId = firstFeature.attribute(forKey: "id") as? String,
               let matchedPOI = parent.poiMarkers.first(where: { $0.id == poiId }) {
                KTMHaptics.light()
                parent.onSelectPOI?(matchedPOI)
                return
            }

            // 0a. Check if user tapped a Google Maps (Vela) POI overlay dot/label
            let googleHitFeatures = mv.visibleFeatures(in: hitRect, styleLayerIdentifiers: [googlePoisCircleLayerId, googlePoisLabelLayerId])
            if let firstGoogle = googleHitFeatures.first,
               let gId = firstGoogle.attribute(forKey: "id") as? String,
               let matchedGoogle = googlePOIMarkers.first(where: { $0.id == gId }) {
                KTMHaptics.light()
                parent.onSelectPOI?(matchedGoogle)
                return
            }

            // 0b. Check if user tapped a base-map vector POI label/icon (poi_r1, poi_r7, poi_r20, poi_transit)
            let vectorPOIIds: Set<String> = ["poi_r20", "poi_r7", "poi_r1", "poi_transit"]
            let vectorPOIs = mv.visibleFeatures(in: hitRect, styleLayerIdentifiers: vectorPOIIds)
            if let vFeature = vectorPOIs.first {
                let rawName = (vFeature.attribute(forKey: "name_en") as? String)
                    ?? (vFeature.attribute(forKey: "name:latin") as? String)
                    ?? (vFeature.attribute(forKey: "name") as? String)
                if let poiName = rawName, !poiName.isEmpty {
                    let subclass = vFeature.attribute(forKey: "subclass") as? String
                    let cls = vFeature.attribute(forKey: "class") as? String
                    let coord = vFeature.coordinate
                    let poi = PhotonSearchResult(
                        id: "vec_\(poiName)_\(coord.latitude)_\(coord.longitude)",
                        title: poiName,
                        subtitle: "",
                        coordinate: coord,
                        osmValue: subclass ?? cls,
                        osmKey: cls
                    )
                    KTMHaptics.light()
                    parent.onSelectPOI?(poi)
                    return
                }
            }

            let coord = mv.convert(point, toCoordinateFrom: mv)
            let tapLoc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)

            // 1. Tap collision detection on alternative routes (50m radius)
            if parent.allRoutes.count > 1 {
                var bestIdx: Int?
                var bestDist = 50.0
                for (idx, route) in parent.allRoutes.enumerated() where idx != parent.selectedRouteIndex {
                    for pt in route.polylineCoordinates {
                        let d = tapLoc.distance(from: CLLocation(latitude: pt.latitude, longitude: pt.longitude))
                        if d < bestDist {
                            bestDist = d
                            bestIdx = idx
                        }
                    }
                }
                if let chosen = bestIdx {
                    KTMHaptics.medium()
                    parent.onSelectRoute?(chosen)
                    return
                }
            }

            // 2. Picking mode
            if parent.isPickingDestination || parent.isPickingOrigin {
                KTMHaptics.medium()
                mv.setCenter(coord, animated: true)
                parent.mapCenterCoordinate = coord
                return
            }

            // 3. Idle map tap drops a pin
            if parent.destinationCoordinate == nil || parent.routePolylineCoordinates.isEmpty {
                KTMHaptics.medium()
                parent.mapCenterCoordinate = coord
                parent.onSelectCoordinate?(coord)
            }
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let mv = mapView else { return }
            let point = gesture.location(in: mv)
            let coord = mv.convert(point, toCoordinateFrom: mv)
            KTMHaptics.heavy()
            parent.mapCenterCoordinate = coord
            parent.onSelectCoordinate?(coord)
        }
    }
}

// MARK: - Supporting Annotation & Color Helpers

private enum MapPinRole {
    case origin
    case waypoint(Int)
    case destination
    case parked

    var reuseIdentifier: String {
        switch self {
        case .origin: return "OriginPin"
        case .waypoint(let idx): return "WaypointPin_\(idx)"
        case .destination: return "DestinationPin"
        case .parked: return "ParkedPin"
        }
    }
}

private final class RoleMLNAnnotation: MLNPointAnnotation {
    let role: MapPinRole
    init(role: MapPinRole) {
        self.role = role
        super.init()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class SquadMLNAnnotation: MLNPointAnnotation {
    var member: SquadMember
    init(member: SquadMember) {
        self.member = member
        super.init()
        self.coordinate = member.coordinate
        self.title = member.name
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

extension UIColor {
    convenience init(hex: String) {
        var str = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if str.hasPrefix("#") { str.remove(at: str.startIndex) }
        var rgbValue: UInt64 = 0
        Scanner(string: str).scanHexInt64(&rgbValue)
        self.init(
            red: CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0,
            green: CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0,
            blue: CGFloat(rgbValue & 0x0000FF) / 255.0,
            alpha: 1.0
        )
    }
}

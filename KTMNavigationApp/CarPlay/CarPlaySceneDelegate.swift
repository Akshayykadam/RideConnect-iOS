import Foundation
import CarPlay
import Combine
import CoreLocation
import MapKit
import UIKit
import os.log

/// CarPlay Scene Delegate supporting Apple CarPlay displays on motorcycles (e.g. Chigee, Carpuride).
class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "CarPlay")
    private var interfaceController: CPInterfaceController?
    private var mapTemplate: CPMapTemplate?
    private var navigationSession: CPNavigationSession?
    private var cancellables = Set<AnyCancellable>()
    
    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        logger.info("[CARPLAY] Connected to CarPlay motorcycle head unit")
        
        setupMapTemplate()
        observeNavigationEngine()
    }
    
    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        self.interfaceController = nil
        self.navigationSession = nil
        cancellables.removeAll()
        logger.info("[CARPLAY] Disconnected from CarPlay")
    }
    
    private func setupMapTemplate() {
        let template = CPMapTemplate()
        template.mapDelegate = self
        
        // Setup Map Bar Buttons
        let endRouteButton = CPBarButton(type: .text) { _ in
            NavigationEngine.shared.stopNavigation()
        }
        endRouteButton.title = "END"
        
        template.trailingNavigationBarButtons = [endRouteButton]
        self.mapTemplate = template
        self.interfaceController?.setRootTemplate(template, animated: true, completion: nil)
    }
    
    private func observeNavigationEngine() {
        // Monitor Navigation Engine State
        NavigationEngine.shared.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                if state == .navigating || state == .started {
                    self.startCarPlayNavigationSessionIfNeeded()
                } else if state == .arrived || state == .idle {
                    self.endCarPlayNavigationSession()
                }
            }
            .store(in: &cancellables)
            
        // Monitor Navigation Updates
        NavigationEngine.shared.$currentUpdate
            .receive(on: RunLoop.main)
            .sink { [weak self] update in
                guard let self = self, let update = update else { return }
                self.updateCarPlayManeuver(with: update)
            }
            .store(in: &cancellables)
    }
    
    private func startCarPlayNavigationSessionIfNeeded() {
        guard let mapTemplate = self.mapTemplate, navigationSession == nil else { return }
        
        let destTitle = NavigationEngine.shared.activeDestinationTitle ?? "Destination"
        let destItem = MKMapItem(placemark: MKPlacemark(coordinate: NavigationEngine.shared.activeDestinationCoordinate ?? CLLocationCoordinate2D()))
        destItem.name = destTitle
        
        let trip = CPTrip(
            origin: MKMapItem.forCurrentLocation(),
            destination: destItem,
            routeChoices: []
        )
        
        let session = mapTemplate.startNavigationSession(for: trip)
        self.navigationSession = session
        logger.info("[CARPLAY] Started CarPlay Navigation Session for: \(destTitle)")
    }
    
    private func updateCarPlayManeuver(with update: NavigationUpdate) {
        guard let session = navigationSession else { return }
        
        let maneuver = CPManeuver()
        if let iconImage = UIImage(systemName: update.turnIcon.sfSymbolName) {
            maneuver.symbolImage = iconImage
        }
        maneuver.instructionVariants = [update.turnInstruction]
        
        let distance = Measurement(value: Double(update.distanceToTurnMeters), unit: UnitLength.meters)
        maneuver.initialTravelEstimates = CPTravelEstimates(
            distanceRemaining: distance,
            timeRemaining: TimeInterval(update.etaMinutes * 60)
        )
        
        session.upcomingManeuvers = [maneuver]
    }
    
    private func endCarPlayNavigationSession() {
        navigationSession?.finishTrip()
        navigationSession = nil
        logger.info("[CARPLAY] Ended CarPlay Navigation Session")
    }
}

// MARK: - CPMapTemplateDelegate

extension CarPlaySceneDelegate: CPMapTemplateDelegate {
    func mapTemplate(_ mapTemplate: CPMapTemplate, startedTrip trip: CPTrip, using routeChoice: CPRouteChoice) {
        logger.info("[CARPLAY] Started trip from CarPlay interface")
    }
    
    func mapTemplateDidCancelNavigation(_ mapTemplate: CPMapTemplate) {
        NavigationEngine.shared.stopNavigation()
        logger.info("[CARPLAY] Cancelled navigation from CarPlay interface")
    }
}

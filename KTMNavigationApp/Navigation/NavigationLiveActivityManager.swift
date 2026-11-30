import Foundation
import ActivityKit
import Combine
import CoreLocation
import os.log

/// Manages the lifecycle of the Turn-by-Turn Navigation Live Activity and Dynamic Island representation.
@MainActor
final class NavigationLiveActivityManager: ObservableObject {
    static let shared = NavigationLiveActivityManager()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "LiveActivity")
    
    private var currentActivity: Activity<KTMNavigationActivityAttributes>?
    private var cancellables = Set<AnyCancellable>()
    private var lastUpdatedInstruction: String = ""
    private var lastDistanceMeters: Int = -1
    
    private init() {
        // Clean up any orphaned Live Activities from a previous app session on launch
        if NavigationEngine.shared.navState == .idle {
            endActivity()
        }

        // Monitor Navigation Engine State
        NavigationEngine.shared.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                if state == .navigating || state == .started {
                    self.startActivityIfNeeded()
                } else if state == .arrived || state == .idle {
                    self.endActivity()
                }
            }
            .store(in: &cancellables)
            
        // Monitor Navigation Updates
        NavigationEngine.shared.$currentUpdate
            .receive(on: RunLoop.main)
            .sink { [weak self] update in
                guard let self = self,
                      let update = update,
                      NavigationEngine.shared.navState != .idle,
                      NavigationEngine.shared.navState != .arrived else { return }
                self.updateActivity(with: update)
            }
            .store(in: &cancellables)
    }
    
    /// Starts a Live Activity when active navigation begins.
    func startActivityIfNeeded() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            logger.info("[LIVE_ACTIVITY] Live Activities disabled by user in Settings")
            return
        }
        guard currentActivity == nil else { return }
        
        let destTitle = NavigationEngine.shared.activeDestinationTitle ?? "Destination"
        let bike = UserDefaults.standard.string(forKey: "ktm_selected_bike") ?? "KTM DUKE 390"
        let attributes = KTMNavigationActivityAttributes(destinationTitle: destTitle, bikeModel: bike)
        
        let initialState = KTMNavigationActivityAttributes.ContentState(
            turnIconName: "arrow.up",
            turnInstruction: "Starting navigation...",
            distanceToTurn: "0 m",
            remainingDistance: "--",
            etaFormatted: "--",
            speedKmh: 0,
            leanAngleText: ""
        )
        
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: nil)
            )
            self.currentActivity = activity
            logger.info("[LIVE_ACTIVITY] ✅ Started Navigation Live Activity: \(activity.id)")
        } catch {
            logger.error("[LIVE_ACTIVITY] Failed to start Live Activity: \(error.localizedDescription)")
        }
    }
    
    /// Updates active turn maneuver, countdown distance, remaining km, and telemetry in the Live Activity.
    func updateActivity(with update: NavigationUpdate) {
        if currentActivity == nil {
            startActivityIfNeeded()
        }
        guard let activity = currentActivity else { return }
        
        // Throttling tiny updates
        if lastUpdatedInstruction == update.turnInstruction && abs(lastDistanceMeters - update.distanceToTurnMeters) < 10 {
            return
        }
        lastUpdatedInstruction = update.turnInstruction
        lastDistanceMeters = update.distanceToTurnMeters
        
        let distTurnStr = UnitFormatter.formatDistance(meters: update.distanceToTurnMeters)
        let remDistStr = UnitFormatter.formatDistance(meters: update.remainingDistanceMeters)
        let etaStr = UnitFormatter.formatEta(minutes: update.etaMinutes)
        let speed = Int(max(0, (DeviceSensorProvider.shared.location?.speed ?? 0) * 3.6))
        let leanStr = ""
        let cleanInstruction = cleanInstructionText(update.turnInstruction)
        
        let newState = KTMNavigationActivityAttributes.ContentState(
            turnIconName: update.turnIcon.sfSymbolName,
            turnInstruction: cleanInstruction,
            distanceToTurn: distTurnStr,
            remainingDistance: remDistStr,
            etaFormatted: etaStr,
            speedKmh: speed,
            leanAngleText: leanStr,
            isRerouting: (NavigationEngine.shared.navState == .rerouting)
        )
        
        Task {
            await activity.update(.init(state: newState, staleDate: nil))
        }
    }
    
    private func cleanInstructionText(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[•·\-\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result.isEmpty ? text : result
    }
    
    /// Ends and dismisses ALL active Navigation Live Activities immediately when navigation ends.
    func endActivity() {
        currentActivity = nil
        lastUpdatedInstruction = ""
        lastDistanceMeters = -1

        let activeActivities = Activity<KTMNavigationActivityAttributes>.activities
        guard !activeActivities.isEmpty else { return }
        for activity in activeActivities {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
                self.logger.info("[LIVE_ACTIVITY] Dismissed Navigation Live Activity: \(activity.id)")
            }
        }
    }
}

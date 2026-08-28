import Foundation
import Combine
import SwiftUI

@MainActor
public final class SquadViewModel: ObservableObject {
    @Published public var currentSquad: SquadInfo?
    @Published public var isInSquad: Bool = false
    @Published public var squadMembers: [SquadMember] = []
    @Published public var squadAlerts: [SquadAlert] = []
    @Published public var stragglerAlert: String? = nil
    
    @Published public var isBusy: Bool = false
    @Published public var errorMessage: String? = nil
    
    public var myUserId: String {
        SquadManager.shared.myUserId
    }
    
    private var cancellables = Set<AnyCancellable>()
    private let squadManager = SquadManager.shared
    
    public init() {
        squadManager.$currentSquad
            .receive(on: RunLoop.main)
            .assign(to: &$currentSquad)
            
        squadManager.$isInSquad
            .receive(on: RunLoop.main)
            .assign(to: &$isInSquad)
            
        squadManager.$squadMembers
            .receive(on: RunLoop.main)
            .assign(to: &$squadMembers)
            
        squadManager.$squadAlerts
            .receive(on: RunLoop.main)
            .assign(to: &$squadAlerts)
            
        squadManager.$stragglerAlert
            .receive(on: RunLoop.main)
            .assign(to: &$stragglerAlert)
            
        // Reactively trigger view updates when user's GPS coordinates update
        DeviceSensorProvider.shared.$location
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }
    
    public func getDisplayName() -> String {
        squadManager.getDisplayName()
    }
    
    public func setDisplayName(_ name: String) {
        squadManager.setDisplayName(name)
    }
    
    public func getBikeModel() -> String {
        squadManager.getBikeModel()
    }
    
    public func setBikeModel(_ model: String) {
        squadManager.setBikeModel(model)
    }
    
    public func getRiderColor() -> String {
        squadManager.getRiderColor()
    }
    
    public func setRiderColor(_ color: String) {
        squadManager.setRiderColor(color)
    }
    
    public func clearError() {
        errorMessage = nil
    }
    
    public func createSquad(squadName: String, onSuccess: @escaping (String) -> Void = { _ in }) {
        isBusy = true
        errorMessage = nil
        Task {
            do {
                let code = try await squadManager.createSquad(squadName: squadName)
                self.isBusy = false
                onSuccess(code)
            } catch {
                self.isBusy = false
                self.errorMessage = self.formatErrorMessage(error)
            }
        }
    }
    
    public func joinSquad(code: String, customName: String? = nil, customBike: String? = nil, onSuccess: @escaping () -> Void = {}) {
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await squadManager.joinSquad(code: code, customName: customName, customBike: customBike)
                self.isBusy = false
                onSuccess()
            } catch {
                self.isBusy = false
                self.errorMessage = self.formatErrorMessage(error)
            }
        }
    }
    
    private func formatErrorMessage(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            if nsError.code == -1009 {
                return "No internet connection. Please check your network."
            } else if nsError.code == -1001 {
                return "Request timed out. Please try again."
            } else if nsError.code == -1011 {
                return "Firebase authentication error. Please verify database permissions."
            }
        }
        return error.localizedDescription
    }
    
    public func leaveSquad(onSuccess: @escaping () -> Void = {}) {
        isBusy = true
        Task {
            await squadManager.leaveSquad()
            self.isBusy = false
            onSuccess()
        }
    }
    
    public func endSquad(onSuccess: @escaping () -> Void = {}) {
        isBusy = true
        Task {
            await squadManager.endSquad()
            self.isBusy = false
            onSuccess()
        }
    }
    
    public func sendRegroupAlert() {
        squadManager.sendAlert(
            type: .regroup,
            message: "Regroup requested by \(squadManager.getDisplayName())"
        )
    }
    
    public func triggerSOS() {
        squadManager.triggerSOS()
    }
    
    public func cancelSOS() {
        squadManager.cancelSOS()
    }
    
    public func assignSweeper(memberId: String) {
        squadManager.assignSweeper(memberId: memberId)
    }
    
    public func toggleSweeper(memberId: String) {
        squadManager.toggleSweeper(memberId: memberId)
    }
    
    public func transferLeadership(newLeaderId: String) {
        squadManager.transferLeadership(newLeaderId: newLeaderId)
    }
    
    public func removeMember(memberId: String) {
        squadManager.removeMember(memberId: memberId)
    }
    
    public func clearDestination() {
        squadManager.clearDestination()
    }
    
    public func dismissStragglerAlert() {
        squadManager.dismissStragglerAlert()
    }
    
    public func distanceToMemberMeters(_ member: SquadMember) -> Double? {
        squadManager.distanceToMemberMeters(member)
    }
    
    @Published public var isSoundEnabled: Bool = SquadSoundManager.shared.isSoundEnabled
    @Published public var isVoicePromptsEnabled: Bool = SquadSoundManager.shared.isVoicePromptsEnabled
    @Published public var isSoundEffectsEnabled: Bool = SquadSoundManager.shared.isSoundEffectsEnabled
    
    public func toggleSquadSound() {
        isSoundEnabled = SquadSoundManager.shared.toggleSound()
        if isSoundEnabled {
            SquadSoundManager.shared.play(.connected, announcement: "Squad audio active")
        }
    }
    
    public func setVoicePromptsEnabled(_ enabled: Bool) {
        SquadSoundManager.shared.isVoicePromptsEnabled = enabled
        isVoicePromptsEnabled = enabled
    }
    
    public func setSoundEffectsEnabled(_ enabled: Bool) {
        SquadSoundManager.shared.isSoundEffectsEnabled = enabled
        isSoundEffectsEnabled = enabled
    }
}

import Foundation
import Combine

/// Interface for navigation data providers on iOS.
protocol NavigationProvider {
    var name: String { get }
    var isActive: Bool { get }
    
    var navigationUpdates: AnyPublisher<NavigationUpdate, Never> { get }
    
    func start() async
    func stop() async
}

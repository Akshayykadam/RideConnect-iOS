import Foundation

/// Protocol for authentication providers.
protocol AuthProvider {
    var isAuthenticated: Bool { get }
    func processChallenge(_ data: Data) async throws -> Data
    func encryptPrpcPayload(_ payload: Data) -> Data
    func decryptPrpcPayload(_ encrypted: Data) -> Data
    func reset()
}

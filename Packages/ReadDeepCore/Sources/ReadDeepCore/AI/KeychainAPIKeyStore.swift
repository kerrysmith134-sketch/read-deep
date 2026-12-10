import Foundation

// STUB — implemented by the backend agent (SPEC v0.2 §2).
// Signatures are frozen; replace the bodies.

/// Keychain-backed storage for BYOK keys. Never synced to iCloud.
public struct KeychainAPIKeyStore: APIKeyStoring {
    public let service: String

    public init(service: String = "com.readdeep.llm") {
        self.service = service
    }

    public func save(_ key: String, for providerID: String) throws {
        throw CoreError.notImplemented("KeychainAPIKeyStore.save")
    }

    public func key(for providerID: String) throws -> String? {
        throw CoreError.notImplemented("KeychainAPIKeyStore.key")
    }

    public func removeKey(for providerID: String) throws {
        throw CoreError.notImplemented("KeychainAPIKeyStore.removeKey")
    }
}

import Foundation
import Security

// =============================================================================
// BYOK key storage — SPEC v0.2 §2.3.
//
// Generic passwords keyed by (service, providerID). The key only ever travels
// through `Data` ↔ `String` here; it is never logged, never put into an error
// and never synchronised to iCloud.
// =============================================================================

/// Keychain-backed storage for BYOK keys. Never synced to iCloud.
public struct KeychainAPIKeyStore: APIKeyStoring {
    public let service: String

    public init(service: String = "com.readdeep.llm") {
        self.service = service
    }

    public func save(_ key: String, for providerID: String) throws {
        guard let data = key.data(using: .utf8) else {
            throw KeychainError(status: errSecParam)
        }
        let identity = Self.identity(service: service, account: providerID)

        var newItem = identity
        newItem[kSecValueData as String] = data
        // Device-only: the key must not ride an iCloud backup to another phone.
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(newItem as CFDictionary, nil)
        switch addStatus {
        case errSecSuccess:
            return
        case errSecDuplicateItem:
            // Existing key: overwrite the payload, keep the item's attributes.
            let changes: [String: Any] = [kSecValueData as String: data]
            let updateStatus = SecItemUpdate(identity as CFDictionary, changes as CFDictionary)
            guard updateStatus == errSecSuccess else {
                throw KeychainError(status: updateStatus)
            }
        default:
            throw KeychainError(status: addStatus)
        }
    }

    public func key(for providerID: String) throws -> String? {
        var query = Self.identity(service: service, account: providerID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
                throw KeychainError(status: errSecDecode)
            }
            return key
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError(status: status)
        }
    }

    public func removeKey(for providerID: String) throws {
        let status = SecItemDelete(
            Self.identity(service: service, account: providerID) as CFDictionary
        )
        switch status {
        case errSecSuccess, errSecItemNotFound:
            return
        default:
            throw KeychainError(status: status)
        }
    }

    /// The stable primary key of one provider's item. Shared by every query so
    /// add/copy/update/delete can never disagree on what identifies the item.
    private static func identity(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }
}

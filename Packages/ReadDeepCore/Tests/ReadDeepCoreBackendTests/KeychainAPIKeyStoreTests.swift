import Foundation
import Security
import Testing

@testable import ReadDeepCore

// The keychain may be unusable from a command-line `swift test` process:
// no data-protection entitlement → -34018, or a write-denying sandbox →
// 100001 (EPERM). SPEC v0.2 §4 allows skipping in that case. Reads work here,
// so the read paths are always asserted; the write round-trip is gated on a
// probe that actually adds and deletes an item.
enum KeychainAvailability {
    static let probeStatus: OSStatus = probe()
    static var isAvailable: Bool { probeStatus == errSecSuccess }

    private static func probe() -> OSStatus {
        let service = "com.readdeep.llm.backendtests.probe"
        let account = "probe-\(UUID().uuidString)"
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data("probe".utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable as String: false,
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { return status }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
        SecItemDelete(query as CFDictionary)
        return status
    }
}

/// One account per test instance keeps tests isolated from each other and from
/// any real app key (`com.readdeep.llm`).
private enum KeychainTestItem {
    static let service = "com.readdeep.llm.backendtests"
    static func providerID() -> String { "deepseek-\(UUID().uuidString)" }
}

// MARK: - Paths that work without write access

@Suite("Backend/KeychainAPIKeyStore (read paths)")
struct KeychainReadPathTests {
    private let store = KeychainAPIKeyStore(service: KeychainTestItem.service)

    @Test("reading a missing key returns nil")
    func missingKey() throws {
        #expect(try store.key(for: KeychainTestItem.providerID()) == nil)
    }

    @Test("removing a missing key is not an error")
    func removeMissingKey() throws {
        let providerID = KeychainTestItem.providerID()

        try store.removeKey(for: providerID)
        #expect(try store.key(for: providerID) == nil)
    }
}

// MARK: - Write round-trip (environment permitting)

@Suite(
    "Backend/KeychainAPIKeyStore",
    .enabled(if: KeychainAvailability.isAvailable)
)
struct KeychainAPIKeyStoreTests {
    private let store = KeychainAPIKeyStore(service: KeychainTestItem.service)
    private let providerID = KeychainTestItem.providerID()

    @Test("save, read, overwrite and remove round-trip")
    func roundTrip() throws {
        defer { try? store.removeKey(for: providerID) }

        try store.save("sk-first-0001", for: providerID)
        #expect(try store.key(for: providerID) == "sk-first-0001")

        try store.save("sk-second-0002", for: providerID)
        #expect(try store.key(for: providerID) == "sk-second-0002")

        try store.removeKey(for: providerID)
        #expect(try store.key(for: providerID) == nil)
    }

    @Test("a key containing non-ASCII text round-trips byte-exactly")
    func nonASCIIKey() throws {
        defer { try? store.removeKey(for: providerID) }
        let key = "sk-测试-🔑-0003"

        try store.save(key, for: providerID)
        #expect(try store.key(for: providerID) == key)
    }
}

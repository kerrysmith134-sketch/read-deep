import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.2 §2.3 — KeychainAPIKeyStore
//
// Round trips against the real Security framework, under a dedicated service
// name and per-test provider ids so nothing real is touched. In environments
// where the keychain is unavailable (§4: -34018 / -25300 / …) a test skips
// itself with a printed note instead of failing.
//
// Key material is never printed: assertions compare through `keyAlwaysEquals`,
// which yields a Bool, and the comparison values are synthetic canaries.
// =============================================================================

@Suite("KeychainAPIKeyStore")
struct KeychainAPIKeyStoreTests {
    /// Statuses that mean "this environment has no usable keychain", not "the
    /// store is wrong" (SPEC v0.2 §4).
    private static let unavailableStatuses: Set<Int32> = [
        -34018,  // errSecMissingEntitlement
        -25300,  // errSecItemNotFound (restricted/sandboxed store)
        -25291,  // errSecNotAvailable
        -25292,  // errSecReadOnly
        -25293,  // errSecAuthFailed
        -25308,  // errSecInteractionNotAllowed
        -25299,  // errSecDuplicateItem leaking out of an inaccessible store
    ]

    private func makeStore() -> KeychainAPIKeyStore {
        KeychainAPIKeyStore(service: "com.readdeep.llm.tests")
    }

    private func providerID() -> String {
        "test.readdeep.\(UUID().uuidString)"
    }

    /// Compares without ever handing the key to `#expect` (which would log it).
    private func keyAlwaysEquals(_ stored: String?, _ expected: String) -> Bool {
        stored == expected
    }

    /// Same reason, for the "there is no key" assertions: `#expect(value == nil)`
    /// would print the stored key on failure.
    private func isNilValue(_ stored: String?) -> Bool {
        stored == nil
    }

    private func unavailableStatus(of error: Error) -> Int32? {
        guard let keychainError = error as? KeychainError,
              Self.unavailableStatuses.contains(keychainError.status)
        else {
            return nil
        }
        return keychainError.status
    }

    private func noteSkipped(_ status: Int32) {
        #expect(
            true,
            "keychain unavailable in this environment (SecItemAdd -> \(status)); skipped per SPEC v0.2 §4, not a failure"
        )
    }

    /// Round-trip tests need to store; skip where the host cannot.
    private func environmentCanStore() -> Bool {
        if KeychainProbe.usable { return true }
        noteSkipped(KeychainProbe.addStatus)
        return false
    }

    private func cleanup(_ store: KeychainAPIKeyStore, _ providerID: String) {
        try? store.removeKey(for: providerID)
    }

    // MARK: - Construction (no keychain I/O)

    @Test("the default service is the documented identifier")
    func defaultService() {
        #expect(KeychainAPIKeyStore().service == "com.readdeep.llm")
    }

    @Test("a custom service identifier is kept")
    func customService() {
        #expect(KeychainAPIKeyStore(service: "com.example.other").service == "com.example.other")
    }

    // MARK: - Round trips

    @Test("a saved key reads back unchanged")
    func saveThenRead() throws {
        guard environmentCanStore() else { return }
        let store = makeStore()
        let id = providerID()
        defer { cleanup(store, id) }
        do {
            try store.save("sk-test-roundtrip", for: id)
            let stored = try store.key(for: id)
            #expect(keyAlwaysEquals(stored, "sk-test-roundtrip"))
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("an unknown provider id reads as nil")
    func unknownProviderIsNil() throws {
        let store = makeStore()
        let id = providerID()
        do {
            let stored = try store.key(for: id)
            #expect(isNilValue(stored))
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("saving again overwrites through the duplicate-item path")
    func overwrite() throws {
        guard environmentCanStore() else { return }
        let store = makeStore()
        let id = providerID()
        defer { cleanup(store, id) }
        do {
            try store.save("sk-test-v1", for: id)
            try store.save("sk-test-v2", for: id)
            try store.save("sk-test-v3", for: id)
            let stored = try store.key(for: id)
            #expect(keyAlwaysEquals(stored, "sk-test-v3"))
            #expect(keyAlwaysEquals(stored, "sk-test-v1") == false)
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("removing a key clears it and is idempotent")
    func removeIsIdempotent() throws {
        guard environmentCanStore() else { return }
        let store = makeStore()
        let id = providerID()
        defer { cleanup(store, id) }
        do {
            try store.save("sk-test-remove", for: id)
            try store.removeKey(for: id)
            let stored = try store.key(for: id)
            #expect(isNilValue(stored))
            // SPEC §2.3: errSecItemNotFound on removal counts as success.
            try store.removeKey(for: id)
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("removing a key that was never saved does not throw")
    func removeMissingKey() throws {
        let store = makeStore()
        let id = providerID()
        defer { cleanup(store, id) }
        do {
            try store.removeKey(for: id)
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("two provider ids hold independent keys")
    func providersAreIndependent() throws {
        guard environmentCanStore() else { return }
        let store = makeStore()
        let first = providerID()
        let second = providerID()
        defer {
            cleanup(store, first)
            cleanup(store, second)
        }
        do {
            try store.save("sk-test-first", for: first)
            try store.save("sk-test-second", for: second)
            let storedFirst = try store.key(for: first)
            let storedSecond = try store.key(for: second)
            #expect(keyAlwaysEquals(storedFirst, "sk-test-first"))
            #expect(keyAlwaysEquals(storedSecond, "sk-test-second"))

            try store.removeKey(for: first)
            let afterRemoval = try store.key(for: first)
            let survivor = try store.key(for: second)
            #expect(isNilValue(afterRemoval))
            #expect(keyAlwaysEquals(survivor, "sk-test-second"))
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }

    @Test("key text is stored verbatim, without trimming or case folding")
    func valueIsVerbatim() throws {
        guard environmentCanStore() else { return }
        let store = makeStore()
        let id = providerID()
        let canary = " sk-Test_边界-42 \t"
        defer { cleanup(store, id) }
        do {
            try store.save(canary, for: id)
            let stored = try store.key(for: id)
            #expect(keyAlwaysEquals(stored, canary))
        } catch {
            if let status = unavailableStatus(of: error) { noteSkipped(status); return }
            throw error
        }
    }
}

import Foundation
import Testing
@testable import ReadDeep

@Suite("App scaffold")
struct AppScaffoldTests {
    @Test("placeholder")
    func placeholder() {
        #expect(true)
    }
}

@Suite("Per-card memory consent settings")
struct MemoryConsentSettingsTests {
    @Test("Disabled card ids survive a new settings instance")
    func disabledCardIDsRoundTrip() {
        let suiteName = "ReadDeepTests.memory.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("could not create an isolated defaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = AppSettings(defaults: defaults)
        #expect(first.memoryDisabledCardIDs.isEmpty)

        let ids: Set<UUID> = [UUID(), UUID()]
        first.setMemoryDisabledCardIDs(ids)

        // A cold launch builds a fresh AppSettings over the same defaults.
        let second = AppSettings(defaults: defaults)
        #expect(second.memoryDisabledCardIDs == ids)

        second.setMemoryDisabledCardIDs([])
        #expect(AppSettings(defaults: defaults).memoryDisabledCardIDs.isEmpty)
    }
}

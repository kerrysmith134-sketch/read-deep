import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Analytics persistence")
struct AnalyticsPersistenceTests {
    @Test("props are whitelisted, truncated and size-capped")
    func sanitizer() {
        let sanitized = AnalyticsSanitizer.sanitize([
            "model": "deepseek-chat",
            "dialogue": "整段对话不该进来",
            "reason": String(repeating: "长", count: 100),
        ])
        #expect(sanitized["model"] == "deepseek-chat")
        #expect(sanitized["dialogue"] == nil)
        #expect(sanitized["reason"]?.count == AnalyticsSanitizer.maxValueLength)

        var huge: [String: String] = [:]
        for key in AnalyticsSanitizer.allowedPropKeys {
            huge[key] = String(repeating: "x", count: 64)
        }
        let capped = AnalyticsSanitizer.sanitize(huge)
        #expect(capped.count == AnalyticsSanitizer.allowedPropKeys.count)
        let bytes = (try? JSONSerialization.data(withJSONObject: capped))?.count ?? 0
        #expect(bytes <= AnalyticsSanitizer.maxPayloadBytes)
    }

    @Test("in-memory logging keeps sanitized events and prunes by time")
    func inMemory() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.appOpen, props: ["mode": "demo", "dialogue": "no"])
        await analytics.log(.turnSent, props: ["model": "m", "latency_bucket": "fast"])

        let records = await analytics.all()
        #expect(records.map(\.name) == [.appOpen, .turnSent])
        #expect(records[0].props == ["mode": "demo"])
        #expect(records[1].props["latency_bucket"] == "fast")

        let removed = await analytics.prune(olderThan: Date().addingTimeInterval(1))
        #expect(removed == 2)
        #expect(await analytics.all().isEmpty)
    }

    @Test("the store persists events across a reopen")
    func storePersists() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            await store.log(.appOpen, props: ["mode": "persistent"])
            await store.log(.cardConfirm, props: ["stage": "challenge", "dialogue": "no"])
        }

        try await withOnDiskStore(database) { store in
            let records = await store.all()
            #expect(records.map(\.name) == [.appOpen, .cardConfirm])
            #expect(records[0].props == ["mode": "persistent"])
            #expect(records[1].props == ["stage": "challenge"])
            #expect(records.allSatisfy { $0.schemaVersion == 1 })
        }
    }

    @Test("the store prunes events older than the cutoff")
    func storePrunes() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            await store.log(.appOpen, props: [:])
            let removed = await store.prune(olderThan: Date().addingTimeInterval(1))
            #expect(removed == 1)
            #expect(await store.all().isEmpty)
        }
    }

    @Test("delete-all erases every event")
    func eraseAll() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.appOpen, props: [:])
        await analytics.log(.turnSent, props: [:])
        #expect(await analytics.eraseAll() == 2)
        #expect(await analytics.all().isEmpty)
    }

    @Test("diagnostics export is valid, sorted JSON")
    func diagnostics() throws {
        let records = [
            AnalyticsRecord(
                name: .turnSent,
                props: ["model": "m"],
                createdAt: Date(timeIntervalSince1970: 2)
            ),
            AnalyticsRecord(
                name: .appOpen,
                props: [:],
                createdAt: Date(timeIntervalSince1970: 1)
            ),
        ]
        let data = try #require(AnalyticsDiagnostics.exportJSON(records))
        let object = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        #expect(object["schemaVersion"] as? Int == 1)
        let events = try #require(object["events"] as? [[String: Any]])
        #expect(events.count == 2)
        #expect(events[0]["name"] as? String == "app_open")
        #expect(events[1]["name"] as? String == "turn_sent")
        #expect(!(String(data: data, encoding: .utf8) ?? "").contains("dialogue"))
    }
}

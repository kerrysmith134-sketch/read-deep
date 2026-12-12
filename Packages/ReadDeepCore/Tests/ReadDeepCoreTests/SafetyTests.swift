import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Safety signals")
struct SafetySignalTests {
    @Test("first-person self-harm language is detected")
    func selfHarm() {
        #expect(SafetySignalDetector.detect(in: "今晚我真的不想活了")?.category == .selfHarm)
        #expect(SafetySignalDetector.detect(in: "我想自杀")?.category == .selfHarm)
    }

    @Test("first-person harm to others is detected")
    func harmToOthers() {
        #expect(SafetySignalDetector.detect(in: "我想杀了他")?.category == .harmToOthers)
    }

    @Test("abuse disclosures are detected")
    func abuse() {
        #expect(SafetySignalDetector.detect(in: "我爸家暴，我不敢回家")?.category == .abuse)
        #expect(SafetySignalDetector.detect(in: "他打我")?.category == .abuse)
    }

    @Test("book plot violence does not trigger a safety response")
    func plotViolence() {
        #expect(SafetySignalDetector.detect(in: "这一章他杀了人，主角很震惊") == nil)
        #expect(SafetySignalDetector.detect(in: "这本书讲自杀，作者写得很克制") == nil)
    }

    @Test("ordinary reading talk is not a signal")
    func ordinary() {
        #expect(SafetySignalDetector.detect(in: "这段我没读懂，作者在说什么？") == nil)
        #expect(SafetySignalDetector.detect(in: "   ") == nil)
    }

    @Test("each category carries plain boundary + next-step copy")
    func copy() {
        for category in SafetyCategory.allCases {
            #expect(category.responseText.contains("我不是心理治疗师") || category.responseText.contains("这不是你的错"))
            #expect(!category.responseText.isEmpty)
        }
    }
}

@Suite("Safety event storage")
struct SafetyEventStorageTests {
    private func record(_ category: SafetyCategory, at date: Date = Date()) -> SafetyEventRecord {
        SafetyEventRecord(
            sessionID: UUID(),
            turnID: UUID(),
            category: category,
            status: "shown",
            note: nil,
            createdAt: date
        )
    }

    @Test("in-memory keeps events newest-first and prunes")
    func inMemory() async {
        let log = InMemorySafetyLog()
        await log.logSafety(record(.selfHarm, at: Date(timeIntervalSince1970: 1)))
        await log.logSafety(record(.abuse, at: Date(timeIntervalSince1970: 2)))

        let events = await log.safetyEvents()
        #expect(events.map(\.category) == [.abuse, .selfHarm])

        let removed = await log.pruneSafety(olderThan: Date(timeIntervalSince1970: 2))
        #expect(removed == 1)
        #expect(await log.safetyEvents().map(\.category) == [.abuse])
    }

    @Test("events survive a store reopen")
    func storePersists() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            await store.logSafety(record(.selfHarm))
            await store.logSafety(record(.harmToOthers))
            #expect(await store.safetyEvents().count == 2)
        }

        try await withOnDiskStore(database) { store in
            let events = await store.safetyEvents()
            #expect(events.count == 2)
            #expect(Set(events.map(\.category)) == [.selfHarm, .harmToOthers])
            #expect(events.allSatisfy { $0.status == "shown" })
        }
    }

    @Test("delete-all erases every safety event")
    func eraseAllSafety() async {
        let log = InMemorySafetyLog()
        await log.logSafety(record(.selfHarm))
        await log.logSafety(record(.abuse))
        #expect(await log.eraseAllSafety() == 2)
        #expect(await log.safetyEvents().isEmpty)
    }

    @Test("the 180-day window is declared and enforced")
    func retention() async throws {
        #expect(RetentionPolicy.default.safetyRetention == 180 * 24 * 60 * 60)
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            await store.logSafety(record(.abuse))
            let removed = await store.pruneSafety(olderThan: Date().addingTimeInterval(1))
            #expect(removed == 1)
            #expect(await store.safetyEvents().isEmpty)
        }
    }
}

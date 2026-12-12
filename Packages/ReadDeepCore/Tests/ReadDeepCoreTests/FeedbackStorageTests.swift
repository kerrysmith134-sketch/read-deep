import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Feedback storage")
struct FeedbackStorageTests {
    private func record(_ signal: FeedbackSignal, at date: Date = Date()) -> FeedbackRecord {
        FeedbackRecord(
            sessionID: UUID(),
            turnID: UUID(),
            signal: signal,
            reasonTags: ["cold"],
            model: "stub-model",
            coachVersion: "coach-v1",
            moveID: "prac_problem",
            createdAt: date
        )
    }

    @Test("in-memory keeps newest first, deletes one, erases all")
    func inMemory() async {
        let log = InMemoryFeedbackLog()
        let first = record(.helped, at: Date(timeIntervalSince1970: 1))
        let second = record(.lecture, at: Date(timeIntervalSince1970: 2))
        await log.logFeedback(first)
        await log.logFeedback(second)

        let events = await log.feedbackEvents()
        #expect(events.map(\.signal) == [.lecture, .helped])
        #expect(events.first?.reasonTags == ["cold"])
        #expect(events.first?.coachVersion == "coach-v1")

        await log.deleteFeedback(id: second.id)
        #expect(await log.feedbackEvents().map(\.signal) == [.helped])

        #expect(await log.eraseAllFeedback() == 1)
        #expect(await log.feedbackEvents().isEmpty)
    }

    @Test("store persists feedback across a reopen")
    func storePersists() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            await store.logFeedback(record(.helped))
            await store.logFeedback(record(.missed))
            #expect(await store.feedbackEvents().count == 2)
        }

        try await withOnDiskStore(database) { store in
            let events = await store.feedbackEvents()
            #expect(events.count == 2)
            #expect(Set(events.map(\.signal)) == [.helped, .missed])
            #expect(events.first?.model == "stub-model")
            #expect(events.first?.moveID == "prac_problem")
        }
    }

    @Test("the store deletes one record and erases the rest")
    func storeDeletes() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            let first = record(.helped)
            let second = record(.missed)
            await store.logFeedback(first)
            await store.logFeedback(second)

            await store.deleteFeedback(id: second.id)
            #expect(await store.feedbackEvents().map(\.signal) == [.helped])
            #expect(await store.eraseAllFeedback() == 1)
            #expect(await store.feedbackEvents().isEmpty)
        }
    }
}

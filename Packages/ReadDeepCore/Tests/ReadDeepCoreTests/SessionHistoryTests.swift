import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Session history and single-session delete")
struct SessionHistoryTests {
    private let profile = ProfileContext(genre: .practical)

    @Test("allSessions returns newest first with a creation date")
    func newestFirst() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let first = try await store.createSession(bookID: UUID(), goal: "先", profile: profile)
        try await Task.sleep(for: .milliseconds(15))
        let second = try await store.createSession(bookID: UUID(), goal: "后", profile: profile)

        let sessions = try await store.allSessions()
        #expect(sessions.map(\.id) == [second.id, first.id])
        #expect(sessions.allSatisfy { $0.createdAt <= Date() })
    }

    @Test("deleting one session removes its turns and leaves the other session intact")
    func deleteOneSession() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let doomed = try await store.createSession(bookID: UUID(), goal: "删", profile: profile)
        let kept = try await store.createSession(bookID: UUID(), goal: "留", profile: profile)
        try await store.append(TurnSnapshot(role: .user, content: "只该删这里"), to: doomed.id)
        try await store.append(TurnSnapshot(role: .user, content: "留下来"), to: kept.id)

        try await store.deleteSession(id: doomed.id)

        #expect(try await store.session(id: doomed.id) == nil)
        #expect(try await store.turns(in: doomed.id).isEmpty)
        #expect(try await store.session(id: kept.id)?.goal == "留")
        #expect(try await store.turns(in: kept.id).map(\.content) == ["留下来"])
        #expect(try await store.allSessions().map(\.id) == [kept.id])
    }

    @Test("session timestamps and deletes survive a store reopen")
    func survivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let doomedID = try await withOnDiskStore(database) { store in
            let doomed = try await store.createSession(bookID: UUID(), goal: nil, profile: profile)
            let kept = try await store.createSession(bookID: UUID(), goal: "在", profile: profile)
            try await store.deleteSession(id: doomed.id)
            return kept.id
        }
        try await withOnDiskStore(database) { store in
            let sessions = try await store.allSessions()
            #expect(sessions.map(\.id) == [doomedID])
        }
    }

    @Test("in-memory repository follows the same history contract")
    func inMemoryHistory() async throws {
        let repo = InMemorySessionRepository()
        let first = try await repo.createSession(bookID: UUID(), goal: nil, profile: profile)
        try await Task.sleep(for: .milliseconds(15))
        let second = try await repo.createSession(bookID: UUID(), goal: "后", profile: profile)
        #expect(try await repo.allSessions().map(\.id) == [second.id, first.id])
        try await repo.deleteSession(id: first.id)
        #expect(try await repo.allSessions().map(\.id) == [second.id])
        #expect(try await repo.session(id: first.id) == nil)
    }
}

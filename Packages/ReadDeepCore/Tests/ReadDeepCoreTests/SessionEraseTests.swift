import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// "Delete all data" must delete the reader's transcripts too (QA P2-3).
// =============================================================================

@Suite("Session erase")
struct SessionEraseTests {
    private func makeSession(_ sessions: some SessionRepository, bookID: UUID) async throws -> UUID {
        let session = try await sessions.createSession(
            bookID: bookID,
            goal: "目标",
            profile: ProfileContext(genre: .practical)
        )
        try await sessions.append(TurnSnapshot(role: .user, content: "原话"), to: session.id)
        try await sessions.append(TurnSnapshot(role: .assistant, content: "追问"), to: session.id)
        return session.id
    }

    @Test("in-memory eraseAll removes sessions and their turns")
    func inMemoryEraseAll() async throws {
        let sessions = InMemorySessionRepository()
        let bookID = UUID()
        let first = try await makeSession(sessions, bookID: bookID)
        _ = try await makeSession(sessions, bookID: bookID)
        let before = try await sessions.turns(in: first)
        #expect(before.count == 2)

        try await sessions.eraseAllSessions()

        let erased = try await sessions.session(id: first)
        let erasedTurns = try await sessions.turns(in: first)
        #expect(erased == nil)
        #expect(erasedTurns.isEmpty)
    }

    @Test("store eraseAll removes sessions, turns and survives a reopen")
    func storeEraseAll() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let book = BookSnapshot(title: "乡土中国", genre: .practical)

        let sessionID = try await withOnDiskStore(database) { store -> UUID in
            let entry = try await store.add(book)
            let session = try await store.createSession(
                bookID: book.id,
                goal: "目标",
                profile: ProfileContext(genre: .practical)
            )
            try await store.append(TurnSnapshot(role: .user, content: "原话"), to: session.id)
            try await store.append(TurnSnapshot(role: .assistant, content: "追问"), to: session.id)
            let before = try await store.turns(in: session.id)
            #expect(before.count == 2)

            try await store.eraseAllSessions()

            let erased = try await store.session(id: session.id)
            let erasedTurns = try await store.turns(in: session.id)
            #expect(erased == nil)
            #expect(erasedTurns.isEmpty)
            // Erasing sessions must not touch the shelf.
            let remaining = try await store.entries()
            #expect(remaining.map(\.id) == [entry.id])
            return session.id
        }

        try await withOnDiskStore(database) { store in
            let erased = try await store.session(id: sessionID)
            let erasedTurns = try await store.turns(in: sessionID)
            #expect(erased == nil)
            #expect(erasedTurns.isEmpty)
        }
    }
}

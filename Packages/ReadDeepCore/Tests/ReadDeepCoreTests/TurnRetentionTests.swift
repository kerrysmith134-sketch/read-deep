import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// Retention (PRD v0.5.3 §5.4): turns expire after 90 days, locally and hard.
// =============================================================================

@Suite("Turn retention")
struct TurnRetentionTests {
    private let policy = RetentionPolicy.default

    @Test("the default window is 90 days")
    func defaultWindow() {
        #expect(policy.turnRetention == 90 * 24 * 60 * 60)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(policy.turnCutoff(now: now) == now.addingTimeInterval(-90 * 24 * 60 * 60))
    }

    @Test("in-memory pruning removes only expired turns and updates counts")
    func inMemoryPrune() async throws {
        let sessions = InMemorySessionRepository()
        let now = Date()
        let cutoff = policy.turnCutoff(now: now)
        let session = try await sessions.createSession(
            bookID: UUID(),
            goal: nil,
            profile: ProfileContext(genre: .practical)
        )
        try await sessions.append(
            TurnSnapshot(role: .user, content: "过期", createdAt: now.addingTimeInterval(-91 * 86_400)),
            to: session.id
        )
        try await sessions.append(
            TurnSnapshot(role: .user, content: "保留", createdAt: now.addingTimeInterval(-89 * 86_400)),
            to: session.id
        )
        try await sessions.append(
            TurnSnapshot(role: .assistant, content: "刚过线", createdAt: cutoff.addingTimeInterval(1)),
            to: session.id
        )

        let removed = try await sessions.pruneTurns(olderThan: cutoff)
        #expect(removed == 1)

        let remaining = try await sessions.turns(in: session.id)
        #expect(remaining.map(\.content) == ["保留", "刚过线"])
        #expect(try await sessions.session(id: session.id)?.turnCount == 2)

        let again = try await sessions.pruneTurns(olderThan: cutoff)
        #expect(again == 0)
    }

    @Test("pruning keeps the session itself")
    func sessionSurvives() async throws {
        let sessions = InMemorySessionRepository()
        let now = Date()
        let session = try await sessions.createSession(
            bookID: UUID(),
            goal: "目标还在",
            profile: ProfileContext(genre: .practical)
        )
        try await sessions.append(
            TurnSnapshot(role: .user, content: "三个月前", createdAt: now.addingTimeInterval(-100 * 86_400)),
            to: session.id
        )

        _ = try await sessions.pruneTurns(olderThan: policy.turnCutoff(now: now))
        let stored = try #require(try await sessions.session(id: session.id))
        #expect(stored.goal == "目标还在")
        #expect(try await sessions.turns(in: session.id).isEmpty)
    }

    @Test("the store prunes on disk and survives a reopen")
    func storePrune() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date()
        let cutoff = policy.turnCutoff(now: now)

        let sessionID = try await withOnDiskStore(database) { store -> UUID in
            let session = try await store.createSession(
                bookID: UUID(),
                goal: nil,
                profile: ProfileContext(genre: .practical)
            )
            try await store.append(
                TurnSnapshot(role: .user, content: "过期", createdAt: now.addingTimeInterval(-91 * 86_400)),
                to: session.id
            )
            try await store.append(
                TurnSnapshot(role: .assistant, content: "保留", createdAt: now.addingTimeInterval(-1 * 86_400)),
                to: session.id
            )

            let removed = try await store.pruneTurns(olderThan: cutoff)
            #expect(removed == 1)
            let kept = try await store.turns(in: session.id)
            #expect(kept.map(\.content) == ["保留"])
            return session.id
        }

        try await withOnDiskStore(database) { store in
            let kept = try await store.turns(in: sessionID)
            #expect(kept.map(\.content) == ["保留"])
            let removed = try await store.pruneTurns(olderThan: cutoff)
            #expect(removed == 0)
        }
    }
}

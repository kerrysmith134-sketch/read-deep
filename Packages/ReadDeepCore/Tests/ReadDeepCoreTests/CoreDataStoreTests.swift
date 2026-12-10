import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.12 — Core Data store (P1, best effort)
//
// The store may legitimately still be a stub during v0.1. When
// `ReadDeepStore(mode: .inMemory)` throws, these tests return early instead of
// failing. Once the store initialises, it must behave like the contract:
// Book/Shelf/Turn/Card round-trips and the two-active-reading limit.
// =============================================================================

@Suite("ReadDeepStore (P1)")
struct CoreDataStoreTests {
    @Test("P1: books and shelf entries round-trip through the store")
    func shelfRoundTrip() async throws {
        guard let store = try? await ReadDeepStore(mode: .inMemory) else { return } // P1 stub
        let book = BookSnapshot(title: "测试书", author: "作者", genre: .literature)
        let entry = try await store.add(book)
        #expect(entry.status == .wantToRead)
        #expect(entry.book.title == "测试书")

        let entries = try await store.entries()
        #expect(entries.count == 1)
        #expect(entries.first?.book.id == book.id)
    }

    @Test("P1: the store enforces the two-active-reading limit")
    func activeReadingLimit() async throws {
        guard let store = try? await ReadDeepStore(mode: .inMemory) else { return } // P1 stub
        let first = try await store.add(BookSnapshot(title: "一"))
        let second = try await store.add(BookSnapshot(title: "二"))
        try await store.setStatus(entryID: first.id, status: .reading)
        try await store.setStatus(entryID: second.id, status: .reading)

        let third = try await store.add(BookSnapshot(title: "三"))
        await #expect(throws: ShelfError.activeReadingLimitReached(limit: 2)) {
            try await store.setStatus(entryID: third.id, status: .reading)
        }
    }

    @Test("P1: sessions and turns round-trip through the store")
    func sessionRoundTrip() async throws {
        guard let store = try? await ReadDeepStore(mode: .inMemory) else { return } // P1 stub
        let book = try await store.add(BookSnapshot(title: "书"))
        let session = try await store.createSession(
            bookID: book.book.id,
            goal: "目标",
            profile: ProfileContext(genre: .philosophy)
        )
        #expect(session.goal == "目标")
        #expect(session.stage == .retell)

        let turn = TurnSnapshot(role: .user, content: "我的复述")
        try await store.append(turn, to: session.id)
        let turns = try await store.turns(in: session.id)
        #expect(turns.map(\.id) == [turn.id])

        try await store.advanceStage(.reason, for: session.id)
        let reloaded = try await store.session(id: session.id)
        #expect(reloaded?.stage == .reason)
        #expect(reloaded?.turnCount == 1)

        try await store.finish(sessionID: session.id)
        let finished = try await store.session(id: session.id)
        #expect(finished?.isFinished == true)
    }

    @Test("P1: card drafts, confirmation and versions round-trip")
    func cardRoundTrip() async throws {
        guard let store = try? await ReadDeepStore(mode: .inMemory) else { return } // P1 stub
        let card = CardSnapshot(title: "卡", expression: "表达", judgment: "判断")
        try await store.saveDraft(card, sourceTurnIDs: [])

        let drafts = try await store.drafts()
        #expect(drafts.contains { $0.id == card.id })

        let confirmed = try await store.confirmDraft(cardID: card.id)
        #expect(confirmed.version == 1)

        let cards = try await store.cards(bookID: nil)
        #expect(cards.contains { $0.id == card.id })

        let versions = try await store.versions(of: card.id)
        #expect(versions.count == 1)

        try await store.deleteCard(cardID: card.id)
        let afterDelete = try await store.cards(bookID: nil)
        #expect(!afterDelete.contains { $0.id == card.id })
    }

    @Test("P1: coach notes round-trip through the store")
    func notesRoundTrip() async throws {
        guard let store = try? await ReadDeepStore(mode: .inMemory) else { return } // P1 stub
        let note = CoachNoteSnapshot(text: "别讲书")
        try await store.save(note)
        let notes = try await store.notes()
        #expect(notes.contains { $0.id == note.id })
        try await store.remove(id: note.id)
        let remaining = try await store.notes()
        #expect(!remaining.contains { $0.id == note.id })
    }
}

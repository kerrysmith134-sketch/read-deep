import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// Persistence polish (v0.3.1)
//
// Closes the two writers the app was missing (`setProgress`, `setGoal`) and the
// guard that keeps a confirmed card attached to its book across edits.
// =============================================================================

@Suite("Shelf progress writer")
struct ShelfProgressWriterTests {
    private func makeShelf() -> InMemoryShelfRepository {
        InMemoryShelfRepository()
    }

    @Test("setProgress persists the chapter")
    func setProgressPersists() async throws {
        let shelf = makeShelf()
        let entry = try await shelf.add(BookSnapshot(title: "乡土中国", genre: .practical))
        try await shelf.setProgress(entryID: entry.id, chapter: 4)
        let stored = try #require(try await shelf.entries().first)
        #expect(stored.progressChapter == 4)
    }

    @Test("negative chapters clamp to zero")
    func negativeClamps() async throws {
        let shelf = makeShelf()
        let entry = try await shelf.add(BookSnapshot(title: "书", genre: .practical))
        try await shelf.setProgress(entryID: entry.id, chapter: 3)
        try await shelf.setProgress(entryID: entry.id, chapter: -9)
        let stored = try #require(try await shelf.entries().first)
        #expect(stored.progressChapter == 0)
    }

    @Test("unknown entries throw entryNotFound")
    func unknownEntryThrows() async {
        let shelf = makeShelf()
        let missing = UUID()
        await #expect(throws: ShelfError.entryNotFound(missing)) {
            try await shelf.setProgress(entryID: missing, chapter: 1)
        }
    }

    @Test("the chapter survives a store reopen")
    func storeProgressSurvivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let book = BookSnapshot(title: "置身事内", genre: .practical)

        let entryID = try await withOnDiskStore(database) { store -> UUID in
            let entry = try await store.add(book)
            try await store.setStatus(entryID: entry.id, status: .reading)
            try await store.setProgress(entryID: entry.id, chapter: 3)
            return entry.id
        }

        try await withOnDiskStore(database) { store in
            let entries = try await store.entries()
            let entry = try #require(entries.first { $0.id == entryID })
            #expect(entry.progressChapter == 3)
            #expect(entry.status == .reading)
        }
    }
}

@Suite("Session goal writer")
struct SessionGoalWriterTests {
    @Test("setGoal updates and clears an in-memory session")
    func inMemoryGoal() async throws {
        let sessions = InMemorySessionRepository()
        let session = try await sessions.createSession(
            bookID: UUID(),
            goal: "原来的目标",
            profile: ProfileContext(genre: .literature)
        )
        try await sessions.setGoal("换成这个", for: session.id)
        #expect(try await sessions.session(id: session.id)?.goal == "换成这个")

        try await sessions.setGoal("   ", for: session.id)
        #expect(try await sessions.session(id: session.id)?.goal == nil)
    }

    @Test("setGoal on an unknown session is a no-op")
    func unknownSessionNoOp() async throws {
        let sessions = InMemorySessionRepository()
        try await sessions.setGoal("x", for: UUID())
    }

    @Test("the goal survives a store reopen")
    func storeGoalSurvivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let book = BookSnapshot(title: "书", genre: .philosophy)

        let sessionID = try await withOnDiskStore(database) { store -> UUID in
            let session = try await store.createSession(
                bookID: book.id,
                goal: "一开始的目标",
                profile: ProfileContext(genre: .philosophy)
            )
            try await store.setGoal("中途改的目标", for: session.id)
            return session.id
        }

        try await withOnDiskStore(database) { store in
            let session = try #require(try await store.session(id: sessionID))
            #expect(session.goal == "中途改的目标")
        }
    }
}

@Suite("Card book immutability")
struct CardBookImmutabilityTests {
    private func makeConfirmedCard(bookID: UUID) -> CardSnapshot {
        CardSnapshot(
            title: "标题",
            expression: "我的表达",
            judgment: "我的判断",
            bookID: bookID
        )
    }

    @Test("in-memory edit cannot move a card to another book")
    func inMemoryRejectsBookMove() async throws {
        let cards = InMemoryCardRepository()
        let originalBook = UUID()
        let card = makeConfirmedCard(bookID: originalBook)
        try await cards.saveDraft(card, sourceTurnIDs: [])
        _ = try await cards.confirmDraft(cardID: card.id)

        var moved = card
        moved.bookID = UUID()
        let other = UUID()
        moved.id = other
        await #expect(throws: CoreError.invalidContext("a card cannot move to another book")) {
            _ = try await cards.editCard(cardID: card.id, with: moved, deviceID: "test")
        }
    }

    @Test("an edit that omits the book keeps the original association")
    func editInheritsBook() async throws {
        let cards = InMemoryCardRepository()
        let book = UUID()
        let card = makeConfirmedCard(bookID: book)
        try await cards.saveDraft(card, sourceTurnIDs: [])
        _ = try await cards.confirmDraft(cardID: card.id)

        var edit = card
        edit.bookID = nil
        edit.judgment = "改过的判断"
        let updated = try await cards.editCard(cardID: card.id, with: edit, deviceID: "test")
        #expect(updated.bookID == book)
        #expect(updated.judgment == "改过的判断")
        #expect(updated.version == 2)
    }

    @Test("store edit rejects moving a confirmed card to another book")
    func storeRejectsBookMove() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let book = UUID()
        let card = makeConfirmedCard(bookID: book)
        try await store.saveDraft(card, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: card.id)

        var moved = card
        moved.bookID = UUID()
        await #expect(throws: CoreError.invalidContext("a card cannot move to another book")) {
            _ = try await store.editCard(cardID: card.id, with: moved, deviceID: "test")
        }
    }
}

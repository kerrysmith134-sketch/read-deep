import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// "Delete all data" must hard-delete card text, not soft-delete it (QA P2-3).
// =============================================================================

@Suite("Card erase")
struct CardEraseTests {
    private func seedCards(_ cards: some CardRepository) async throws -> (confirmed: UUID, draft: UUID) {
        let book = UUID()
        let confirmed = CardSnapshot(
            title: "标题",
            expression: "原话",
            judgment: "判断",
            bookID: book
        )
        try await cards.saveDraft(confirmed, sourceTurnIDs: [])
        _ = try await cards.confirmDraft(cardID: confirmed.id)
        var edited = confirmed
        edited.judgment = "改过的判断"
        _ = try await cards.editCard(cardID: confirmed.id, with: edited, deviceID: "test")

        let draft = CardSnapshot(title: "草稿", expression: "草稿原话", bookID: book)
        try await cards.saveDraft(draft, sourceTurnIDs: [])
        return (confirmed.id, draft.id)
    }

    @Test("in-memory eraseAllCards removes confirmed cards, drafts and versions")
    func inMemoryEraseCards() async throws {
        let cards = InMemoryCardRepository()
        let ids = try await seedCards(cards)
        let versions = try await cards.versions(of: ids.confirmed)
        #expect(versions.count == 2)

        try await cards.eraseAllCards()

        let remaining = try await cards.cards(bookID: nil)
        let drafts = try await cards.drafts()
        let versionsAfter = try await cards.versions(of: ids.confirmed)
        #expect(remaining.isEmpty)
        #expect(drafts.isEmpty)
        #expect(versionsAfter.isEmpty)
    }

    @Test("store eraseAllCards hard-deletes rows and survives a reopen")
    func storeEraseCards() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let shelfBook = BookSnapshot(title: "书", genre: .practical)

        let cardID = try await withOnDiskStore(database) { store -> UUID in
            let entry = try await store.add(shelfBook)
            let ids = try await seedCards(store)
            let before = try await store.cards(bookID: nil)
            #expect(before.count == 1)
            let versions = try await store.versions(of: ids.confirmed)
            #expect(versions.count == 2)

            try await store.eraseAllCards()

            #expect(try await store.cards(bookID: nil).isEmpty)
            #expect(try await store.drafts().isEmpty)
            #expect(try await store.versions(of: ids.confirmed).isEmpty)
            // Erasing cards must not touch the shelf.
            let entries = try await store.entries()
            #expect(entries.map(\.id) == [entry.id])
            return ids.confirmed
        }

        try await withOnDiskStore(database) { store in
            let remaining = try await store.cards(bookID: nil)
            let drafts = try await store.drafts()
            let versions = try await store.versions(of: cardID)
            #expect(remaining.isEmpty)
            #expect(drafts.isEmpty)
            #expect(versions.isEmpty)
        }
    }
}

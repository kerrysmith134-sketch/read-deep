import Foundation
import Testing

@testable import ReadDeepCore

/// Cards are ordered by creation time, so two saves need distinct timestamps.
private func settle() async throws {
    try await Task.sleep(nanoseconds: 2_000_000)
}

@Suite("Backend/ReadDeepStore book association")
struct ReadDeepStoreBookAssociationTests {
    private func memoryStore() async throws -> ReadDeepStore {
        try await ReadDeepStore(mode: .inMemory)
    }

    @Test("a draft keeps its book and is invisible to cards() until confirmed")
    func draftKeepsBook() async throws {
        let store = try await memoryStore()
        let card = CardBookFixtures.card("样本有问题", bookID: CardBookFixtures.firstBookID)

        try await store.saveDraft(card, sourceTurnIDs: [UUID()])

        let drafts = try await store.drafts()
        #expect(drafts.map(\.id) == [card.id])
        #expect(drafts.first?.bookID == CardBookFixtures.firstBookID)
        #expect(try await store.cards(bookID: nil).isEmpty)
        #expect(try await store.cards(bookID: CardBookFixtures.firstBookID).isEmpty)
    }

    @Test("confirmation keeps the book and books filter confirmed cards")
    func confirmAndFilter() async throws {
        let store = try await memoryStore()
        let older = CardBookFixtures.card("旧卡", bookID: CardBookFixtures.firstBookID)
        try await store.saveDraft(older, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: older.id)
        try await settle()

        let newer = CardBookFixtures.card("新卡", bookID: CardBookFixtures.firstBookID)
        let other = CardBookFixtures.card("别的书", bookID: CardBookFixtures.secondBookID)
        try await store.saveDraft(newer, sourceTurnIDs: [])
        try await settle()
        try await store.saveDraft(other, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: newer.id)
        _ = try await store.confirmDraft(cardID: other.id)

        let all = try await store.cards(bookID: nil)
        #expect(Set(all.map(\.id)) == Set([older.id, newer.id, other.id]))
        #expect(all.allSatisfy { $0.bookID != nil })

        let firstBook = try await store.cards(bookID: CardBookFixtures.firstBookID)
        #expect(firstBook.map(\.id) == [newer.id, older.id], "newest first")
        #expect(firstBook.allSatisfy { $0.bookID == CardBookFixtures.firstBookID })

        #expect(try await store.cards(bookID: CardBookFixtures.secondBookID).map(\.id) == [other.id])
        #expect(try await store.cards(bookID: CardBookFixtures.absentBookID).isEmpty)
    }

    @Test("re-saving a draft without a book does not erase the association")
    func draftResaveKeepsBook() async throws {
        let store = try await memoryStore()
        var card = CardBookFixtures.card("草稿", bookID: CardBookFixtures.firstBookID)
        try await store.saveDraft(card, sourceTurnIDs: [])

        card.judgment = "改过的判断"
        card.bookID = nil
        try await store.saveDraft(card, sourceTurnIDs: [UUID()])

        #expect(try await store.drafts().first?.bookID == CardBookFixtures.firstBookID)
        let confirmed = try await store.confirmDraft(cardID: card.id)
        #expect(confirmed.bookID == CardBookFixtures.firstBookID)
        #expect(confirmed.judgment == "改过的判断")
        #expect(try await store.cards(bookID: CardBookFixtures.firstBookID).map(\.id) == [card.id])
    }

    @Test("editing keeps the book on the card and on every version snapshot")
    func editKeepsBook() async throws {
        let store = try await memoryStore()
        let card = CardBookFixtures.card("叙述者不可靠", bookID: CardBookFixtures.firstBookID)
        try await store.saveDraft(card, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: card.id)

        var edited = card
        edited.judgment = "他故意隐瞒"
        let updated = try await store.editCard(cardID: card.id, with: edited, deviceID: "phone")
        #expect(updated.version == 2)
        #expect(updated.bookID == CardBookFixtures.firstBookID)

        // An editor that only carries the five fields (bookID nil) must not orphan the card.
        var fieldsOnly = updated
        fieldsOnly.bookID = nil
        fieldsOnly.judgment = "再改一次"
        let third = try await store.editCard(cardID: card.id, with: fieldsOnly, deviceID: "phone")
        #expect(third.bookID == CardBookFixtures.firstBookID)
        #expect(third.version == 3)

        let versions = try await store.versions(of: card.id)
        #expect(versions.count == 3)
        #expect(versions.allSatisfy { $0.snapshot.bookID == CardBookFixtures.firstBookID })
        #expect(try await store.cards(bookID: CardBookFixtures.firstBookID).first?.judgment == "再改一次")
    }

    @Test("legacy cards without a book stay out of book filters")
    func legacyCardWithoutBook() async throws {
        let store = try await memoryStore()
        let legacy = CardBookFixtures.card("历史卡", bookID: nil)
        try await store.saveDraft(legacy, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: legacy.id)

        let all = try await store.cards(bookID: nil)
        #expect(all.map(\.id) == [legacy.id])
        #expect(all.first?.bookID == nil)
        #expect(try await store.cards(bookID: CardBookFixtures.firstBookID).isEmpty)
    }

    @Test("a deleted card leaves every book filter")
    func deleteRemovesFromFilters() async throws {
        let store = try await memoryStore()
        let card = CardBookFixtures.card("待删卡", bookID: CardBookFixtures.firstBookID)
        try await store.saveDraft(card, sourceTurnIDs: [])
        _ = try await store.confirmDraft(cardID: card.id)
        try await store.deleteCard(cardID: card.id)

        #expect(try await store.cards(bookID: CardBookFixtures.firstBookID).isEmpty)
        #expect(try await store.cards(bookID: nil).isEmpty)
    }

    @Test("an on-disk store keeps the book, the version and the snapshots after reopen")
    func onDiskReopen() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("readdeep-book-\(UUID().uuidString).sqlite")
        defer {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }

        let card = CardBookFixtures.card("on disk 卡", bookID: CardBookFixtures.firstBookID)
        do {
            let store = try await ReadDeepStore(mode: .onDisk(url: url))
            try await store.saveDraft(card, sourceTurnIDs: [])
            _ = try await store.confirmDraft(cardID: card.id)
            var edited = card
            edited.judgment = "落盘后的判断"
            _ = try await store.editCard(cardID: card.id, with: edited, deviceID: "phone")
        }
        #expect(FileManager.default.fileExists(atPath: url.path))

        let reopened = try await ReadDeepStore(mode: .onDisk(url: url))
        let all = try await reopened.cards(bookID: nil)
        #expect(all.map(\.id) == [card.id])
        #expect(all.first?.bookID == CardBookFixtures.firstBookID)
        #expect(all.first?.version == 2)
        #expect(try await reopened.cards(bookID: CardBookFixtures.firstBookID).map(\.id) == [card.id])
        #expect(try await reopened.cards(bookID: CardBookFixtures.secondBookID).isEmpty)
        #expect(try await reopened.drafts().isEmpty)

        let versions = try await reopened.versions(of: card.id)
        #expect(versions.count == 2)
        #expect(versions.allSatisfy { $0.snapshot.bookID == CardBookFixtures.firstBookID })
        #expect(versions.map(\.snapshot.judgment) == ["判断", "落盘后的判断"])
    }
}

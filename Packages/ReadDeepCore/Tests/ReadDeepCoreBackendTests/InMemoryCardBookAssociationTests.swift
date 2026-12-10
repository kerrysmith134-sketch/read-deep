import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/InMemoryCardRepository book association")
struct InMemoryCardRepositoryBookAssociationTests {
    @Test("a draft keeps its book and is invisible to cards() until confirmed")
    func draftKeepsBook() async throws {
        let repo = InMemoryCardRepository()
        let card = CardBookFixtures.card("样本有问题", bookID: CardBookFixtures.firstBookID)

        try await repo.saveDraft(card, sourceTurnIDs: [])

        #expect(try await repo.drafts().map(\.bookID) == [CardBookFixtures.firstBookID])
        #expect(try await repo.cards(bookID: nil).isEmpty)
        let confirmed = try await repo.confirmDraft(cardID: card.id)
        #expect(confirmed.bookID == CardBookFixtures.firstBookID)
        #expect(try await repo.cards(bookID: CardBookFixtures.firstBookID).map(\.id) == [card.id])
    }

    @Test("cards filter by book and stay newest first")
    func filter() async throws {
        let repo = InMemoryCardRepository()
        let older = CardBookFixtures.card("旧卡", bookID: CardBookFixtures.firstBookID)
        let newer = CardBookFixtures.card("新卡", bookID: CardBookFixtures.firstBookID)
        let other = CardBookFixtures.card("别的书", bookID: CardBookFixtures.secondBookID)
        for card in [older, newer, other] {
            try await repo.saveDraft(card, sourceTurnIDs: [])
            _ = try await repo.confirmDraft(cardID: card.id)
        }

        #expect(try await repo.cards(bookID: nil).map(\.id) == [other.id, newer.id, older.id])
        #expect(try await repo.cards(bookID: CardBookFixtures.firstBookID).map(\.id) == [newer.id, older.id])
        #expect(try await repo.cards(bookID: CardBookFixtures.secondBookID).map(\.id) == [other.id])
        #expect(try await repo.cards(bookID: CardBookFixtures.absentBookID).isEmpty)
    }

    @Test("re-saving a draft without a book does not erase the association")
    func draftResaveKeepsBook() async throws {
        let repo = InMemoryCardRepository()
        var card = CardBookFixtures.card("草稿", bookID: CardBookFixtures.firstBookID)
        try await repo.saveDraft(card, sourceTurnIDs: [])

        card.bookID = nil
        card.judgment = "改过的判断"
        try await repo.saveDraft(card, sourceTurnIDs: [])

        #expect(try await repo.drafts().first?.bookID == CardBookFixtures.firstBookID)
        let confirmed = try await repo.confirmDraft(cardID: card.id)
        #expect(confirmed.bookID == CardBookFixtures.firstBookID)
    }

    @Test("editing keeps the book on the card and on every version snapshot")
    func editKeepsBook() async throws {
        let repo = InMemoryCardRepository()
        let card = CardBookFixtures.card("叙述者不可靠", bookID: CardBookFixtures.firstBookID)
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)

        var edited = card
        edited.judgment = "他故意隐瞒"
        let updated = try await repo.editCard(cardID: card.id, with: edited, deviceID: "phone")
        #expect(updated.bookID == CardBookFixtures.firstBookID)

        var fieldsOnly = updated
        fieldsOnly.bookID = nil
        let third = try await repo.editCard(cardID: card.id, with: fieldsOnly, deviceID: "phone")
        #expect(third.bookID == CardBookFixtures.firstBookID)
        #expect(third.version == 3)

        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 3)
        #expect(versions.allSatisfy { $0.snapshot.bookID == CardBookFixtures.firstBookID })
    }

    @Test("legacy cards without a book stay out of book filters")
    func legacyCardWithoutBook() async throws {
        let repo = InMemoryCardRepository()
        let legacy = CardBookFixtures.card("历史卡", bookID: nil)
        try await repo.saveDraft(legacy, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: legacy.id)

        #expect(try await repo.cards(bookID: nil).map(\.id) == [legacy.id])
        #expect(try await repo.cards(bookID: CardBookFixtures.firstBookID).isEmpty)
    }

    @Test("a deleted card leaves every book filter")
    func deleteRemovesFromFilters() async throws {
        let repo = InMemoryCardRepository()
        let card = CardBookFixtures.card("待删卡", bookID: CardBookFixtures.firstBookID)
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        try await repo.deleteCard(cardID: card.id)

        #expect(try await repo.cards(bookID: CardBookFixtures.firstBookID).isEmpty)
        #expect(try await repo.cards(bookID: nil).isEmpty)
    }
}

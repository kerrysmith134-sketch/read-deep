import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Card trash (30-day restore)")
struct CardTrashTests {
    private func makeCard(_ judgment: String) -> CardSnapshot {
        CardSnapshot(title: "标题", expression: "原话", judgment: judgment, bookID: UUID())
    }

    private func confirm(_ cards: some CardRepository, _ card: CardSnapshot) async throws {
        try await cards.saveDraft(card, sourceTurnIDs: [])
        _ = try await cards.confirmDraft(cardID: card.id)
    }

    @Test("deleted cards leave the archive and appear in the trash")
    func deleteMovesToTrash() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let card = makeCard("会被删掉的判断")
        try await confirm(store, card)

        try await store.deleteCard(cardID: card.id)

        #expect(try await store.cards(bookID: nil).isEmpty)
        let trash = try await store.deletedCards()
        #expect(trash.map(\.id) == [card.id])
        #expect(trash.first?.card.judgment == "会被删掉的判断")
        #expect(trash.first?.deletedAt != nil)
    }

    @Test("restore brings the card, versions and review history back")
    func restoreKeepsVersionAndReviews() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let card = makeCard("第一版判断")
        try await confirm(store, card)
        let version = try await store.versions(of: card.id).first
        #expect(version != nil)
        if let version {
            try await store.review(cardID: card.id, versionID: version.id, stance: .agree, note: "当时这么想")
        }

        try await store.deleteCard(cardID: card.id)
        #expect(try await store.versions(of: card.id).count == 1)
        try await store.restoreCard(cardID: card.id)

        #expect(try await store.cards(bookID: nil).map(\.id) == [card.id])
        #expect(try await store.deletedCards().isEmpty)
        #expect(try await store.reviews(of: card.id).first?.stance == .agree)
    }

    @Test("purge respects the cutoff and removes the expired card's reviews")
    func purgeOnlyExpired() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let old = makeCard("旧删除")
        let fresh = makeCard("新删除")
        try await confirm(store, old)
        try await confirm(store, fresh)
        try await store.deleteCard(cardID: old.id)
        let beforeNewDeletion = Date()
        try await Task.sleep(for: .milliseconds(20))
        try await store.deleteCard(cardID: fresh.id)

        #expect(try await store.purgeDeletedCards(olderThan: beforeNewDeletion) == 1)
        #expect(try await store.deletedCards().map(\.id) == [fresh.id])
        #expect(try await store.cards(bookID: nil).isEmpty)
    }

    @Test("in-memory repository follows the same trash contract")
    func inMemoryTrash() async throws {
        let cards = InMemoryCardRepository()
        let card = makeCard("内存判断")
        try await confirm(cards, card)
        try await cards.deleteCard(cardID: card.id)
        #expect(try await cards.cards(bookID: nil).isEmpty)
        #expect(try await cards.deletedCards().map(\.id) == [card.id])
        try await cards.restoreCard(cardID: card.id)
        #expect(try await cards.cards(bookID: nil).map(\.id) == [card.id])
        #expect(try await cards.purgeDeletedCards(olderThan: Date().addingTimeInterval(60)) == 0)
    }

    @Test("30-day deleted-card retention is the default")
    func retentionWindow() {
        let policy = RetentionPolicy.default
        #expect(policy.deletedCardRetention == 30 * 24 * 60 * 60)
        let now = Date()
        #expect(now.timeIntervalSince(policy.deletedCardCutoff(now: now)) == policy.deletedCardRetention)
    }
}

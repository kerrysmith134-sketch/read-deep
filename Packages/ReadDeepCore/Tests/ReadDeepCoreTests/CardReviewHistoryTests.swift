import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// Review history read path (P1 weekly review depends on it).
// =============================================================================

@Suite("Card review history")
struct CardReviewHistoryTests {
    private func makeCard(bookID: UUID = UUID()) -> CardSnapshot {
        CardSnapshot(title: "标题", expression: "原话", judgment: "判断", bookID: bookID)
    }

    private func confirm(_ cards: some CardRepository, _ card: CardSnapshot) async throws {
        try await cards.saveDraft(card, sourceTurnIDs: [])
        _ = try await cards.confirmDraft(cardID: card.id)
    }

    @Test("in-memory reviews come back newest first with version and note")
    func inMemoryHistory() async throws {
        let cards = InMemoryCardRepository()
        let card = makeCard()
        try await confirm(cards, card)
        try await cards.review(cardID: card.id, versionID: card.id, stance: .agree, note: nil)
        try await Task.sleep(for: .milliseconds(10))
        try await cards.review(cardID: card.id, versionID: card.id, stance: .changed, note: "证据变了")

        let history = try await cards.reviews(of: card.id)
        #expect(history.count == 2)
        #expect(history[0].stance == .changed)
        #expect(history[0].note == "证据变了")
        #expect(history[1].stance == .agree)
        #expect(history.allSatisfy { $0.cardID == card.id })
        #expect(history.allSatisfy { $0.versionID == card.id })
    }

    @Test("reviews survive a store reopen")
    func storeHistorySurvivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let card = makeCard()

        try await withOnDiskStore(database) { store in
            try await confirm(store, card)
            try await store.review(cardID: card.id, versionID: card.id, stance: .unclear, note: "还没想明白")
            let history = try await store.reviews(of: card.id)
            #expect(history.map(\.stance) == [.unclear])
        }

        try await withOnDiskStore(database) { store in
            let history = try await store.reviews(of: card.id)
            #expect(history.map(\.stance) == [.unclear])
            #expect(history.first?.note == "还没想明白")
        }
    }

    @Test("a review-free card has an empty history")
    func noReviews() async throws {
        let cards = InMemoryCardRepository()
        let card = makeCard()
        try await confirm(cards, card)
        #expect(try await cards.reviews(of: card.id).isEmpty)
    }

    @Test("the weekly review can read the stored stance")
    func weeklyUsesStoredStance() async throws {
        let cards = InMemoryCardRepository()
        let card = makeCard()
        try await confirm(cards, card)
        try await cards.review(cardID: card.id, versionID: card.id, stance: .changed, note: nil)

        let latest = try #require(try await cards.reviews(of: card.id).first)
        let now = Date()
        let document = WeeklyReviewBuilder().build(
            cards: [
                WeeklyCard(card: card, bookTitle: "乡土中国", confirmedAt: now, stance: latest.stance)
            ],
            periodStart: now.addingTimeInterval(-7 * 86_400),
            periodEnd: now.addingTimeInterval(60),
            periodLabel: "本周"
        )
        #expect(document.changedCount == 1)
        #expect(document.questions.first?.contains("改了 1 张卡") == true)
    }
}

import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Memory scope")
struct MemoryScopeTests {
    private func card(_ n: Int) -> CardSnapshot {
        CardSnapshot(id: UUID(), expression: "e\(n)", judgment: "j\(n)")
    }

    @Test("Default takes the two newest eligible cards")
    func defaultTakesTwoNewest() {
        let cards = [card(1), card(2), card(3), card(4)]
        let included = MemoryScope.defaultIncluded(from: cards, disabledCardIDs: [])
        #expect(included == Set(cards.prefix(2).map(\.id)))
    }

    @Test("Disabled cards are skipped for the default")
    func disabledSkippedForDefault() {
        let cards = [card(1), card(2), card(3)]
        let disabled: Set<UUID> = [cards[0].id]
        let included = MemoryScope.defaultIncluded(from: cards, disabledCardIDs: disabled)
        #expect(included == Set([cards[1].id, cards[2].id]))
    }

    @Test("Eligible keeps the newest-first order")
    func eligibleKeepsOrder() {
        let cards = [card(1), card(2), card(3)]
        let eligible = MemoryScope.eligible(from: cards, disabledCardIDs: [cards[1].id])
        #expect(eligible.map(\.id) == [cards[0].id, cards[2].id])
    }

    @Test("The third toggle succeeds and the fourth is refused")
    func maxThreeCards() {
        let cards = (1...5).map(card)
        var scope = MemoryScope()
        let first = scope.toggle(cards[0].id)
        let second = scope.toggle(cards[1].id)
        let third = scope.toggle(cards[2].id)
        let fourth = scope.toggle(cards[3].id)
        #expect(first)
        #expect(second)
        #expect(third)
        #expect(!fourth)
        #expect(scope.includedCardIDs.count == MemoryScope.maxCardCount)
    }

    @Test("Removing a card frees a place for another")
    func removingFreesPlace() {
        let cards = (1...4).map(card)
        var scope = MemoryScope(includedCardIDs: Set(cards.prefix(3).map(\.id)))
        let removed = scope.toggle(cards[0].id)
        let added = scope.toggle(cards[3].id)
        #expect(removed)
        #expect(added)
        #expect(scope.includedCardIDs == Set([cards[1].id, cards[2].id, cards[3].id]))
    }

    @Test("Clearing removes every selection")
    func clearRemovesAll() {
        let cards = (1...2).map(card)
        var scope = MemoryScope(includedCardIDs: Set(cards.map(\.id)))
        scope.clear()
        #expect(scope.includedCardIDs.isEmpty)
    }
}

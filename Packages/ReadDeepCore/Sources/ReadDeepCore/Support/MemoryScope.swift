import Foundation

/// The reader's per-session choice of which confirmed cards may enter a coach
/// request. Pure and deterministic: the app persists the per-card switch and
/// the store still owns the cards themselves.
///
/// Rules (PRD v0.5.3 §5.2):
/// - only cards the reader has not switched off are eligible;
/// - a new session defaults to the two most recently confirmed cards;
/// - the reader may raise that to three, never more.
public struct MemoryScope: Sendable, Equatable {
    public static let defaultCardCount = 2
    public static let maxCardCount = 3

    public private(set) var includedCardIDs: Set<UUID>

    public init(includedCardIDs: Set<UUID> = []) {
        self.includedCardIDs = includedCardIDs
    }

    /// Cards the reader still allows to be remembered, preserving the input
    /// order (the store returns confirmed cards newest-first).
    public static func eligible(
        from cards: [CardSnapshot],
        disabledCardIDs: Set<UUID>
    ) -> [CardSnapshot] {
        cards.filter { !disabledCardIDs.contains($0.id) }
    }

    public static func defaultIncluded(
        from cards: [CardSnapshot],
        disabledCardIDs: Set<UUID>
    ) -> Set<UUID> {
        Set(
            eligible(from: cards, disabledCardIDs: disabledCardIDs)
                .prefix(defaultCardCount)
                .map(\.id)
        )
    }

    /// Returns `false` when the card is not included and the session is already
    /// at its three-card ceiling. Removing is always allowed.
    @discardableResult
    public mutating func toggle(_ cardID: UUID) -> Bool {
        if includedCardIDs.contains(cardID) {
            includedCardIDs.remove(cardID)
            return true
        }
        guard includedCardIDs.count < Self.maxCardCount else { return false }
        includedCardIDs.insert(cardID)
        return true
    }

    public mutating func clear() {
        includedCardIDs.removeAll()
    }
}

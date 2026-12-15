import CryptoKit
import Foundation

/// In-memory thought cards for the demo. Drafts stay drafts until confirmed;
/// editing a confirmed card creates an immutable version with `version + 1`
/// and a parent pointer, mirroring SPEC §3.11.
actor DemoCardRepository: CardRepository {
    struct ReviewRecord: Sendable, Equatable {
        var id: UUID
        var versionID: UUID
        var stance: ReviewStance
        var note: String?
        var createdAt: Date
    }

    private struct Stored {
        var card: CardSnapshot
        var sourceTurnIDs: [UUID]
        var confirmed: Bool
        var deletedAt: Date?
        var versions: [CardVersionSnapshot]
    }

    private var storage: [UUID: Stored] = [:]
    /// Insertion order; newest first when read.
    private var order: [UUID] = []
    private var reviews: [UUID: ReviewRecord] = [:]

    // MARK: Core protocol

    /// Book association lives in App-side metadata (`DemoCardMeta`), because
    /// the frozen `CardSnapshot` has no book field; the container filters.
    func cards(bookID: UUID?) async throws -> [CardSnapshot] {
        _ = bookID
        return orderedIDs().compactMap { id -> CardSnapshot? in
            guard let stored = storage[id], stored.confirmed, stored.deletedAt == nil else { return nil }
            return stored.card
        }
    }

    func drafts() async throws -> [CardSnapshot] {
        orderedIDs().compactMap { id -> CardSnapshot? in
            guard let stored = storage[id], !stored.confirmed, stored.deletedAt == nil else { return nil }
            return stored.card
        }
    }

    func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws {
        if var stored = storage[card.id] {
            guard !stored.confirmed else { return }
            stored.card = card
            stored.sourceTurnIDs = sourceTurnIDs
            storage[card.id] = stored
            return
        }
        storage[card.id] = Stored(
            card: card,
            sourceTurnIDs: sourceTurnIDs,
            confirmed: false,
            deletedAt: nil,
            versions: []
        )
        order.append(card.id)
    }

    func confirmDraft(cardID: UUID) async throws -> CardSnapshot {
        guard var stored = storage[cardID] else {
            throw ShelfError.entryNotFound(cardID)
        }
        var card = stored.card
        card.version = 1
        let version = CardVersionSnapshot(
            cardID: cardID,
            parentVersionID: nil,
            contentHash: Self.contentHash(of: card),
            deviceID: "demo-device",
            snapshot: card
        )
        stored.card = card
        stored.confirmed = true
        stored.versions = [version]
        storage[cardID] = stored
        return card
    }

    func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot {
        guard var stored = storage[cardID] else {
            throw ShelfError.entryNotFound(cardID)
        }
        var card = content
        card.id = cardID
        card.version = stored.card.version + 1
        let parent = stored.versions.last?.id
        let version = CardVersionSnapshot(
            cardID: cardID,
            parentVersionID: parent,
            contentHash: Self.contentHash(of: card),
            deviceID: deviceID,
            snapshot: card
        )
        stored.card = card
        stored.versions.append(version)
        storage[cardID] = stored
        return card
    }

    func versions(of cardID: UUID) async throws -> [CardVersionSnapshot] {
        storage[cardID]?.versions ?? []
    }

    func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws {
        reviews[cardID] = ReviewRecord(
            id: UUID(),
            versionID: versionID,
            stance: stance,
            note: note,
            createdAt: Date()
        )
    }

    func reviews(of cardID: UUID) async throws -> [CardReviewRecord] {
        guard let record = reviews[cardID] else { return [] }
        return [
            CardReviewRecord(
                id: record.id,
                cardID: cardID,
                versionID: record.versionID,
                stance: record.stance,
                note: record.note,
                createdAt: record.createdAt
            )
        ]
    }

    func deleteCard(cardID: UUID) async throws {
        guard storage[cardID]?.confirmed == true else { return }
        storage[cardID]?.deletedAt = Date()
    }

    func deletedCards() async throws -> [DeletedCardRecord] {
        storage.values.compactMap { stored -> DeletedCardRecord? in
            guard stored.confirmed, let deletedAt = stored.deletedAt else { return nil }
            return DeletedCardRecord(card: stored.card, deletedAt: deletedAt)
        }
        .sorted { $0.deletedAt > $1.deletedAt }
    }

    func restoreCard(cardID: UUID) async throws {
        guard storage[cardID]?.confirmed == true else { return }
        storage[cardID]?.deletedAt = nil
    }

    func purgeDeletedCards(olderThan cutoff: Date) async throws -> Int {
        let expired = storage.filter {
            $0.value.deletedAt.map { $0 < cutoff } ?? false
        }.map(\.key)
        for id in expired {
            storage.removeValue(forKey: id)
            order.removeAll { $0 == id }
            reviews.removeValue(forKey: id)
        }
        return expired.count
    }

    // MARK: Demo helpers

    func reviewRecord(cardID: UUID) -> ReviewRecord? {
        reviews[cardID]
    }

    func eraseAllCards() async throws {
        storage.removeAll()
        order.removeAll()
        reviews.removeAll()
    }

    func removeAll() {
        storage.removeAll()
        order.removeAll()
        reviews.removeAll()
    }

    static func contentHash(of card: CardSnapshot) -> String {
        let canonical = [
            card.expression, card.judgment, card.evidence, card.openQuestion, card.transfer
        ].joined(separator: "\u{1F}")
        let digest = SHA256.hash(data: Data(canonical.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func orderedIDs() -> [UUID] {
        order.reversed()
    }
}

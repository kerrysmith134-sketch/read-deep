import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.3.md §1 — the card ↔ book contract.
//
// 1. `CardSnapshot` Codable: a legacy payload without `bookID` decodes to nil,
//    a payload with one round-trips, and re-encoding a book-less card stays
//    readable by old readers.
// 2. `cards(bookID:)`: nil → every confirmed, non-deleted card; a book id →
//    only that book's cards; a book with no cards → empty.
// 3. `drafts()`: unfiltered, and each draft carries its `bookID`.
// 4. draft → confirm → edit (version + 1) → version snapshots keep `bookID`
//    at every step.
// 5. The in-memory repository and the Core Data store agree on all of it.
//
// The two repository suites are deliberately mirrored: a divergence between
// the double and the real store is a contract bug, so both are asserted.
// =============================================================================

@Suite("CardSnapshot bookID (Codable)")
struct CardSnapshotBookIDCodableTests {
    /// A v0.2 payload: every required key, no `bookID` at all.
    private func legacyPayload(id: UUID, bookIDLine: String? = nil) -> String {
        let bookLine = bookIDLine.map { "\($0)," } ?? ""
        return """
        {"id":"\(id.uuidString)",\(bookLine)"title":"旧卡","expression":"表达","judgment":"判断",\
        "evidence":"依据","openQuestion":"疑问","transfer":"迁移","version":3}
        """
    }

    @Test("a legacy payload without bookID decodes with a nil book id")
    func legacyPayloadDecodesToNil() throws {
        let id = UUID()
        let data = Data(legacyPayload(id: id).utf8)
        let card = try JSONDecoder().decode(CardSnapshot.self, from: data)

        #expect(card.id == id)
        #expect(card.bookID == nil)
        #expect(card.title == "旧卡")
        #expect(card.version == 3)
    }

    @Test("an explicit null bookID decodes the same as a missing one")
    func explicitNullDecodesToNil() throws {
        let id = UUID()
        let data = Data(legacyPayload(id: id, bookIDLine: "\"bookID\":null").utf8)
        let card = try JSONDecoder().decode(CardSnapshot.self, from: data)
        #expect(card.bookID == nil)
        #expect(card.id == id)
    }

    @Test("a card with a book id round-trips through JSON unchanged")
    func cardWithBookIDRoundTrips() throws {
        let bookID = UUID()
        let original = makeBookCard(bookID: bookID, title: "带书的卡", version: 4)

        let decoded = try JSONDecoder().decode(
            CardSnapshot.self,
            from: JSONEncoder().encode(original)
        )
        #expect(decoded == original)
        #expect(decoded.bookID == bookID)
    }

    @Test("every card field survives the round trip")
    func allFieldsRoundTrip() throws {
        let original = makeBookCard(bookID: UUID(), version: 9)
        let decoded = try JSONDecoder().decode(
            CardSnapshot.self,
            from: JSONEncoder().encode(original)
        )
        #expect(decoded.id == original.id)
        #expect(decoded.bookID == original.bookID)
        #expect(decoded.title == "卡片")
        #expect(decoded.expression == "我的表达")
        #expect(decoded.judgment == "我的判断")
        #expect(decoded.evidence == "我的依据")
        #expect(decoded.openQuestion == "我的疑问")
        #expect(decoded.transfer == "现实迁移")
        #expect(decoded.version == 9)
    }

    @Test("a book-less card is written in a shape old readers still decode")
    func bookLessCardStaysBackwardCompatible() throws {
        let original = makeBookCard(bookID: nil)
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(CardSnapshot.self, from: encoded)

        #expect(decoded.bookID == nil)
        #expect(decoded.judgment == "我的判断")
        // A v0.2 decoder ignores unknown keys, so the only hard requirement is
        // that the document still parses — which the decode above proves.
        let object = try #require(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        #expect(object["title"] as? String == "卡片")
        #expect(object["version"] as? Int == 1)
    }

    @Test("a version snapshot with a legacy card body decodes with a nil book id")
    func versionSnapshotLegacyBodyDecodesToNil() throws {
        let cardID = UUID()
        let payload = """
        {"id":"\(UUID().uuidString)","cardID":"\(cardID.uuidString)",\
        "contentHash":"abc","deviceID":"local","createdAt":0,\
        "snapshot":\(legacyPayload(id: cardID))}
        """
        let version = try JSONDecoder().decode(
            CardVersionSnapshot.self,
            from: Data(payload.utf8)
        )

        #expect(version.cardID == cardID)
        #expect(version.parentVersionID == nil)
        #expect(version.snapshot.id == cardID)
        #expect(version.snapshot.bookID == nil)
        #expect(version.snapshot.version == 3)
    }
}

// MARK: - In-memory repository

@Suite("InMemoryCardRepository bookID")
struct InMemoryCardBookIDTests {
    /// One confirmed card for `book`, created through the protocol API only.
    private func confirmCard(
        in repo: InMemoryCardRepository,
        bookID: UUID?,
        title: String,
        judgment: String = "判断"
    ) async throws -> CardSnapshot {
        let card = makeBookCard(bookID: bookID, title: title, judgment: judgment)
        try await repo.saveDraft(card, sourceTurnIDs: [])
        return try await repo.confirmDraft(cardID: card.id)
    }

    @Test("cards(nil) returns confirmed cards from every book")
    func nilReturnsEveryBook() async throws {
        let repo = InMemoryCardRepository()
        let first = try await confirmCard(in: repo, bookID: UUID(), title: "甲")
        let second = try await confirmCard(in: repo, bookID: UUID(), title: "乙")

        let all = try await repo.cards(bookID: nil)
        #expect(all.count == 2)
        #expect(Set(all.map(\.id)) == Set([first.id, second.id]))
    }

    @Test("cards(bookID:) returns only that book's confirmed cards")
    func filtersByBook() async throws {
        let repo = InMemoryCardRepository()
        let bookA = UUID()
        let bookB = UUID()
        let cardA = try await confirmCard(in: repo, bookID: bookA, title: "甲")
        let cardB = try await confirmCard(in: repo, bookID: bookB, title: "乙")
        let legacy = try await confirmCard(in: repo, bookID: nil, title: "旧")

        let forA = try await repo.cards(bookID: bookA)
        #expect(forA.map(\.id) == [cardA.id])
        #expect(forA.first?.bookID == bookA)

        let forB = try await repo.cards(bookID: bookB)
        #expect(forB.map(\.id) == [cardB.id])
        #expect(!forB.contains { $0.id == legacy.id })
        #expect(try await repo.cards(bookID: nil).count == 3)
    }

    @Test("cards(bookID:) for a book with no cards is empty")
    func emptyBookIsEmpty() async throws {
        let repo = InMemoryCardRepository()
        _ = try await confirmCard(in: repo, bookID: UUID(), title: "甲")

        let none = try await repo.cards(bookID: UUID())
        #expect(none.isEmpty)
    }

    @Test("drafts() is not filtered by book and keeps each draft's book id")
    func draftsAreUnfilteredAndCarryBookID() async throws {
        let repo = InMemoryCardRepository()
        let bookA = UUID()
        let bookB = UUID()
        let draftA = makeBookCard(bookID: bookA, title: "甲草稿")
        let draftB = makeBookCard(bookID: bookB, title: "乙草稿")
        try await repo.saveDraft(draftA, sourceTurnIDs: [])
        try await repo.saveDraft(draftB, sourceTurnIDs: [])

        let drafts = try await repo.drafts()
        #expect(drafts.count == 2)
        #expect(Set(drafts.map(\.id)) == Set([draftA.id, draftB.id]))
        #expect(drafts.first { $0.id == draftA.id }?.bookID == bookA)
        #expect(drafts.first { $0.id == draftB.id }?.bookID == bookB)
        #expect(try await repo.cards(bookID: bookA).isEmpty)
    }

    @Test("an unconfirmed draft is never returned by cards(bookID:)")
    func draftNotInCards() async throws {
        let repo = InMemoryCardRepository()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: repo, bookID: bookID, title: "已确认")
        let draft = makeBookCard(bookID: bookID, title: "草稿")
        try await repo.saveDraft(draft, sourceTurnIDs: [])

        let cards = try await repo.cards(bookID: bookID)
        #expect(cards.map(\.id) == [confirmed.id])
    }

    @Test("confirmDraft keeps the draft's book id")
    func confirmKeepsBookID() async throws {
        let repo = InMemoryCardRepository()
        let bookID = UUID()
        let card = makeBookCard(bookID: bookID)
        try await repo.saveDraft(card, sourceTurnIDs: [])

        let confirmed = try await repo.confirmDraft(cardID: card.id)
        #expect(confirmed.bookID == bookID)
        #expect(confirmed.version == 1)
        #expect(try await repo.cards(bookID: bookID).first?.bookID == bookID)
    }

    @Test("draft to confirm to edit bumps the version and keeps the book id everywhere")
    func lifecycleKeepsBookID() async throws {
        let repo = InMemoryCardRepository()
        let bookID = UUID()
        let draft = makeBookCard(bookID: bookID, judgment: "初判")
        try await repo.saveDraft(draft, sourceTurnIDs: [])
        #expect(try await repo.drafts().first?.bookID == bookID)

        let confirmed = try await repo.confirmDraft(cardID: draft.id)
        #expect(confirmed.bookID == bookID)
        #expect(confirmed.version == 1)

        var edited = confirmed
        edited.judgment = "改判"
        let updated = try await repo.editCard(cardID: draft.id, with: edited, deviceID: "device-a")
        #expect(updated.version == 2)
        #expect(updated.bookID == bookID)

        let versions = try await repo.versions(of: draft.id)
        #expect(versions.map(\.snapshot.version) == [1, 2])
        #expect(versions.map(\.snapshot.bookID) == [bookID, bookID])
        #expect(versions.map(\.snapshot.judgment) == ["初判", "改判"])

        let stored = try await repo.cards(bookID: bookID)
        #expect(stored.map(\.id) == [draft.id])
        #expect(stored.first?.version == 2)
    }

    @Test("editCard keeps the stored book id when the edited snapshot omits it")
    func editKeepsBookIDWhenOmitted() async throws {
        let repo = InMemoryCardRepository()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: repo, bookID: bookID, title: "甲")

        var edited = confirmed
        edited.bookID = nil
        edited.judgment = "改判"
        let updated = try await repo.editCard(cardID: confirmed.id, with: edited, deviceID: "device-a")

        #expect(updated.bookID == bookID)
        #expect(try await repo.cards(bookID: bookID).first?.bookID == bookID)
        let versions = try await repo.versions(of: confirmed.id)
        #expect(versions.map(\.snapshot.bookID) == [bookID, bookID])
    }

    @Test("a soft-deleted card leaves cards() but keeps its versions and book id")
    func softDeleteKeepsVersions() async throws {
        let repo = InMemoryCardRepository()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: repo, bookID: bookID, title: "甲")
        let draft = makeBookCard(bookID: bookID, title: "乙草稿")
        try await repo.saveDraft(draft, sourceTurnIDs: [])

        try await repo.deleteCard(cardID: confirmed.id)

        #expect(try await repo.cards(bookID: nil).isEmpty)
        #expect(try await repo.cards(bookID: bookID).isEmpty)
        let drafts = try await repo.drafts()
        #expect(drafts.map(\.id) == [draft.id])
        #expect(drafts.first?.bookID == bookID)

        let versions = try await repo.versions(of: confirmed.id)
        #expect(versions.count == 1)
        #expect(versions.first?.snapshot.bookID == bookID)
    }
}

// MARK: - Core Data store

@Suite("ReadDeepStore bookID (in-memory mode)")
struct StoreCardBookIDTests {
    private func makeStore() async throws -> ReadDeepStore {
        try await ReadDeepStore(mode: .inMemory)
    }

    private func confirmCard(
        in store: ReadDeepStore,
        bookID: UUID?,
        title: String,
        judgment: String = "判断"
    ) async throws -> CardSnapshot {
        let card = makeBookCard(bookID: bookID, title: title, judgment: judgment)
        try await store.saveDraft(card, sourceTurnIDs: [])
        return try await store.confirmDraft(cardID: card.id)
    }

    @Test("an empty store returns no cards for nil, any book, or drafts")
    func emptyStore() async throws {
        let store = try await makeStore()
        #expect(try await store.cards(bookID: nil).isEmpty)
        #expect(try await store.cards(bookID: UUID()).isEmpty)
        #expect(try await store.drafts().isEmpty)
    }

    @Test("cards(nil) returns confirmed cards from every book")
    func nilReturnsEveryBook() async throws {
        let store = try await makeStore()
        let first = try await confirmCard(in: store, bookID: UUID(), title: "甲")
        let second = try await confirmCard(in: store, bookID: UUID(), title: "乙")

        let all = try await store.cards(bookID: nil)
        #expect(all.count == 2)
        #expect(Set(all.map(\.id)) == Set([first.id, second.id]))
    }

    @Test("cards(bookID:) returns only that book's confirmed cards")
    func filtersByBook() async throws {
        let store = try await makeStore()
        let bookA = UUID()
        let bookB = UUID()
        let cardA = try await confirmCard(in: store, bookID: bookA, title: "甲")
        let cardB = try await confirmCard(in: store, bookID: bookB, title: "乙")
        let legacy = try await confirmCard(in: store, bookID: nil, title: "旧")

        let forA = try await store.cards(bookID: bookA)
        #expect(forA.map(\.id) == [cardA.id])
        #expect(forA.first?.bookID == bookA)

        let forB = try await store.cards(bookID: bookB)
        #expect(forB.map(\.id) == [cardB.id])
        #expect(!forB.contains { $0.id == legacy.id })
        #expect(try await store.cards(bookID: nil).count == 3)
    }

    @Test("cards(bookID:) for a book with no cards is empty")
    func emptyBookIsEmpty() async throws {
        let store = try await makeStore()
        _ = try await confirmCard(in: store, bookID: UUID(), title: "甲")

        let none = try await store.cards(bookID: UUID())
        #expect(none.isEmpty)
    }

    @Test("drafts() is not filtered by book and keeps each draft's book id")
    func draftsAreUnfilteredAndCarryBookID() async throws {
        let store = try await makeStore()
        let bookA = UUID()
        let bookB = UUID()
        let draftA = makeBookCard(bookID: bookA, title: "甲草稿")
        let draftB = makeBookCard(bookID: bookB, title: "乙草稿")
        try await store.saveDraft(draftA, sourceTurnIDs: [])
        try await store.saveDraft(draftB, sourceTurnIDs: [])

        let drafts = try await store.drafts()
        #expect(drafts.count == 2)
        #expect(Set(drafts.map(\.id)) == Set([draftA.id, draftB.id]))
        #expect(drafts.first { $0.id == draftA.id }?.bookID == bookA)
        #expect(drafts.first { $0.id == draftB.id }?.bookID == bookB)
        #expect(try await store.cards(bookID: bookA).isEmpty)
    }

    @Test("an unconfirmed draft is never returned by cards(bookID:)")
    func draftNotInCards() async throws {
        let store = try await makeStore()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: store, bookID: bookID, title: "已确认")
        let draft = makeBookCard(bookID: bookID, title: "草稿")
        try await store.saveDraft(draft, sourceTurnIDs: [])

        let cards = try await store.cards(bookID: bookID)
        #expect(cards.map(\.id) == [confirmed.id])
    }

    @Test("confirmDraft keeps the draft's book id")
    func confirmKeepsBookID() async throws {
        let store = try await makeStore()
        let bookID = UUID()
        let card = makeBookCard(bookID: bookID)
        try await store.saveDraft(card, sourceTurnIDs: [])

        let confirmed = try await store.confirmDraft(cardID: card.id)
        #expect(confirmed.bookID == bookID)
        #expect(confirmed.version == 1)
        #expect(try await store.cards(bookID: bookID).first?.bookID == bookID)
    }

    @Test("draft to confirm to edit bumps the version and keeps the book id everywhere")
    func lifecycleKeepsBookID() async throws {
        let store = try await makeStore()
        let bookID = UUID()
        let draft = makeBookCard(bookID: bookID, judgment: "初判")
        try await store.saveDraft(draft, sourceTurnIDs: [])
        #expect(try await store.drafts().first?.bookID == bookID)

        let confirmed = try await store.confirmDraft(cardID: draft.id)
        #expect(confirmed.bookID == bookID)
        #expect(confirmed.version == 1)

        var edited = confirmed
        edited.judgment = "改判"
        let updated = try await store.editCard(cardID: draft.id, with: edited, deviceID: "device-a")
        #expect(updated.version == 2)
        #expect(updated.bookID == bookID)

        let versions = try await store.versions(of: draft.id)
        #expect(versions.map(\.snapshot.version) == [1, 2])
        #expect(versions.map(\.snapshot.bookID) == [bookID, bookID])
        #expect(versions.map(\.snapshot.judgment) == ["初判", "改判"])
        #expect(versions.last?.parentVersionID == versions.first?.id)
        #expect(versions.last?.deviceID == "device-a")

        let stored = try await store.cards(bookID: bookID)
        #expect(stored.map(\.id) == [draft.id])
        #expect(stored.first?.version == 2)
    }

    @Test("editCard keeps the stored book id when the edited snapshot omits it")
    func editKeepsBookIDWhenOmitted() async throws {
        let store = try await makeStore()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: store, bookID: bookID, title: "甲")

        var edited = confirmed
        edited.bookID = nil
        edited.judgment = "改判"
        let updated = try await store.editCard(cardID: confirmed.id, with: edited, deviceID: "device-a")

        #expect(updated.bookID == bookID)
        #expect(try await store.cards(bookID: bookID).first?.bookID == bookID)
        let versions = try await store.versions(of: confirmed.id)
        #expect(versions.map(\.snapshot.bookID) == [bookID, bookID])
    }

    @Test("a soft-deleted card leaves cards() but keeps its versions and book id")
    func softDeleteKeepsVersions() async throws {
        let store = try await makeStore()
        let bookID = UUID()
        let confirmed = try await confirmCard(in: store, bookID: bookID, title: "甲")
        let draft = makeBookCard(bookID: bookID, title: "乙草稿")
        try await store.saveDraft(draft, sourceTurnIDs: [])

        try await store.deleteCard(cardID: confirmed.id)
        try await store.deleteCard(cardID: confirmed.id)

        #expect(try await store.cards(bookID: nil).isEmpty)
        #expect(try await store.cards(bookID: bookID).isEmpty)
        let drafts = try await store.drafts()
        #expect(drafts.map(\.id) == [draft.id])
        #expect(drafts.first?.bookID == bookID)

        let versions = try await store.versions(of: confirmed.id)
        #expect(versions.count == 1)
        #expect(versions.first?.snapshot.bookID == bookID)
    }
}

import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.11 — In-memory repositories and analytics
//
// Shelf: add is idempotent per book id, defaults to wantToRead, at most two
//        reading entries (ShelfError.activeReadingLimitReached(limit: 2)).
// Session: create/append/turnCount/advanceStage/finish.
// Card: drafts stay unconfirmed; confirm makes version 1; edit creates an
//       immutable version n+1 with parent = previous version; branches kept;
//       delete is soft.
// Notes: add/remove/list.
// Analytics: whitelisted props only, 64-character values, insertion order.
// =============================================================================

@Suite("InMemoryShelfRepository")
struct InMemoryShelfRepositoryTests {
    @Test("a new book lands on the shelf as wantToRead")
    func addDefaultsToWantToRead() async throws {
        let repo = InMemoryShelfRepository()
        let book = BookSnapshot(title: "一本书")
        let entry = try await repo.add(book)
        #expect(entry.status == .wantToRead)
        #expect(entry.book.id == book.id)
        let entries = try await repo.entries()
        #expect(entries.count == 1)
    }

    @Test("adding the same book id twice returns the existing entry")
    func addIsIdempotent() async throws {
        let repo = InMemoryShelfRepository()
        let book = BookSnapshot(title: "一本书")
        let first = try await repo.add(book)
        let second = try await repo.add(book)
        #expect(first.id == second.id)
        let entries = try await repo.entries()
        #expect(entries.count == 1)
    }

    @Test("the initializer seeds the shelf from its books")
    func seedsFromBooks() async throws {
        let one = BookSnapshot(title: "一")
        let two = BookSnapshot(title: "二")
        let repo = InMemoryShelfRepository(books: [one, two])
        let entries = try await repo.entries()
        #expect(entries.count == 2)
        #expect(Set(entries.map(\.book.id)) == Set([one.id, two.id]))
    }

    @Test("a third active reading book is rejected with limit 2")
    func activeReadingLimit() async throws {
        let repo = InMemoryShelfRepository()
        let first = try await repo.add(BookSnapshot(title: "一"))
        let second = try await repo.add(BookSnapshot(title: "二"))
        try await repo.setStatus(entryID: first.id, status: .reading)
        try await repo.setStatus(entryID: second.id, status: .reading)

        let third = try await repo.add(BookSnapshot(title: "三"))
        await #expect(throws: ShelfError.activeReadingLimitReached(limit: 2)) {
            try await repo.setStatus(entryID: third.id, status: .reading)
        }

        let entries = try await repo.entries()
        #expect(entries.filter { $0.status == .reading }.count == 2)
        #expect(entries.first { $0.id == third.id }?.status == .wantToRead)
    }

    @Test("adding new books is fine while two are already being read")
    func addAllowedWhileAtLimit() async throws {
        let repo = InMemoryShelfRepository()
        let first = try await repo.add(BookSnapshot(title: "一"))
        let second = try await repo.add(BookSnapshot(title: "二"))
        try await repo.setStatus(entryID: first.id, status: .reading)
        try await repo.setStatus(entryID: second.id, status: .reading)
        let third = try await repo.add(BookSnapshot(title: "三"))
        #expect(third.status == .wantToRead)
    }

    @Test("finishing a book frees a reading slot")
    func finishingFreesSlot() async throws {
        let repo = InMemoryShelfRepository()
        let first = try await repo.add(BookSnapshot(title: "一"))
        let second = try await repo.add(BookSnapshot(title: "二"))
        let third = try await repo.add(BookSnapshot(title: "三"))
        try await repo.setStatus(entryID: first.id, status: .reading)
        try await repo.setStatus(entryID: second.id, status: .reading)
        try await repo.setStatus(entryID: first.id, status: .finished)
        try await repo.setStatus(entryID: third.id, status: .reading)

        let entries = try await repo.entries()
        #expect(entries.first { $0.id == third.id }?.status == .reading)
        #expect(entries.filter { $0.status == .reading }.count == 2)
    }

    @Test("moving a reading book to wantToRead frees a slot")
    func demotingFreesSlot() async throws {
        let repo = InMemoryShelfRepository()
        let first = try await repo.add(BookSnapshot(title: "一"))
        let second = try await repo.add(BookSnapshot(title: "二"))
        let third = try await repo.add(BookSnapshot(title: "三"))
        try await repo.setStatus(entryID: first.id, status: .reading)
        try await repo.setStatus(entryID: second.id, status: .reading)
        try await repo.setStatus(entryID: second.id, status: .wantToRead)
        try await repo.setStatus(entryID: third.id, status: .reading)
        let entries = try await repo.entries()
        #expect(entries.filter { $0.status == .reading }.count == 2)
    }

    @Test("remove deletes the shelf entry")
    func removeDeletesEntry() async throws {
        let repo = InMemoryShelfRepository()
        let entry = try await repo.add(BookSnapshot(title: "一"))
        try await repo.remove(entryID: entry.id)
        let entries = try await repo.entries()
        #expect(entries.isEmpty)
    }
}

@Suite("InMemorySessionRepository")
struct InMemorySessionRepositoryTests {
    @Test("createSession returns a fresh retell session")
    func createSession() async throws {
        let repo = InMemorySessionRepository()
        let bookID = UUID()
        let profile = ProfileContext(genre: .literature, subgenre: "fiction")
        let session = try await repo.createSession(bookID: bookID, goal: "目标", profile: profile)
        #expect(session.bookID == bookID)
        #expect(session.goal == "目标")
        #expect(session.profile == profile)
        #expect(session.stage == .retell)
        #expect(session.turnCount == 0)
        #expect(session.isFinished == false)
    }

    @Test("an unknown session id returns nil")
    func unknownSession() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.session(id: UUID())
        #expect(session == nil)
    }

    @Test("append stores turns in insertion order and bumps turnCount")
    func appendTurns() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(
            bookID: UUID(),
            goal: nil,
            profile: ProfileContext(genre: .science)
        )
        let first = TurnSnapshot(role: .user, content: "一")
        let second = TurnSnapshot(role: .assistant, content: "二")
        try await repo.append(first, to: session.id)
        try await repo.append(second, to: session.id)

        let turns = try await repo.turns(in: session.id)
        #expect(turns.map(\.id) == [first.id, second.id])
        let fetched = try await repo.session(id: session.id)
        #expect(fetched?.turnCount == 2)
    }

    @Test("advanceStage moves the stored session")
    func advanceStage() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(
            bookID: UUID(),
            goal: nil,
            profile: ProfileContext(genre: .history)
        )
        try await repo.advanceStage(.reason, for: session.id)
        let fetched = try await repo.session(id: session.id)
        #expect(fetched?.stage == .reason)
    }

    @Test("finish marks the stored session finished")
    func finishSession() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(
            bookID: UUID(),
            goal: nil,
            profile: ProfileContext(genre: .practical)
        )
        try await repo.finish(sessionID: session.id)
        let fetched = try await repo.session(id: session.id)
        #expect(fetched?.isFinished == true)
    }
}

@Suite("InMemoryCardRepository")
struct InMemoryCardRepositoryTests {
    private func makeDraft() -> CardSnapshot {
        CardSnapshot(
            title: "标题",
            expression: "表达",
            judgment: "判断",
            evidence: "依据",
            openQuestion: "疑问",
            transfer: "迁移"
        )
    }

    @Test("a saved draft is a draft, never a confirmed card")
    func draftStayDraft() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        let drafts = try await repo.drafts()
        #expect(drafts.contains { $0.id == card.id })
        let cards = try await repo.cards(bookID: nil)
        #expect(cards.isEmpty)
    }

    @Test("confirmDraft moves the draft into cards and creates version 1")
    func confirmDraft() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        let confirmed = try await repo.confirmDraft(cardID: card.id)
        #expect(confirmed.version == 1)
        #expect(confirmed.id == card.id)

        let drafts = try await repo.drafts()
        #expect(drafts.isEmpty)
        let cards = try await repo.cards(bookID: nil)
        #expect(cards.contains { $0.id == card.id })

        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 1)
        #expect(versions.first?.parentVersionID == nil)
        #expect(versions.first?.cardID == card.id)
    }

    @Test("editCard appends version n+1 with the previous version as parent")
    func editCreatesVersion() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        let confirmed = try await repo.confirmDraft(cardID: card.id)

        var edited = confirmed
        edited.judgment = "新的判断"
        let updated = try await repo.editCard(cardID: card.id, with: edited, deviceID: "device-a")
        #expect(updated.version == 2)

        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 2)
        let root = versions.first { $0.parentVersionID == nil }
        let child = versions.first { $0.parentVersionID != nil }
        #expect(root?.snapshot.judgment == "判断")
        #expect(child?.parentVersionID == root?.id)
        #expect(child?.snapshot.judgment == "新的判断")
    }

    @Test("the previous version snapshot is immutable")
    func previousVersionImmutable() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        let confirmed = try await repo.confirmDraft(cardID: card.id)
        var edited = confirmed
        edited.evidence = "新的依据"
        _ = try await repo.editCard(cardID: card.id, with: edited, deviceID: "device-a")

        let versions = try await repo.versions(of: card.id)
        let root = versions.first { $0.parentVersionID == nil }
        #expect(root?.snapshot.evidence == "依据")
        #expect(root?.snapshot.expression == "表达")
    }

    @Test("two edits from the same card both survive")
    func concurrentEditsPreserved() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        let confirmed = try await repo.confirmDraft(cardID: card.id)

        var firstEdit = confirmed
        firstEdit.judgment = "版本甲"
        var secondEdit = confirmed
        secondEdit.judgment = "版本乙"

        async let first = repo.editCard(cardID: card.id, with: firstEdit, deviceID: "a")
        async let second = repo.editCard(cardID: card.id, with: secondEdit, deviceID: "b")
        _ = try await (first, second)

        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 3)
        let judgments = versions.map(\.snapshot.judgment)
        #expect(judgments.contains("版本甲"))
        #expect(judgments.contains("版本乙"))
        #expect(judgments.contains("判断"))
    }

    @Test("review accepts a version of the card without mutating its content")
    func review() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        let versions = try await repo.versions(of: card.id)
        let version = try #require(versions.first)

        for stance in ReviewStance.allCases {
            try await repo.review(cardID: card.id, versionID: version.id, stance: stance, note: nil)
        }

        let cards = try await repo.cards(bookID: nil)
        #expect(cards.contains { $0.id == card.id })
        let after = try await repo.versions(of: card.id)
        #expect(after.map(\.id) == versions.map(\.id))
    }

    @Test("deleteCard is a soft delete: the card disappears from cards()")
    func softDelete() async throws {
        let repo = InMemoryCardRepository()
        let card = makeDraft()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        try await repo.deleteCard(cardID: card.id)

        let cards = try await repo.cards(bookID: nil)
        #expect(cards.isEmpty)
        let drafts = try await repo.drafts()
        #expect(drafts.isEmpty)
    }

    @Test("cards() returns confirmed cards only")
    func cardsOnlyConfirmed() async throws {
        let repo = InMemoryCardRepository()
        let confirmedCard = makeDraft()
        try await repo.saveDraft(confirmedCard, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: confirmedCard.id)

        let pending = CardSnapshot(title: "草稿", expression: "还没确认")
        try await repo.saveDraft(pending, sourceTurnIDs: [])

        let cards = try await repo.cards(bookID: nil)
        #expect(cards.map(\.id) == [confirmedCard.id])
    }
}

@Suite("InMemoryCoachNoteRepository")
struct InMemoryCoachNoteRepositoryTests {
    @Test("notes can be saved, listed and removed")
    func notesLifecycle() async throws {
        let repo = InMemoryCoachNoteRepository()
        let first = CoachNoteSnapshot(text: "别讲书")
        let second = CoachNoteSnapshot(text: "多给时间")
        try await repo.save(first)
        try await repo.save(second)

        let notes = try await repo.notes()
        #expect(notes.count == 2)
        #expect(Set(notes.map(\.id)) == Set([first.id, second.id]))

        try await repo.remove(id: first.id)
        let remaining = try await repo.notes()
        #expect(remaining.map(\.id) == [second.id])
    }

    @Test("saved notes keep their enabled flag")
    func enabledFlagPreserved() async throws {
        let repo = InMemoryCoachNoteRepository()
        let disabled = CoachNoteSnapshot(text: "暂时别问", enabled: false)
        try await repo.save(disabled)
        let notes = try await repo.notes()
        #expect(notes.contains { $0.id == disabled.id && $0.enabled == false })
    }
}

@Suite("InMemoryAnalytics")
struct InMemoryAnalyticsTests {
    @Test("whitelisted props are kept and unknown keys dropped")
    func propsWhitelist() async throws {
        let analytics = InMemoryAnalytics()
        await analytics.log(.turnSent, props: [
            "model": "agnes-3.0-flash",
            "stage": "clarify",
            "error_code": "none",
            "unknown_key": "must disappear",
        ])
        let all = await analytics.all()
        let record = try #require(all.first)
        let props = record.props
        #expect(props["model"] == "agnes-3.0-flash")
        #expect(props["stage"] == "clarify")
        #expect(props["error_code"] == "none")
        #expect(props["unknown_key"] == nil)
    }

    @Test("every documented whitelist key is accepted")
    func fullWhitelist() async throws {
        let analytics = InMemoryAnalytics()
        let props = [
            "error_code": "e1",
            "model": "m",
            "latency_bucket": "fast",
            "duration_bucket": "short",
            "outcome": "ok",
            "provider": "p",
            "mode": "story",
            "reason": "r",
            "stage": "retell",
        ]
        await analytics.log(.aiError, props: props)
        let all = await analytics.all()
        let record = try #require(all.first)
        #expect(record.props == props)
    }

    @Test("prop values are truncated to 64 characters")
    func propsTruncated() async throws {
        let analytics = InMemoryAnalytics()
        let long = String(repeating: "a", count: 100)
        await analytics.log(.turnSent, props: ["reason": long, "outcome": "ok"])
        let all = await analytics.all()
        let record = try #require(all.first)
        let stored = record.props["reason"]
        #expect(stored?.count == 64)
        #expect(stored == String(long.prefix(64)))
        #expect(record.props["outcome"] == "ok")
    }

    @Test("records are returned in write order")
    func writeOrder() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.turnSent, props: [:])
        await analytics.log(.cardConfirm, props: [:])
        await analytics.log(.sessionStart, props: [:])
        let all = await analytics.all()
        #expect(all.map(\.name) == [.turnSent, .cardConfirm, .sessionStart])
        let schemaVersions = all.map(\.schemaVersion)
        #expect(schemaVersions == [1, 1, 1])
    }

    @Test("an empty props dictionary is preserved")
    func emptyProps() async throws {
        let analytics = InMemoryAnalytics()
        await analytics.log(.appOpen, props: [:])
        let all = await analytics.all()
        // `#require` throws instead of trapping, so a stub cannot abort the run.
        let record = try #require(all.first)
        #expect(all.count == 1)
        #expect(record.props.isEmpty)
    }
}

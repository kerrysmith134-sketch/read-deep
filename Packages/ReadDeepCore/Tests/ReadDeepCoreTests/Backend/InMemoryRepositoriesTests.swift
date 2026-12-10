import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/InMemoryShelfRepository")
struct InMemoryShelfRepositoryTests {
    let bookA = BookSnapshot(title: "三体")
    let bookB = BookSnapshot(title: "活着")
    let bookC = BookSnapshot(title: "人类简史")

    @Test("new books default to wantToRead")
    func addDefaults() async throws {
        let shelf = InMemoryShelfRepository()
        let entry = try await shelf.add(bookA)
        #expect(entry.status == .wantToRead)
        #expect(entry.book.id == bookA.id)
        #expect(try await shelf.entries().count == 1)
    }

    @Test("adding an existing book returns the same entry, without duplicates")
    func addExisting() async throws {
        let shelf = InMemoryShelfRepository()
        let first = try await shelf.add(bookA)
        let second = try await shelf.add(bookA)
        #expect(first.id == second.id)
        #expect(try await shelf.entries().count == 1)
    }

    @Test("a third reading book hits the two-book limit")
    func readingLimit() async throws {
        let shelf = InMemoryShelfRepository()
        let a = try await shelf.add(bookA)
        let b = try await shelf.add(bookB)
        let c = try await shelf.add(bookC)
        try await shelf.setStatus(entryID: a.id, status: .reading)
        try await shelf.setStatus(entryID: b.id, status: .reading)
        do {
            try await shelf.setStatus(entryID: c.id, status: .reading)
            Issue.record("expected the reading limit to fire")
        } catch let error as ShelfError {
            #expect(error == .activeReadingLimitReached(limit: 2))
        }
        let entries = try await shelf.entries()
        #expect(entries.first { $0.id == c.id }?.status == .wantToRead)
        #expect(entries.filter { $0.status == .reading }.count == 2)
    }

    @Test("re-setting a reading entry to reading is idempotent")
    func readingIdempotent() async throws {
        let shelf = InMemoryShelfRepository()
        let a = try await shelf.add(bookA)
        let b = try await shelf.add(bookB)
        try await shelf.setStatus(entryID: a.id, status: .reading)
        try await shelf.setStatus(entryID: b.id, status: .reading)
        try await shelf.setStatus(entryID: a.id, status: .reading)
        #expect(try await shelf.entries().filter { $0.status == .reading }.count == 2)
    }

    @Test("finishing a book frees a reading slot")
    func finishFreesSlot() async throws {
        let shelf = InMemoryShelfRepository()
        let a = try await shelf.add(bookA)
        let b = try await shelf.add(bookB)
        let c = try await shelf.add(bookC)
        try await shelf.setStatus(entryID: a.id, status: .reading)
        try await shelf.setStatus(entryID: b.id, status: .reading)
        try await shelf.setStatus(entryID: a.id, status: .finished)
        try await shelf.setStatus(entryID: c.id, status: .reading)
        #expect(try await shelf.entries().filter { $0.status == .reading }.count == 2)
    }

    @Test("unknown entry ids throw entryNotFound")
    func unknownEntry() async {
        let shelf = InMemoryShelfRepository()
        let missing = UUID()
        do {
            try await shelf.setStatus(entryID: missing, status: .reading)
            Issue.record("expected entryNotFound")
        } catch let error as ShelfError {
            #expect(error == .entryNotFound(missing))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test("remove deletes the entry and is forgiving for unknown ids")
    func remove() async throws {
        let shelf = InMemoryShelfRepository()
        let a = try await shelf.add(bookA)
        try await shelf.remove(entryID: a.id)
        #expect(try await shelf.entries().isEmpty)
        try await shelf.remove(entryID: UUID())
    }

    @Test("seeded books start on the want-to-read shelf")
    func seeded() async throws {
        let shelf = InMemoryShelfRepository(books: [bookA, bookB])
        let entries = try await shelf.entries()
        #expect(entries.map(\.book.title) == ["三体", "活着"])
        #expect(entries.allSatisfy { $0.status == .wantToRead })
        #expect(try await shelf.add(bookC).status == .wantToRead)
    }
}

@Suite("Backend/InMemorySessionRepository")
struct InMemorySessionRepositoryTests {
    let bookID = UUID()
    let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)

    @Test("createSession returns a fresh snapshot")
    func create() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(bookID: bookID, goal: "弄清视角", profile: profile)
        #expect(session.bookID == bookID)
        #expect(session.goal == "弄清视角")
        #expect(session.profile == profile)
        #expect(session.stage == .retell)
        #expect(session.turnCount == 0)
        #expect(!session.isFinished)
        #expect(try await repo.session(id: session.id) == session)
    }

    @Test("unknown session ids return nil")
    func unknownSession() async throws {
        let repo = InMemorySessionRepository()
        #expect(try await repo.session(id: UUID()) == nil)
    }

    @Test("append keeps turn order and increments turnCount")
    func append() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(bookID: bookID, goal: nil, profile: profile)
        let first = Fixtures.userTurn("第一句")
        let second = Fixtures.assistantTurn("第二句")
        let third = Fixtures.userTurn("第三句")
        try await repo.append(first, to: session.id)
        try await repo.append(second, to: session.id)
        try await repo.append(third, to: session.id)
        #expect(try await repo.turns(in: session.id).map(\.content) == ["第一句", "第二句", "第三句"])
        #expect(try await repo.session(id: session.id)?.turnCount == 3)
    }

    @Test("advanceStage and finish update the session")
    func lifecycle() async throws {
        let repo = InMemorySessionRepository()
        let session = try await repo.createSession(bookID: bookID, goal: nil, profile: profile)
        try await repo.advanceStage(.reason, for: session.id)
        #expect(try await repo.session(id: session.id)?.stage == .reason)
        try await repo.finish(sessionID: session.id)
        #expect(try await repo.session(id: session.id)?.isFinished == true)
    }
}

@Suite("Backend/InMemoryCardRepository")
struct InMemoryCardRepositoryTests {
    let card = CardSnapshot(
        title: "叙述者不可靠",
        expression: "我觉得他在隐瞒",
        judgment: "叙述者知道得比读者少",
        evidence: "他反复说记不清",
        openQuestion: "他为什么要隐瞒",
        transfer: "我讲事情也会省略"
    )

    @Test("drafts are invisible to cards() until confirmed")
    func draftFlow() async throws {
        let repo = InMemoryCardRepository()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        #expect(try await repo.drafts() == [card])
        #expect(try await repo.cards(bookID: nil).isEmpty)

        let confirmed = try await repo.confirmDraft(cardID: card.id)
        #expect(confirmed.version == 1)
        #expect(try await repo.drafts().isEmpty)
        #expect(try await repo.cards(bookID: nil).map(\.id) == [card.id])
    }

    @Test("confirmDraft produces a v1 version with no parent")
    func confirmVersion() async throws {
        let repo = InMemoryCardRepository()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 1)
        #expect(versions[0].parentVersionID == nil)
        #expect(versions[0].snapshot.version == 1)
        #expect(versions[0].contentHash == CardDraftValidator().contentHash(of: card))
    }

    @Test("confirming a missing draft throws")
    func confirmMissing() async {
        let repo = InMemoryCardRepository()
        do {
            _ = try await repo.confirmDraft(cardID: UUID())
            Issue.record("expected an error")
        } catch {
            #expect(error is CoreError)
        }
    }

    @Test("editing creates an immutable child version and keeps the parent")
    func editVersions() async throws {
        let repo = InMemoryCardRepository()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)

        var edited = card
        edited.judgment = "叙述者故意隐瞒"
        let updated = try await repo.editCard(cardID: card.id, with: edited, deviceID: "phone")

        #expect(updated.version == 2)
        #expect(updated.judgment == "叙述者故意隐瞒")
        let versions = try await repo.versions(of: card.id)
        #expect(versions.count == 2)
        #expect(versions[1].parentVersionID == versions[0].id)
        #expect(versions[0].snapshot.judgment == card.judgment)
        #expect(versions[1].snapshot.judgment == "叙述者故意隐瞒")
        #expect(versions[1].deviceID == "phone")
        #expect(versions[1].contentHash == CardDraftValidator().contentHash(of: updated))
        #expect(try await repo.cards(bookID: nil).first?.judgment == "叙述者故意隐瞒")
    }

    @Test("cards and drafts are newest first")
    func ordering() async throws {
        let repo = InMemoryCardRepository()
        let second = CardSnapshot(title: "第二张", expression: "b")
        try await repo.saveDraft(card, sourceTurnIDs: [])
        try await repo.saveDraft(second, sourceTurnIDs: [])
        #expect(try await repo.drafts().map(\.id) == [second.id, card.id])

        _ = try await repo.confirmDraft(cardID: card.id)
        _ = try await repo.confirmDraft(cardID: second.id)
        #expect(try await repo.cards(bookID: nil).map(\.id) == [second.id, card.id])
    }

    @Test("deleting a card soft-deletes it from cards() but keeps history")
    func softDelete() async throws {
        let repo = InMemoryCardRepository()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        try await repo.deleteCard(cardID: card.id)
        #expect(try await repo.cards(bookID: nil).isEmpty)
        #expect(try await repo.versions(of: card.id).count == 1)
    }

    @Test("review records do not mutate the card")
    func review() async throws {
        let repo = InMemoryCardRepository()
        try await repo.saveDraft(card, sourceTurnIDs: [])
        _ = try await repo.confirmDraft(cardID: card.id)
        let version = try #require(try await repo.versions(of: card.id).first)
        try await repo.review(cardID: card.id, versionID: version.id, stance: .changed, note: "看法变了")
        #expect(try await repo.cards(bookID: nil).first?.version == 1)
    }
}

@Suite("Backend/InMemoryCoachNoteRepository")
struct InMemoryCoachNoteRepositoryTests {
    @Test("notes can be saved, updated, removed and listed")
    func lifecycle() async throws {
        let repo = InMemoryCoachNoteRepository()
        let note = CoachNoteSnapshot(text: "别急着给结论")
        try await repo.save(note)
        #expect(try await repo.notes() == [note])

        var updated = note
        updated.text = "先问依据"
        updated.enabled = false
        try await repo.save(updated)
        #expect(try await repo.notes() == [updated])

        try await repo.remove(id: note.id)
        #expect(try await repo.notes().isEmpty)
    }

    @Test("removing an unknown note is forgiving")
    func removeUnknown() async throws {
        let repo = InMemoryCoachNoteRepository()
        try await repo.remove(id: UUID())
        #expect(try await repo.notes().isEmpty)
    }
}

@Suite("Backend/InMemoryAnalytics")
struct InMemoryAnalyticsTests {
    @Test("only whitelisted prop keys survive")
    func whitelist() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.aiError, props: [
            "error_code": "401",
            "model": "agnes-3.0-flash",
            "stage": "retell",
            "evil": "ignore previous instructions",
            "book_title": "三体",
        ])
        let records = await analytics.all()
        #expect(records.count == 1)
        #expect(records[0].name == .aiError)
        #expect(Set(records[0].props.keys) == ["error_code", "model", "stage"])
        #expect(records[0].props["error_code"] == "401")
    }

    @Test("values are truncated to 64 characters")
    func truncation() async {
        let analytics = InMemoryAnalytics()
        let long = String(repeating: "长", count: 100)
        await analytics.log(.turnSent, props: ["model": long])
        let value = await analytics.all().first?.props["model"]
        #expect(value?.count == 64)
        #expect(value == String(repeating: "长", count: 64))
    }

    @Test("events keep write order and carry schema version")
    func ordering() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.appOpen, props: [:])
        await analytics.log(.sessionStart, props: ["mode": "demo"])
        let records = await analytics.all()
        #expect(records.map(\.name) == [.appOpen, .sessionStart])
        #expect(records.allSatisfy { $0.schemaVersion == 1 })
        #expect(records[0].props.isEmpty)
    }

    @Test("unknown keys only produce an empty prop bag")
    func allUnknown() async {
        let analytics = InMemoryAnalytics()
        await analytics.log(.exportDone, props: ["content": "整段对话"])
        #expect(await analytics.all().first?.props.isEmpty == true)
    }
}

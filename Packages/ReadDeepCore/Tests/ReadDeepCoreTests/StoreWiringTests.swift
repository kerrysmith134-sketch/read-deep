import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.3.md §5 — store wiring on the real Core Data store.
//
// The v0.2 suite proves the store works inside one process. v0.3 is about what
// survives the app being killed: a temporary on-disk SQLite file is written
// through the repository protocols, the store is released, and a fresh store is
// opened on the same file.
//
// Covered here:
// - shelf entries + statuses, sessions + turns, coach notes, card + version +
//   bookID, and per-book filtering after a reopen;
// - the two-active-reading limit is still enforced after a reopen;
// - a soft-deleted card stays out of `cards(nil)` while drafts and versions
//   keep working;
// - the store really wrote a SQLite file at the URL it was handed.
// =============================================================================

@Suite("ReadDeepStore on-disk wiring")
struct StoreOnDiskWiringTests {
    @Test("shelf, sessions and coach notes survive a reopen")
    func shelfSessionNotesSurviveReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let readingBook = BookSnapshot(
            title: "在读之书",
            author: "作者甲",
            genre: .literature,
            subgenre: "fiction"
        )
        let queuedBook = BookSnapshot(title: "想读之书", author: "作者乙", genre: .science)
        let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .theme)
        let notes = [
            CoachNoteSnapshot(text: "别讲书"),
            CoachNoteSnapshot(text: "多给时间", enabled: false),
            CoachNoteSnapshot(text: "只问一个问题"),
        ]

        let seed = try await withOnDiskStore(database) { store -> (SessionSnapshot, [TurnSnapshot], [ShelfEntrySnapshot]) in
            let reading = try await store.add(readingBook)
            _ = try await store.add(queuedBook)
            try await store.setStatus(entryID: reading.id, status: .reading)

            let session = try await store.createSession(
                bookID: readingBook.id,
                goal: "读懂第三章",
                profile: profile
            )
            let turns = [
                TurnSnapshot(role: .user, content: "我的复述", stage: .retell),
                TurnSnapshot(role: .assistant, content: "我听到你说的了", stage: .retell),
                TurnSnapshot(role: .user, content: "再想想主角的动机", stage: .clarify),
            ]
            for turn in turns {
                try await store.append(turn, to: session.id)
            }
            try await store.advanceStage(.clarify, for: session.id)
            try await store.finish(sessionID: session.id)
            for note in notes {
                try await store.save(note)
            }
            return (session, turns, try await store.entries())
        }

        let (session, turns, entriesBefore) = seed
        #expect(entriesBefore.count == 2)

        try await withOnDiskStore(database) { store in
            let entries = try await store.entries()
            #expect(entries.count == 2)
            #expect(Set(entries.map(\.book.id)) == Set([readingBook.id, queuedBook.id]))

            let reading = try #require(entries.first { $0.book.id == readingBook.id })
            #expect(reading.status == .reading)
            #expect(reading.book.title == "在读之书")
            #expect(reading.book.author == "作者甲")
            #expect(reading.book.genre == .literature)
            #expect(reading.book.subgenre == "fiction")
            #expect(entries.first { $0.book.id == queuedBook.id }?.status == .wantToRead)

            let maybeSession = try await store.session(id: session.id)
            let reloaded = try #require(maybeSession)
            #expect(reloaded.bookID == readingBook.id)
            #expect(reloaded.goal == "读懂第三章")
            #expect(reloaded.profile == profile)
            #expect(reloaded.stage == .clarify)
            #expect(reloaded.turnCount == 3)
            #expect(reloaded.isFinished)

            let reloadedTurns = try await store.turns(in: session.id)
            #expect(reloadedTurns.map(\.id) == turns.map(\.id))
            #expect(reloadedTurns.map(\.content) == turns.map(\.content))
            #expect(reloadedTurns.map(\.role) == turns.map(\.role))
            #expect(reloadedTurns.map(\.stage) == turns.map(\.stage))

            let reloadedNotes = try await store.notes()
            #expect(reloadedNotes.count == 3)
            #expect(Set(reloadedNotes.map(\.text)) == Set(notes.map(\.text)))
            #expect(reloadedNotes.first { $0.text == "多给时间" }?.enabled == false)

            // Writing after a reopen must keep working, including deletion.
            try await store.remove(id: notes[0].id)
            #expect(try await store.notes().count == 2)
        }
    }

    @Test("card bookID, versions and per-book filtering survive a reopen")
    func cardsSurviveReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let bookA = UUID()
        let bookB = UUID()

        let seed = try await withOnDiskStore(database) { store -> (CardSnapshot, CardSnapshot, CardSnapshot) in
            let draftA = makeBookCard(bookID: bookA, title: "甲书卡", judgment: "初判")
            try await store.saveDraft(draftA, sourceTurnIDs: [])
            let confirmedA = try await store.confirmDraft(cardID: draftA.id)

            var edited = confirmedA
            edited.judgment = "改判"
            let editedA = try await store.editCard(cardID: draftA.id, with: edited, deviceID: "device-a")

            let draftB = makeBookCard(bookID: bookB, title: "乙书卡")
            try await store.saveDraft(draftB, sourceTurnIDs: [])
            let confirmedB = try await store.confirmDraft(cardID: draftB.id)

            let pending = makeBookCard(bookID: bookA, title: "甲书草稿")
            try await store.saveDraft(pending, sourceTurnIDs: [])
            return (editedA, confirmedB, pending)
        }

        let (editedA, confirmedB, pending) = seed

        try await withOnDiskStore(database) { store in
            let all = try await store.cards(bookID: nil)
            #expect(all.count == 2)
            #expect(Set(all.map(\.id)) == Set([editedA.id, confirmedB.id]))

            let forA = try await store.cards(bookID: bookA)
            #expect(forA.map(\.id) == [editedA.id])
            #expect(forA.first?.bookID == bookA)
            #expect(forA.first?.judgment == "改判")
            #expect(forA.first?.version == 2)

            let forB = try await store.cards(bookID: bookB)
            #expect(forB.map(\.id) == [confirmedB.id])
            #expect(forB.first?.bookID == bookB)

            #expect(try await store.cards(bookID: UUID()).isEmpty)

            let drafts = try await store.drafts()
            #expect(drafts.map(\.id) == [pending.id])
            #expect(drafts.first?.bookID == bookA)

            let versions = try await store.versions(of: editedA.id)
            #expect(versions.map(\.snapshot.version) == [1, 2])
            #expect(versions.map(\.snapshot.bookID) == [bookA, bookA])
            #expect(versions.map(\.snapshot.judgment) == ["初判", "改判"])
            #expect(versions.first?.parentVersionID == nil)
            #expect(versions.last?.parentVersionID == versions.first?.id)
            #expect(versions.last?.deviceID == "device-a")
        }
    }

    @Test("the two-active-reading limit is still enforced after a reopen")
    func readingLimitSurvivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let entries = try await withOnDiskStore(database) { store -> [ShelfEntrySnapshot] in
            let first = try await store.add(BookSnapshot(title: "一"))
            let second = try await store.add(BookSnapshot(title: "二"))
            let third = try await store.add(BookSnapshot(title: "三"))
            try await store.setStatus(entryID: first.id, status: .reading)
            try await store.setStatus(entryID: second.id, status: .reading)
            return [first, second, third]
        }
        let third = try #require(entries.last)

        try await withOnDiskStore(database) { store in
            #expect(try await store.entries().filter { $0.status == .reading }.count == 2)
            #expect(try await store.entries().first { $0.id == third.id }?.status == .wantToRead)

            await #expect(throws: ShelfError.activeReadingLimitReached(limit: 2)) {
                try await store.setStatus(entryID: third.id, status: .reading)
            }

            // The rejected write must not have landed either.
            #expect(try await store.entries().filter { $0.status == .reading }.count == 2)
            #expect(try await store.entries().first { $0.id == third.id }?.status == .wantToRead)

            // Freeing a slot after the reopen still works.
            let first = try #require(entries.first)
            try await store.setStatus(entryID: first.id, status: .finished)
            try await store.setStatus(entryID: third.id, status: .reading)
            #expect(try await store.entries().filter { $0.status == .reading }.count == 2)
        }
    }

    @Test("a soft delete survives a reopen and leaves drafts and versions intact")
    func softDeleteSurvivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let bookID = UUID()

        let seed = try await withOnDiskStore(database) { store -> (CardSnapshot, CardSnapshot) in
            let card = makeBookCard(bookID: bookID, title: "会被删掉的卡")
            try await store.saveDraft(card, sourceTurnIDs: [])
            var confirmed = try await store.confirmDraft(cardID: card.id)
            confirmed.judgment = "改判"
            _ = try await store.editCard(cardID: card.id, with: confirmed, deviceID: "device-a")

            let draft = makeBookCard(bookID: bookID, title: "留下的草稿")
            try await store.saveDraft(draft, sourceTurnIDs: [])

            try await store.deleteCard(cardID: card.id)
            try await store.deleteCard(cardID: card.id) // idempotent
            return (confirmed, draft)
        }
        let (deleted, draft) = seed

        try await withOnDiskStore(database) { store in
            #expect(try await store.cards(bookID: nil).isEmpty)
            #expect(try await store.cards(bookID: bookID).isEmpty)

            let drafts = try await store.drafts()
            #expect(drafts.map(\.id) == [draft.id])
            #expect(drafts.first?.bookID == bookID)

            let versions = try await store.versions(of: deleted.id)
            #expect(versions.count == 2)
            #expect(versions.map(\.snapshot.bookID) == [bookID, bookID])

            // A draft confirmed after the reopen still lands under its book.
            let confirmed = try await store.confirmDraft(cardID: draft.id)
            #expect(confirmed.bookID == bookID)
            #expect(try await store.cards(bookID: bookID).map(\.id) == [draft.id])
            #expect(try await store.cards(bookID: nil).map(\.id) == [draft.id])
        }
    }

    @Test("the on-disk store writes a SQLite file at the given URL")
    func writesFileAtURL() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            _ = try await store.add(BookSnapshot(title: "落盘之书"))
        }

        #expect(FileManager.default.fileExists(atPath: database.path))
        let attributes = try FileManager.default.attributesOfItem(atPath: database.path)
        let size = try #require(attributes[.size] as? NSNumber)
        #expect(size.intValue > 0)
    }
}

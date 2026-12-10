import CoreData
import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/ReadDeepStore")
struct ReadDeepStoreTests {
    private func memoryStore() async throws -> ReadDeepStore {
        try await ReadDeepStore(mode: .inMemory)
    }

    private let book = BookSnapshot(title: "三体", author: "刘慈欣", genre: .science)
    private var profile: ProfileContext { ProfileContext(genre: .science, subgenre: "any", mode: .method) }

    @Test("the programmatic model covers the required entities and inverse relationships")
    func modelShape() {
        let model = ReadDeepModel.make()
        let names = Set(model.entities.compactMap(\.name))
        for required in ["Book", "ShelfEntry", "ReadingSession", "Turn", "ThoughtCard", "CardVersion"] {
            #expect(names.contains(required), "\(required)")
        }
        for entity in model.entities {
            let entityName = entity.name ?? "?"
            for relationship in entity.relationshipsByName.values {
                #expect(relationship.inverseRelationship != nil, "\(entityName).\(relationship.name)")
            }
        }
    }

    @Test("shelf add, duplicate add and the two-book limit")
    func shelf() async throws {
        let store = try await memoryStore()
        let first = try await store.add(book)
        #expect(first.status == .wantToRead)
        let duplicate = try await store.add(book)
        #expect(duplicate.id == first.id)
        #expect(try await store.entries().count == 1)

        let second = try await store.add(BookSnapshot(title: "活着"))
        let third = try await store.add(BookSnapshot(title: "人类简史"))
        try await store.setStatus(entryID: first.id, status: .reading)
        try await store.setStatus(entryID: second.id, status: .reading)
        do {
            try await store.setStatus(entryID: third.id, status: .reading)
            Issue.record("expected the reading limit to fire")
        } catch let error as ShelfError {
            #expect(error == .activeReadingLimitReached(limit: 2))
        }
        try await store.setStatus(entryID: first.id, status: .finished)
        try await store.setStatus(entryID: third.id, status: .reading)
        #expect(try await store.entries().filter { $0.status == .reading }.count == 2)
    }

    @Test("unknown shelf entries throw and removal works")
    func shelfRemoval() async throws {
        let store = try await memoryStore()
        let entry = try await store.add(book)
        try await store.remove(entryID: entry.id)
        #expect(try await store.entries().isEmpty)
        let missing = UUID()
        do {
            try await store.setStatus(entryID: missing, status: .reading)
            Issue.record("expected entryNotFound")
        } catch let error as ShelfError {
            #expect(error == .entryNotFound(missing))
        }
    }

    @Test("sessions persist turns in order and advance stage")
    func session() async throws {
        let store = try await memoryStore()
        let session = try await store.createSession(bookID: book.id, goal: "弄清方法", profile: profile)
        #expect(session.stage == .retell)
        #expect(session.turnCount == 0)

        let first = Fixtures.userTurn("先说一句")
        let second = Fixtures.assistantTurn("再问一句")
        try await store.append(first, to: session.id)
        try await store.append(second, to: session.id)
        #expect(try await store.turns(in: session.id).map(\.content) == ["先说一句", "再问一句"])
        #expect(try await store.session(id: session.id)?.turnCount == 2)

        try await store.advanceStage(.reason, for: session.id)
        #expect(try await store.session(id: session.id)?.stage == .reason)
        try await store.finish(sessionID: session.id)
        #expect(try await store.session(id: session.id)?.isFinished == true)
        #expect(try await store.session(id: UUID()) == nil)
    }

    @Test("drafts, confirmation, versions and soft delete")
    func cards() async throws {
        let store = try await memoryStore()
        let card = CardSnapshot(
            title: "方法可靠吗",
            expression: "样本可能有问题",
            judgment: "样本代表性不足",
            evidence: "只找了大学生",
            openQuestion: "换成工人还成立吗",
            transfer: "我看报告先看样本"
        )
        try await store.saveDraft(card, sourceTurnIDs: [UUID()])
        #expect(try await store.drafts().map(\.id) == [card.id])
        #expect(try await store.cards(bookID: nil).isEmpty)

        let confirmed = try await store.confirmDraft(cardID: card.id)
        #expect(confirmed.version == 1)
        #expect(try await store.drafts().isEmpty)
        #expect(try await store.versions(of: card.id).count == 1)

        var edited = confirmed
        edited.judgment = "样本不足，但结论方向可能仍成立"
        let updated = try await store.editCard(cardID: card.id, with: edited, deviceID: "phone")
        #expect(updated.version == 2)
        let versions = try await store.versions(of: card.id)
        #expect(versions.count == 2)
        #expect(versions[1].parentVersionID == versions[0].id)
        #expect(versions[0].snapshot.judgment == "样本代表性不足")
        #expect(versions[1].snapshot.judgment == "样本不足，但结论方向可能仍成立")

        try await store.review(cardID: card.id, versionID: versions[1].id, stance: .changed, note: "看法变了")
        #expect(try await store.cards(bookID: nil).first?.version == 2)

        try await store.deleteCard(cardID: card.id)
        #expect(try await store.cards(bookID: nil).isEmpty)
        #expect(try await store.versions(of: card.id).count == 2)
    }

    @Test("confirming a missing draft throws")
    func confirmMissing() async throws {
        let store = try await memoryStore()
        do {
            _ = try await store.confirmDraft(cardID: UUID())
            Issue.record("expected an error")
        } catch {
            #expect(error is CoreError)
        }
    }

    @Test("coach notes persist and can be removed")
    func coachNotes() async throws {
        let store = try await memoryStore()
        let note = CoachNoteSnapshot(text: "别急着给结论")
        try await store.save(note)
        #expect(try await store.notes() == [note])

        var updated = note
        updated.text = "先问依据"
        updated.enabled = false
        try await store.save(updated)
        #expect(try await store.notes() == [updated])

        try await store.remove(id: note.id)
        #expect(try await store.notes().isEmpty)
    }

    @Test("on-disk stores survive a reopen")
    func onDisk() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("readdeep-store-\(UUID().uuidString).sqlite")
        defer {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(
                    at: URL(fileURLWithPath: url.path + suffix)
                )
            }
        }

        do {
            let store = try await ReadDeepStore(mode: .onDisk(url: url))
            _ = try await store.add(book)
        }
        #expect(FileManager.default.fileExists(atPath: url.path))

        let reopened = try await ReadDeepStore(mode: .onDisk(url: url))
        let entries = try await reopened.entries()
        #expect(entries.count == 1)
        #expect(entries.first?.book.title == "三体")
    }
}

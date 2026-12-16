import Foundation

/// In-memory shelf for the demo. Implements the frozen `ShelfRepository`
/// protocol and adds two demo-only helpers (status-at-add and progress).
actor DemoShelfRepository: ShelfRepository {
    private var entries: [ShelfEntrySnapshot] = []
    private var chapterTitlesByBook: [UUID: [String]] = [:]

    // MARK: Core protocol

    func entries() async throws -> [ShelfEntrySnapshot] {
        entries
    }

    func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot {
        try add(book, status: .wantToRead)
    }

    func setStatus(entryID: UUID, status: ShelfStatus) async throws {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        if status == .reading, entries[index].status != .reading, readingCount >= 2 {
            throw ShelfError.activeReadingLimitReached(limit: 2)
        }
        entries[index].status = status
        if status == .reading {
            entries[index].lastOpenedAt = .now
        }
    }

    func remove(entryID: UUID) async throws {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        entries.remove(at: index)
    }

    func chapterTitles(for bookID: UUID) async throws -> [String]? {
        chapterTitlesByBook[bookID]
    }

    func setChapterTitles(_ titles: [String], for bookID: UUID) async throws {
        chapterTitlesByBook[bookID] = titles
    }

    func eraseAllBooks() async throws {
        entries.removeAll()
        chapterTitlesByBook.removeAll()
    }

    // MARK: Demo helpers

    func add(_ book: BookSnapshot, status: ShelfStatus) throws -> ShelfEntrySnapshot {
        if let existing = entries.first(where: { $0.book.id == book.id }) {
            return existing
        }
        if status == .reading, readingCount >= 2 {
            throw ShelfError.activeReadingLimitReached(limit: 2)
        }
        let entry = ShelfEntrySnapshot(
            book: book,
            status: status,
            progressChapter: 0,
            lastOpenedAt: status == .reading ? .now : nil
        )
        entries.append(entry)
        return entry
    }

    func entry(id: UUID) -> ShelfEntrySnapshot? {
        entries.first { $0.id == id }
    }

    func advanceProgress(entryID: UUID) throws -> ShelfEntrySnapshot {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        let total = chapterTotal(for: entries[index].book)
        entries[index].progressChapter = min(entries[index].progressChapter + 1, total - 1)
        entries[index].lastOpenedAt = .now
        return entries[index]
    }

    func markFinished(entryID: UUID) throws -> ShelfEntrySnapshot {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        entries[index].status = .finished
        entries[index].progressChapter = max(
            entries[index].progressChapter,
            chapterTotal(for: entries[index].book) - 1
        )
        return entries[index]
    }

    func setProgress(entryID: UUID, chapter: Int) async throws {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        let total = chapterTotal(for: entries[index].book)
        entries[index].progressChapter = min(max(chapter, 0), total - 1)
    }

    func removeAll() {
        entries.removeAll()
        chapterTitlesByBook.removeAll()
    }

    private var readingCount: Int {
        entries.filter { $0.status == .reading }.count
    }

    private func chapterTotal(for book: BookSnapshot) -> Int {
        max(chapterTitlesByBook[book.id]?.count ?? DemoChapters.total(for: book), 1)
    }
}

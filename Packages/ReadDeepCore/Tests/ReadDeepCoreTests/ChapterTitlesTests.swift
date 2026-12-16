import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Reader-managed chapter titles")
struct ChapterTitlesTests {
    private func book(_ title: String) -> BookSnapshot {
        BookSnapshot(title: title, author: "作者")
    }

    @Test("unset is distinct from an intentionally empty chapter list")
    func unsetVsEmpty() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let book = book("书")
        _ = try await store.add(book)

        #expect(try await store.chapterTitles(for: book.id) == nil)
        try await store.setChapterTitles([], for: book.id)
        #expect(try await store.chapterTitles(for: book.id) == [])
        try await store.setChapterTitles(["一", "二"], for: book.id)
        #expect(try await store.chapterTitles(for: book.id) == ["一", "二"])
    }

    @Test("chapter titles are per book")
    func perBook() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let a = book("A")
        let b = book("B")
        _ = try await store.add(a)
        _ = try await store.add(b)
        try await store.setChapterTitles(["A1"], for: a.id)
        #expect(try await store.chapterTitles(for: b.id) == nil)
        #expect(try await store.chapterTitles(for: a.id) == ["A1"])
    }

    @Test("chapter titles survive a store reopen")
    func survivesReopen() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let book = book("重开的书")

        try await withOnDiskStore(database) { store in
            _ = try await store.add(book)
            try await store.setChapterTitles(["序", "第一章"], for: book.id)
        }
        try await withOnDiskStore(database) { store in
            let titles = try await store.chapterTitles(for: book.id)
            #expect(titles == ["序", "第一章"])
        }
    }

    @Test("eraseAllBooks removes books, entries and their chapter JSON")
    func eraseAllBooksClearsEverything() async throws {
        let store = try await ReadDeepStore(mode: .inMemory)
        let first = book("会被清掉")
        _ = try await store.add(first)
        try await store.setChapterTitles(["旧章"], for: first.id)

        try await store.eraseAllBooks()
        #expect(try await store.entries().isEmpty)
        #expect(try await store.chapterTitles(for: first.id) == nil)

        // Re-adding starts from a clean book row (no old chapter JSON).
        _ = try await store.add(BookSnapshot(id: first.id, title: "会被清掉"))
        #expect(try await store.chapterTitles(for: first.id) == nil)
    }

    @Test("in-memory shelf stores chapters and clears them with eraseAllBooks")
    func inMemoryChapters() async throws {
        let shelf = InMemoryShelfRepository()
        let first = book("内存书")
        _ = try await shelf.add(first)
        #expect(try await shelf.chapterTitles(for: first.id) == nil)
        try await shelf.setChapterTitles(["甲"], for: first.id)
        #expect(try await shelf.chapterTitles(for: first.id) == ["甲"])
        try await shelf.eraseAllBooks()
        #expect(try await shelf.entries().isEmpty)
        #expect(try await shelf.chapterTitles(for: first.id) == nil)
    }
}

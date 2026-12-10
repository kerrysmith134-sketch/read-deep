import Foundation
@testable import ReadDeepCore

// =============================================================================
// Fixtures for the v0.3 persistence contract (SPEC-v0.3.md §1).
//
// Nothing here encodes an assumption taken from the backend implementation:
// cards are built through the public `CardSnapshot` initializer, and book ids
// are plain UUIDs the tests generate themselves.
// =============================================================================

/// A fully populated card, optionally tied to a book.
///
/// Every field is distinct so a mapping that swaps or drops one is caught.
func makeBookCard(
    bookID: UUID?,
    title: String = "卡片",
    expression: String = "我的表达",
    judgment: String = "我的判断",
    evidence: String = "我的依据",
    openQuestion: String = "我的疑问",
    transfer: String = "现实迁移",
    version: Int = 1
) -> CardSnapshot {
    CardSnapshot(
        title: title,
        expression: expression,
        judgment: judgment,
        evidence: evidence,
        openQuestion: openQuestion,
        transfer: transfer,
        version: version,
        bookID: bookID
    )
}

/// A directory + SQLite URL pair under the system temporary directory.
///
/// One directory per test keeps on-disk cases from ever sharing state; the
/// caller removes it in a `defer`.
func makeTemporaryStoreDirectory() throws -> (directory: URL, database: URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ReadDeepStore-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return (directory, directory.appendingPathComponent("readdeep.sqlite"))
}

/// Runs `body` against a store opened on `database`, then releases it so the
/// next call reopens the same file from scratch.
///
/// `ReadDeepStore` is an actor and exposes no `close`, so the release has to be
/// an explicit ARC drop; that is exactly what the `nil` assignment does.
func withOnDiskStore<T>(
    _ database: URL,
    _ body: (ReadDeepStore) async throws -> T
) async throws -> T {
    var store: ReadDeepStore? = try await ReadDeepStore(mode: .onDisk(url: database))
    do {
        let value = try await body(store!)
        store = nil
        return value
    } catch {
        store = nil
        throw error
    }
}

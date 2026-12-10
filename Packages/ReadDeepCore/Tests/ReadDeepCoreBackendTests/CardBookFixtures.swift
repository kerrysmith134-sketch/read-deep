import Foundation

@testable import ReadDeepCore

// =============================================================================
// Shared values for the book-association suites (SPEC v0.3 §3).
//
// `CardSnapshot.bookID` is the contract; the two storage implementations must
// agree on it:
//
//   - a card keeps its book through draft → confirm → edit → versions;
//   - a nil book on a later write never erases an existing book;
//   - `cards(nil)` is every confirmed, undeleted card;
//   - `cards(bookID:)` is exactly that book's cards;
//   - cards written before the field existed (nil) stay out of book filters.
// =============================================================================

enum CardBookFixtures {
    static let firstBookID = UUID()
    static let secondBookID = UUID()
    /// A book that never has a card, used to prove a filter is not a no-op.
    static let absentBookID = UUID()

    static func card(
        _ title: String,
        bookID: UUID?,
        judgment: String = "判断"
    ) -> CardSnapshot {
        CardSnapshot(
            title: title,
            expression: "我的表达：\(title)",
            judgment: judgment,
            evidence: "依据",
            openQuestion: "疑问",
            transfer: "迁移",
            bookID: bookID
        )
    }
}

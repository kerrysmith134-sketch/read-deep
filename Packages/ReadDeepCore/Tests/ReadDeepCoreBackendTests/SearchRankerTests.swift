import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/SearchRanker")
struct SearchRankerTests {
    let ranker = SearchRanker()

    private func book(
        _ title: String,
        pinyin: String? = nil,
        initials: String? = nil,
        hot: Double = 0
    ) -> BookSnapshot {
        BookSnapshot(title: title, pinyin: pinyin, pinyinInitials: initials, hotScore: hot)
    }

    @Test("empty query returns hot books in descending order")
    func emptyQuery() {
        let books = [book("A", hot: 1), book("B", hot: 3), book("C", hot: 2)]
        #expect(ranker.rank(books, query: "").map(\.title) == ["B", "C", "A"])
        #expect(ranker.rank(books, query: "   ").map(\.title) == ["B", "C", "A"])
        #expect(ranker.rank(books, query: "").count == 3)
    }

    @Test("empty query honours the limit")
    func emptyQueryLimit() {
        let books = (0..<5).map { book("书\($0)", hot: Double($0)) }
        #expect(ranker.rank(books, query: "", limit: 2).map(\.title) == ["书4", "书3"])
        #expect(ranker.rank(books, query: "", limit: 0).isEmpty)
    }

    @Test("five tiers outrank hot scores")
    func tierOrdering() {
        let books = [
            book("关于 san 的事", hot: 1000),                  // tier 4 (contains)
            book("四体", pinyin: "siti", initials: "san", hot: 3), // tier 3 (initials)
            book("三体", pinyin: "santi", hot: 2),             // tier 2 (pinyin)
            book("santi", hot: 1),                              // tier 1 (title prefix)
            book("san", hot: 0),                                // tier 0 (exact)
        ]
        let titles = ranker.rank(books, query: "san").map(\.title)
        #expect(titles == ["san", "santi", "三体", "四体", "关于 san 的事"])
    }

    @Test("matching is normalized for case, whitespace and punctuation")
    func normalization() {
        let books = [
            book("人类简史：从动物到上帝", pinyin: "renleijianshi", initials: "rljs"),
        ]
        #expect(ranker.rank(books, query: "人类 简史").count == 1)
        #expect(ranker.rank(books, query: "人类简史：").count == 1)
        #expect(ranker.rank(books, query: "《人类简史》").count == 1)
        #expect(ranker.rank(books, query: " 人类简史 ").count == 1)
        #expect(ranker.rank(books, query: "renlei")
            .count == 1)
        #expect(ranker.rank(books, query: "renlei jianshi").count == 1)
        #expect(ranker.rank(books, query: "RLJS").count == 1)
    }

    @Test("exact title beats prefix")
    func exactVersusPrefix() {
        let books = [
            book("三体", hot: 0),
            book("三体2", hot: 999),
        ]
        #expect(ranker.rank(books, query: "三体").map(\.title) == ["三体", "三体2"])
    }

    @Test("same tier sorts by hot score then title")
    func tieBreaking() {
        let books = [
            book("三体二", pinyin: "santi2", hot: 10),
            book("三体一", pinyin: "santi1", hot: 20),
            book("三体三", pinyin: "santi3", hot: 20),
        ]
        let titles = ranker.rank(books, query: "san").map(\.title)
        // Both 20-hot books are tier 2; title ascending puts 三体一 before 三体三.
        #expect(titles == ["三体一", "三体三", "三体二"])
    }

    @Test("non-matching books are excluded")
    func excludes() {
        let books = [book("三体"), book("活着")]
        #expect(ranker.rank(books, query: "历史").isEmpty)
    }

    @Test("nil pinyin and initials are skipped without crashing")
    func nilPinyin() {
        let books = [book("Sapiens")]
        #expect(ranker.rank(books, query: "sap").count == 1)
        #expect(ranker.rank(books, query: "renlei").isEmpty)
    }

    @Test("limit caps ranked results")
    func limit() {
        let books = (0..<6).map { book("三体\($0)", hot: Double($0)) }
        #expect(ranker.rank(books, query: "三体", limit: 3).count == 3)
        #expect(ranker.rank(books, query: "三体", limit: 100).count == 6)
    }

    @Test("query shorter than every candidate still matches by containment")
    func containment() {
        let books = [book("活着")]
        #expect(ranker.rank(books, query: "活").map(\.title) == ["活着"])
    }

    @Test("ranking is deterministic")
    func deterministic() {
        let books = [book("A", hot: 1), book("B", hot: 1), book("C", hot: 1)]
        #expect(ranker.rank(books, query: "").map(\.title) == ranker.rank(books, query: "").map(\.title))
    }
}

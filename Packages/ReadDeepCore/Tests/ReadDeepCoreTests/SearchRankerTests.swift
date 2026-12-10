import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.8 — SearchRanker.rank
//
// Normalize: lowercase, strip all whitespace and punctuation
// (，。、·：:；;！!？?（）()【】[]《》<>""''"").
// Empty query -> hotScore descending.
// Per book, the lowest matching tier wins:
//   0 exact title, 1 title prefix, 2 pinyin prefix, 3 initials prefix,
//   4 title contains; no match -> excluded.
// Same tier: hotScore descending, then title ascending. Return first `limit`.
// =============================================================================

@Suite("SearchRanker")
struct SearchRankerTests {
    private let ranker = SearchRanker()

    private func book(
        _ title: String,
        pinyin: String? = nil,
        initials: String? = nil,
        hot: Double = 0
    ) -> BookSnapshot {
        BookSnapshot(
            title: title,
            pinyin: pinyin,
            pinyinInitials: initials,
            hotScore: hot
        )
    }

    private func titles(_ books: [BookSnapshot]) -> [String] {
        books.map(\.title)
    }

    // MARK: - Empty query

    @Test("an empty query returns books ordered by hotScore")
    func emptyQueryByHotScore() {
        let books = [book("A", hot: 1), book("B", hot: 5), book("C", hot: 3)]
        #expect(titles(ranker.rank(books, query: "")) == ["B", "C", "A"])
    }

    @Test("a whitespace-only query also counts as empty")
    func whitespaceQueryByHotScore() {
        let books = [book("A", hot: 1), book("B", hot: 5)]
        #expect(titles(ranker.rank(books, query: "   ")) == ["B", "A"])
    }

    @Test("the empty query honours the limit")
    func emptyQueryLimit() {
        let books = [book("A", hot: 1), book("B", hot: 5), book("C", hot: 3)]
        #expect(titles(ranker.rank(books, query: "", limit: 2)) == ["B", "C"])
    }

    @Test("an empty catalog returns nothing")
    func emptyCatalog() {
        #expect(ranker.rank([], query: "任何").isEmpty)
        #expect(ranker.rank([], query: "").isEmpty)
    }

    // MARK: - Five tiers

    @Test("exact title beats prefix beats contains")
    func titleTiers() {
        let exact = book("三体", hot: 1)
        let prefix = book("三体II", hot: 100)
        let contains = book("我的三体笔记", hot: 999)
        let books = [contains, prefix, exact]
        #expect(titles(ranker.rank(books, query: "三体")) == ["三体", "三体II", "我的三体笔记"])
    }

    @Test("the five tiers rank in the documented order regardless of hotScore")
    func allFiveTiers() {
        let exact = book("san", hot: 1)
        let titlePrefix = book("santi", hot: 2)
        let pinyinPrefix = book("活着", pinyin: "santi", hot: 3)
        let initialsPrefix = book("无关", pinyin: "huozhe", initials: "sanz", hot: 4)
        let contains = book("xxsanxx", hot: 5)
        let books = [contains, initialsPrefix, pinyinPrefix, titlePrefix, exact]
        #expect(titles(ranker.rank(books, query: "san")) == ["san", "santi", "活着", "无关", "xxsanxx"])
    }

    @Test("pinyin prefix matches Chinese titles")
    func pinyinPrefix() {
        let books = [book("活着", pinyin: "huozhe", initials: "hz"), book("三体", pinyin: "santi")]
        #expect(titles(ranker.rank(books, query: "huo")) == ["活着"])
    }

    @Test("pinyin initials match when the full pinyin does not prefix-match")
    func initialsPrefix() {
        let books = [
            book("许三观卖血记", pinyin: "xusanguanmaixueji", initials: "xsgmxj"),
            book("活着", pinyin: "huozhe", initials: "hz"),
        ]
        #expect(titles(ranker.rank(books, query: "xsg")) == ["许三观卖血记"])
    }

    @Test("title contains is the last-resort tier")
    func titleContains() {
        let books = [book("红楼梦"), book("三体")]
        #expect(titles(ranker.rank(books, query: "楼")) == ["红楼梦"])
    }

    // MARK: - Normalization

    @Test("queries are case-insensitive")
    func caseInsensitive() {
        let books = [book("San")]
        #expect(titles(ranker.rank(books, query: "SAN")) == ["San"])
    }

    @Test("punctuation is stripped from the query")
    func punctuationStripped() {
        let books = [book("三体")]
        #expect(titles(ranker.rank(books, query: "《三体》")) == ["三体"])
        #expect(titles(ranker.rank(books, query: "三体！")) == ["三体"])
        #expect(titles(ranker.rank(books, query: "（三体）")) == ["三体"])
    }

    @Test("whitespace inside the query is stripped")
    func whitespaceStripped() {
        let books = [book("三体")]
        #expect(titles(ranker.rank(books, query: " 三 体 ")) == ["三体"])
    }

    @Test("punctuation inside titles is stripped too")
    func titlePunctuationStripped() {
        let books = [book("三体·全集")]
        #expect(titles(ranker.rank(books, query: "三体全集")) == ["三体·全集"])
    }

    // MARK: - Same-tier ordering

    @Test("same tier sorts by hotScore descending, then title ascending")
    func sameTierOrdering() {
        let low = book("书A", hot: 1)
        let highB = book("书B", hot: 5)
        let highC = book("书C", hot: 5)
        let books = [low, highC, highB]
        #expect(titles(ranker.rank(books, query: "书")) == ["书B", "书C", "书A"])
    }

    @Test("a book matching several tiers is returned once, at its best tier")
    func noDuplicateResults() {
        let books = [book("三体")]
        let result = ranker.rank(books, query: "三体")
        #expect(result.count == 1)
        #expect(result.first?.id == books[0].id)
    }

    // MARK: - Exclusion and limit

    @Test("books that do not match any tier are excluded")
    func nonMatchingExcluded() {
        let books = [book("三体", pinyin: "santi"), book("活着", pinyin: "huozhe")]
        #expect(ranker.rank(books, query: "zzz").isEmpty)
    }

    @Test("books without pinyin metadata cannot match pinyin tiers")
    func missingPinyinExcluded() {
        let books = [book("三体")]
        #expect(ranker.rank(books, query: "santi").isEmpty)
    }

    @Test("the limit truncates the ranked result")
    func limit() {
        let books = (1...5).map { book("读书笔记\($0)", hot: Double($0)) }
        let result = ranker.rank(books, query: "读书", limit: 2)
        #expect(result.count == 2)
    }

    @Test("a limit of zero returns nothing")
    func zeroLimit() {
        let books = [book("三体", hot: 1)]
        #expect(ranker.rank(books, query: "三体", limit: 0).isEmpty)
    }

    @Test("every returned book genuinely matches the query")
    func resultsActuallyMatch() {
        let books = [
            book("三体", pinyin: "santi"),
            book("活着", pinyin: "huozhe"),
            book("三体II", pinyin: "santier"),
        ]
        let result = ranker.rank(books, query: "三体")
        #expect(result.map(\.title) == ["三体", "三体II"])
    }
}

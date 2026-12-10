import Foundation

/// Local demo catalog: the 36 bundled books as Core `BookSnapshot`s.
/// Ranking is the real `SearchRanker` (title / pinyin / initials tiers, hot
/// score for an empty query), not a local copy of those rules.
struct DemoCatalog: Sendable {
    let books: [BookSnapshot]

    private let ranker = SearchRanker()

    init(books: [BookSnapshot]) {
        self.books = books
    }

    static func bundled() -> DemoCatalog {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(CatalogFile.self, from: data) else {
            return DemoCatalog(books: fallbackBooks)
        }
        let books = file.books.compactMap { record -> BookSnapshot? in
            guard let genre = GenreProfile(rawValue: record.genre) else { return nil }
            let id = UUID(uuidString: record.id) ?? UUID()
            return BookSnapshot(
                id: id,
                title: record.title,
                author: record.author,
                genre: genre,
                subgenre: record.subgenre,
                pinyin: record.pinyin,
                pinyinInitials: record.pinyinInitials,
                hotScore: record.hotScore
            )
        }
        return DemoCatalog(books: books.isEmpty ? fallbackBooks : books)
    }

    func book(id: UUID) -> BookSnapshot? {
        books.first { $0.id == id }
    }

    func book(titled title: String) -> BookSnapshot? {
        books.first { $0.title == title }
    }

    func search(_ query: String, limit: Int = 40) -> [BookSnapshot] {
        ranker.rank(books, query: query, limit: limit)
    }

    // MARK: - Decoding

    private struct CatalogFile: Decodable {
        var version: Int
        var books: [Record]
    }

    private struct Record: Decodable {
        var id: String
        var title: String
        var author: String
        var genre: String
        var subgenre: String?
        var pinyin: String?
        var pinyinInitials: String?
        var hotScore: Double
    }

    /// If catalog.json is ever missing from the bundle the app still opens.
    private static let fallbackBooks: [BookSnapshot] = [
        BookSnapshot(title: "乡土中国", author: "费孝通", genre: .practical, subgenre: "社会学",
                     pinyin: "xiangtuzhongguo", pinyinInitials: "xtzg", hotScore: 98),
        BookSnapshot(title: "活着", author: "余华", genre: .literature, subgenre: "当代小说",
                     pinyin: "huozhe", pinyinInitials: "hz", hotScore: 96),
        BookSnapshot(title: "三体", author: "刘慈欣", genre: .literature, subgenre: "科幻",
                     pinyin: "santi", pinyinInitials: "st", hotScore: 94),
        BookSnapshot(title: "置身事内", author: "兰小欢", genre: .practical, subgenre: "经济学",
                     pinyin: "zhishenshinei", pinyinInitials: "zssn", hotScore: 90)
    ]
}

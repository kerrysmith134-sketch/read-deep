import Foundation

enum SampleData {
    static let now = Date()

    static func daysAgo(_ days: Double) -> Date {
        now.addingTimeInterval(-days * 86_400)
    }

    static let xiangtu = Book(
        title: "乡土中国",
        author: "费孝通",
        status: .reading,
        chapters: [
            Chapter(title: "乡土本色", cardCount: 1),
            Chapter(title: "文字下乡"),
            Chapter(title: "再论文字下乡"),
            Chapter(title: "差序格局", cardCount: 1),
            Chapter(title: "维系着私人的道德"),
            Chapter(title: "家族"),
            Chapter(title: "男女有别"),
            Chapter(title: "礼治秩序"),
            Chapter(title: "无讼"),
            Chapter(title: "无为政治"),
            Chapter(title: "长老统治"),
            Chapter(title: "血缘和地缘")
        ],
        currentChapter: 3,
        tone: .vermilion,
        year: "2012",
        isbn: "9787513521178",
        addedAt: daysAgo(26),
        lastOpenedAt: daysAgo(0.2)
    )

    static let huozhe = Book(
        title: "活着",
        author: "余华",
        status: .done,
        chapters: [
            Chapter(title: "家道中落"),
            Chapter(title: "被抓壮丁", cardCount: 1),
            Chapter(title: "回乡"),
            Chapter(title: "饥荒"),
            Chapter(title: "有庆之死", cardCount: 1),
            Chapter(title: "凤霞之死"),
            Chapter(title: "家珍"),
            Chapter(title: "苦根"),
            Chapter(title: "老牛"),
            Chapter(title: "讲述")
        ],
        currentChapter: 9,
        tone: .ink,
        year: "2012",
        isbn: "9787506365437",
        addedAt: daysAgo(40),
        lastOpenedAt: daysAgo(12)
    )

    static let santi = Book(
        title: "三体",
        author: "刘慈欣",
        status: .want,
        chapters: [
            Chapter(title: "科学边界"),
            Chapter(title: "台球"),
            Chapter(title: "射手与农场主"),
            Chapter(title: "三体游戏"),
            Chapter(title: "红岸基地"),
            Chapter(title: "宇宙闪烁")
        ],
        currentChapter: 0,
        tone: .slate,
        year: "2008",
        isbn: "9787536692930",
        addedAt: daysAgo(9),
        lastOpenedAt: daysAgo(9)
    )

    static let zhishen = Book(
        title: "置身事内",
        author: "兰小欢",
        status: .want,
        chapters: [
            Chapter(title: "地方政府的权力与事务"),
            Chapter(title: "财税与政府行为"),
            Chapter(title: "政府投融资与债务"),
            Chapter(title: "工业化中的政府角色"),
            Chapter(title: "城市化与不平衡"),
            Chapter(title: "债务与风险"),
            Chapter(title: "国内国际失衡"),
            Chapter(title: "总结")
        ],
        currentChapter: 0,
        tone: .ochre,
        year: "2021",
        addedAt: daysAgo(4),
        lastOpenedAt: daysAgo(4)
    )

    static var books: [Book] { [xiangtu, huozhe, santi, zhishen] }

    static var cards: [ThoughtCard] {
        [
            ThoughtCard(
                bookID: xiangtu.id,
                bookTitle: xiangtu.title,
                author: xiangtu.author,
                chapterTitle: "差序格局",
                createdAt: daysAgo(0.2),
                expression: "中国人的关系像水波纹，一圈圈推出去。",
                judgment: "关系比规则更能解释中国人的合作方式。",
                evidence: "我爸妈和我哥在最里圈；家里办事，先想到的是找熟人。",
                question: "这套逻辑在城市里还成立吗？",
                transfer: "",
                sources: [.expression: .speech, .judgment: .ai, .evidence: .user, .question: .user],
                stance: .agree
            ),
            ThoughtCard(
                bookID: huozhe.id,
                bookTitle: huozhe.title,
                author: huozhe.author,
                chapterTitle: "被抓壮丁",
                createdAt: daysAgo(1),
                expression: "他从战场上回来，只想着家珍和凤霞。",
                judgment: "福贵不是被命运打败，是被「活下去」本身撑着。",
                evidence: "他一路走回来，脚上全是血，脑子里只有一个念头：回家。",
                question: "如果家人都没了，他还为什么活？",
                transfer: "",
                sources: [.expression: .user, .judgment: .ai, .evidence: .user, .question: .user],
                stance: .unresolved
            ),
            ThoughtCard(
                bookID: xiangtu.id,
                bookTitle: xiangtu.title,
                author: xiangtu.author,
                chapterTitle: "乡土本色",
                createdAt: daysAgo(21),
                expression: "乡下人的「土」，是黏在土地上的意思。",
                judgment: "「土」不是贬义，是一种可靠的活法。",
                evidence: "我外婆一辈子没离开过村子，但她说的话最算数。",
                question: "",
                transfer: "做产品时，先想谁真的离不开它。",
                sources: [.expression: .speech, .judgment: .ai, .evidence: .user, .transfer: .edited],
                stance: .applied
            ),
            ThoughtCard(
                bookID: huozhe.id,
                bookTitle: huozhe.title,
                author: huozhe.author,
                chapterTitle: "有庆之死",
                createdAt: daysAgo(12),
                expression: "有庆死的时候，家珍没哭出声。",
                judgment: "苦难不是用来励志的，它只是发生了。",
                evidence: "余华写得很轻，轻得让人不敢往下翻。",
                question: "把苦难写得这么轻，是克制还是残忍？",
                transfer: "",
                sources: [.expression: .user, .judgment: .ai, .evidence: .user, .question: .ai],
                stance: .changed
            )
        ]
    }

    static let catalog: [CatalogBook] = [
        CatalogBook(title: "乡土中国", author: "费孝通", year: "2012", tone: .vermilion),
        CatalogBook(title: "活着", author: "余华", year: "2012", tone: .ink),
        CatalogBook(title: "三体", author: "刘慈欣", year: "2008", tone: .slate),
        CatalogBook(title: "置身事内", author: "兰小欢", year: "2021", tone: .ochre),
        CatalogBook(title: "红楼梦", author: "曹雪芹", year: "1791", tone: .clay),
        CatalogBook(title: "围城", author: "钱锺书", year: "1947", tone: .umber),
        CatalogBook(title: "我与地坛", author: "史铁生", year: "2002", tone: .pine),
        CatalogBook(title: "百年孤独", author: "加西亚·马尔克斯", year: "1967", tone: .slate),
        CatalogBook(title: "人类简史", author: "尤瓦尔·赫拉利", year: "2011", tone: .ochre),
        CatalogBook(title: "万历十五年", author: "黄仁宇", year: "1981", tone: .vermilion),
        CatalogBook(title: "刀锋", author: "毛姆", year: "1944", tone: .ink),
        CatalogBook(title: "也许你该找个人聊聊", author: "洛莉·戈特利布", year: "2019", tone: .clay)
    ]

    static let sessionOpening: [SessionMessage] = [
        SessionMessage(role: .companion, text: "这次读到什么，让你想停下来？"),
        SessionMessage(role: .reader, text: "差序格局。他说中国人的关系像水波纹，一圈圈推出去。"),
        SessionMessage(role: .companion, text: "如果不用书里的词，你会怎么向一个没读过的人解释「水波纹」？"),
        SessionMessage(role: .reader, text: "就是先看跟谁亲。越亲的人，越愿意为他破例。"),
        SessionMessage(role: .companion, text: "那你有没有见过，有人宁可守规则，也不给亲近的人破例？")
    ]

    static let followUps: [String] = [
        "那个「破例」的瞬间，你当时是什么感觉？",
        "如果对方不按这套亲近关系来，你会怎么理解？",
        "换一个你不熟的人，这件事还成立吗？",
        "你刚才用的那个词，换一种说法会是什么？",
        "有没有一个反例，让你犹豫过？"
    ]

    static let weekly = WeeklyReview(
        cardCount: 2,
        questions: [
            "关系为什么比规则更管用？",
            "人靠什么撑过失去？"
        ],
        recurring: [
            WeeklyThread(text: "「熟人」与「规则」的拉扯", source: "乡土中国 · 差序格局"),
            WeeklyThread(text: "人在极端处境里抓住的东西", source: "活着 · 被抓壮丁")
        ],
        unresolved: [
            "这套差序逻辑在城市里还成立吗？",
            "如果家人都没了，福贵为什么还活着？"
        ],
        changes: [
            WeeklyThread(text: "把「土」从贬义改成了「可靠」。", source: "乡土中国 · 乡土本色")
        ]
    )
}

struct CatalogBook: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var author: String
    var year: String
    var tone: CoverTone
}

struct WeeklyReview {
    var cardCount: Int
    var questions: [String]
    var recurring: [WeeklyThread]
    var unresolved: [String]
    var changes: [WeeklyThread]
}

struct WeeklyThread: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var source: String
}

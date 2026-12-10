import Foundation

struct SeedShelfEntry {
    var book: BookSnapshot
    var status: ShelfStatus
    var progress: Int
}

struct SeedCard {
    var card: CardSnapshot
    var meta: DemoCardMeta
}

/// One finished coaching session, seeded on first launch so the archive has a
/// real transcript behind the cards (SPEC v0.3 §4.2).
struct SeedSessionBundle {
    var book: BookSnapshot
    var goal: String
    var turns: [TurnSnapshot]
}

/// Demo fixtures. All content is original copy written for the demo; no book
/// text, no real API keys, no network.
enum DemoSeed {
    static func book(_ title: String, in catalog: DemoCatalog) -> BookSnapshot? {
        catalog.book(titled: title)
    }

    static func ago(_ days: Double) -> Date {
        Date().addingTimeInterval(-days * 86_400)
    }

    // MARK: Shelf

    static func shelfEntries(catalog: DemoCatalog) -> [SeedShelfEntry] {
        var result: [SeedShelfEntry] = []
        if let book = book("乡土中国", in: catalog) {
            result.append(SeedShelfEntry(book: book, status: .reading, progress: 3))
        }
        if let book = book("置身事内", in: catalog) {
            result.append(SeedShelfEntry(book: book, status: .reading, progress: 1))
        }
        if let book = book("活着", in: catalog) {
            result.append(SeedShelfEntry(book: book, status: .finished, progress: 9))
        }
        if let book = book("三体", in: catalog) {
            result.append(SeedShelfEntry(book: book, status: .wantToRead, progress: 0))
        }
        return result
    }

    // MARK: Cards

    /// SPEC v0.3 §4.2 seeds exactly two confirmed cards. The catalog carries
    /// four fixtures (two per book) so the archive/preview routes have a spare.
    static let confirmedCardSeedCount = 2

    static func confirmedCards(catalog: DemoCatalog) -> [SeedCard] {
        var cards: [SeedCard] = []

        if let book = book("乡土中国", in: catalog) {
            var card = CardSnapshot(
                id: uuid("C0000001-0000-4000-8000-000000000001"),
                expression: "中国人的关系像水波纹，一圈圈推出去，越推越薄。",
                judgment: "关系比规则更先被想到。",
                evidence: "我爸妈和我哥在最里圈；家里办事，先想到的是找熟人。",
                openQuestion: "这套逻辑在城市里还成立吗？",
                transfer: "",
                bookID: book.id
            )
            card.title = ""
            cards.append(SeedCard(
                card: card,
                meta: DemoCardMeta(
                    bookID: book.id,
                    bookTitle: book.title,
                    chapterTitle: "差序格局",
                    createdAt: ago(0.2),
                    sources: [
                        .expression: .speech,
                        .judgment: .ai,
                        .evidence: .user,
                        .openQuestion: .user
                    ],
                    stance: .agree,
                    reviewNote: nil,
                    lastReviewedAt: nil
                )
            ))
        }

        if let book = book("活着", in: catalog) {
            let card = CardSnapshot(
                id: uuid("C0000002-0000-4000-8000-000000000002"),
                expression: "他从战场上回来，只想着家珍和凤霞。",
                judgment: "福贵不是被命运打败，是被「活下去」本身撑着。",
                evidence: "他一路走回来，脚上全是血，脑子里只有一个念头：回家。",
                openQuestion: "如果家人都没了，他还为什么活？",
                transfer: "",
                bookID: book.id
            )
            cards.append(SeedCard(
                card: card,
                meta: DemoCardMeta(
                    bookID: book.id,
                    bookTitle: book.title,
                    chapterTitle: "被抓壮丁",
                    createdAt: ago(1),
                    sources: [
                        .expression: .user,
                        .judgment: .ai,
                        .evidence: .user,
                        .openQuestion: .user
                    ],
                    stance: .unclear,
                    reviewNote: nil,
                    lastReviewedAt: nil
                )
            ))
        }

        if let book = book("乡土中国", in: catalog) {
            let card = CardSnapshot(
                id: uuid("C0000003-0000-4000-8000-000000000003"),
                expression: "乡下人的「土」，是黏在土地上的意思。",
                judgment: "「土」不是贬义，是一种可靠的活法。",
                evidence: "我外婆一辈子没离开过村子，但她说的话最算数。",
                openQuestion: "",
                transfer: "做产品时，先想谁真的离不开它。",
                bookID: book.id
            )
            cards.append(SeedCard(
                card: card,
                meta: DemoCardMeta(
                    bookID: book.id,
                    bookTitle: book.title,
                    chapterTitle: "乡土本色",
                    createdAt: ago(21),
                    sources: [
                        .expression: .speech,
                        .judgment: .ai,
                        .evidence: .user,
                        .transfer: .edited
                    ],
                    stance: .applied,
                    reviewNote: nil,
                    lastReviewedAt: nil
                )
            ))
        }

        if let book = book("活着", in: catalog) {
            let card = CardSnapshot(
                id: uuid("C0000004-0000-4000-8000-000000000004"),
                expression: "有庆死的时候，家珍没哭出声。",
                judgment: "苦难不是用来励志的，它只是发生了。",
                evidence: "余华写得很轻，轻得让人不敢往下翻。",
                openQuestion: "把苦难写得这么轻，是克制还是残忍？",
                transfer: "",
                bookID: book.id
            )
            cards.append(SeedCard(
                card: card,
                meta: DemoCardMeta(
                    bookID: book.id,
                    bookTitle: book.title,
                    chapterTitle: "有庆之死",
                    createdAt: ago(12),
                    sources: [
                        .expression: .user,
                        .judgment: .ai,
                        .evidence: .user,
                        .openQuestion: .ai
                    ],
                    stance: .changed,
                    reviewNote: nil,
                    lastReviewedAt: nil
                )
            ))
        }

        return cards
    }

    static func pendingDraft(catalog: DemoCatalog) -> DraftBundle {
        let book = book("乡土中国", in: catalog)
        let card = CardSnapshot(
            id: uuid("D0000001-0000-4000-8000-000000000011"),
            expression: "家族那一章里，他说家是个绵续性的事业社群。",
            judgment: "",
            evidence: "我奶奶过世后，老屋还是每年有人回去扫。",
            openQuestion: "「事业社群」这个说法，对现在的核心家庭还准吗？",
            transfer: "",
            bookID: book?.id
        )
        return DraftBundle(
            card: card,
            meta: DemoCardMeta(
                bookID: book?.id,
                bookTitle: book?.title ?? "乡土中国",
                chapterTitle: "家族",
                createdAt: ago(2),
                sources: [
                    .expression: .user,
                    .judgment: .ai,
                    .evidence: .user,
                    .openQuestion: .user
                ],
                stance: nil,
                reviewNote: nil,
                lastReviewedAt: nil
            )
        )
    }

    // MARK: Showcase draft (screenshot: -screen card)

    static func cardShowcase(catalog: DemoCatalog) -> DraftBundle {
        let book = book("乡土中国", in: catalog)
        let card = CardSnapshot(
            id: uuid("E0000001-0000-4000-8000-000000000021"),
            expression: "差序格局讲的不是关系网，是「以己为中心」的推法。",
            judgment: "关系不是一张网，是一圈一圈推出去的波纹。",
            evidence: "我爸妈和我哥在最里圈；家里办事，先想到的是找熟人。",
            openQuestion: "这套逻辑在城市里还成立吗？",
            transfer: "做产品时，先想谁真的离不开它。",
            bookID: book?.id
        )
        return DraftBundle(
            card: card,
            meta: DemoCardMeta(
                bookID: book?.id,
                bookTitle: book?.title ?? "乡土中国",
                chapterTitle: "差序格局",
                createdAt: .now,
                sources: [
                    .expression: .speech,
                    .judgment: .ai,
                    .evidence: .user,
                    .openQuestion: .user,
                    .transfer: .edited
                ],
                stance: nil,
                reviewNote: nil,
                lastReviewedAt: nil
            )
        )
    }

    // MARK: Notes

    static func notes() -> [CoachNoteSnapshot] {
        [
            CoachNoteSnapshot(
                id: uuid("F0000001-0000-4000-8000-000000000031"),
                text: "你更习惯从具体例子出发，再回到概念。",
                enabled: true
            ),
            CoachNoteSnapshot(
                id: uuid("F0000002-0000-4000-8000-000000000032"),
                text: "你说「好像」的时候，通常在犹豫一个前提。",
                enabled: true
            ),
            CoachNoteSnapshot(
                id: uuid("F0000003-0000-4000-8000-000000000033"),
                text: "你不喜欢被追问得太快。",
                enabled: false
            )
        ]
    }

    // MARK: Session seed (first launch)

    /// The one finished session the store is seeded with.
    static func seedSession(catalog: DemoCatalog) -> SeedSessionBundle? {
        guard let book = book("乡土中国", in: catalog) else { return nil }
        return SeedSessionBundle(
            book: book,
            goal: "弄明白「差序格局」到底在说什么。",
            turns: sessionTurns()
        )
    }

    // MARK: Session (screenshot: -screen session)

    static func sessionTurns() -> [TurnSnapshot] {
        [
            TurnSnapshot(
                id: uuid("A0000001-0000-4000-8000-000000000041"),
                role: .assistant,
                content: "这次读到什么，让你想停下来？",
                stage: .retell,
                createdAt: ago(0.004)
            ),
            TurnSnapshot(
                id: uuid("A0000002-0000-4000-8000-000000000042"),
                role: .user,
                content: "差序格局。他把中国人的关系讲成水波纹，一圈圈推出去，越推越薄。",
                createdAt: ago(0.0035)
            ),
            TurnSnapshot(
                id: uuid("A0000003-0000-4000-8000-000000000043"),
                role: .assistant,
                content: "「差序格局」这三个字，如果用你家里的一件事来说，会是哪件？",
                stage: .clarify,
                createdAt: ago(0.003)
            ),
            TurnSnapshot(
                id: uuid("A0000004-0000-4000-8000-000000000044"),
                role: .user,
                content: "我爸妈和我哥在最里圈。家里办事，先想到的是找熟人，而不是看规定。",
                createdAt: ago(0.0025)
            ),
            TurnSnapshot(
                id: uuid("A0000005-0000-4000-8000-000000000045"),
                role: .assistant,
                content: "那你有没有见过，有人宁可守规定，也不给亲近的人破例？",
                stage: .reason,
                createdAt: ago(0.002)
            ),
            TurnSnapshot(
                id: uuid("A0000006-0000-4000-8000-000000000046"),
                role: .user,
                content: "有。我表哥借钱，我爸明明不宽裕，还是借了。",
                createdAt: ago(0.0015)
            ),
            TurnSnapshot(
                id: uuid("A0000007-0000-4000-8000-000000000047"),
                role: .assistant,
                content: "如果那次他没借，你觉得关系会变成什么样？",
                stage: .challenge,
                createdAt: ago(0.001)
            )
        ]
    }

    // MARK: UUID helper

    private static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID()
    }
}

// MARK: - Draft generation

/// Turns the session transcript into a five-field card. It only reuses the
/// reader's words — no invented summaries, in line with the product boundary.
enum DemoDraftBuilder {
    static func make(book: BookSnapshot, goal: String, turns: [TurnSnapshot]) -> DraftBundle {
        let userTurns = turns.filter { $0.role == .user }
        let texts = userTurns.map {
            $0.content.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }

        func text(_ index: Int) -> String {
            guard index < texts.count else { return "" }
            return texts[index]
        }

        let expression = text(0)
        let judgment = texts.last ?? ""
        let evidence = text(1)
        let question = texts.count > 2 ? text(2) : ""

        var card = CardSnapshot(
            expression: expression,
            judgment: judgment,
            evidence: evidence,
            openQuestion: question,
            transfer: "",
            bookID: book.id
        )
        card.title = ""

        var sources: [CardFieldKey: CardSourceKind] = [:]
        if !expression.isEmpty { sources[.expression] = .user }
        if !judgment.isEmpty { sources[.judgment] = .ai }
        if !evidence.isEmpty { sources[.evidence] = .user }
        if !question.isEmpty { sources[.openQuestion] = .user }

        let chapterIndex = 0
        let meta = DemoCardMeta(
            bookID: book.id,
            bookTitle: book.title,
            chapterTitle: DemoChapters.title(for: book, chapterIndex: chapterIndex),
            createdAt: .now,
            sources: sources,
            stance: nil,
            reviewNote: nil,
            lastReviewedAt: nil
        )
        return DraftBundle(card: card, meta: meta)
    }
}

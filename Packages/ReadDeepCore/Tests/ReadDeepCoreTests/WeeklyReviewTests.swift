import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Weekly review")
struct WeeklyReviewTests {
    private let builder = WeeklyReviewBuilder()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let end = Date(timeIntervalSince1970: 1_800_604_800)

    private func card(
        _ title: String,
        book: String,
        at offset: TimeInterval,
        stance: ReviewStance? = nil
    ) -> WeeklyCard {
        WeeklyCard(
            card: CardSnapshot(title: title, expression: title, bookID: UUID()),
            bookTitle: book,
            confirmedAt: start.addingTimeInterval(offset),
            stance: stance
        )
    }

    @Test("an empty week asks one calm question")
    func emptyWeek() {
        let doc = builder.build(
            cards: [],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.cards.isEmpty)
        #expect(doc.questions == ["这周还没有入档的卡。下周想先读哪一本？"])
    }

    @Test("only cards inside the period are kept, newest first")
    func filtersAndSorts() {
        let doc = builder.build(
            cards: [
                card("before", book: "A", at: -10),
                card("older", book: "A", at: 10),
                card("newer", book: "B", at: 20),
                card("after", book: "B", at: 7 * 86_400 + 5),
            ],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.cards.map(\.card.title) == ["newer", "older"])
        #expect(doc.bookTitles == ["A", "B"])
    }

    @Test("counts follow the four-state review")
    func counts() {
        let doc = builder.build(
            cards: [
                card("a", book: "A", at: 1, stance: .changed),
                card("b", book: "A", at: 2, stance: .unclear),
                card("c", book: "B", at: 3, stance: .applied),
                card("d", book: "B", at: 4, stance: .agree),
            ],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.changedCount == 1)
        #expect(doc.unresolvedCount == 1)
        #expect(doc.appliedCount == 1)
        #expect(doc.cards.count == 4)
    }

    @Test("questions are rule-driven, never more than three")
    func questions() {
        let doc = builder.build(
            cards: [
                card("a", book: "A", at: 1, stance: .changed),
                card("b", book: "A", at: 2, stance: .unclear),
                card("c", book: "B", at: 3, stance: .applied),
            ],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.questions.count == 3)
        #expect(doc.questions[0].contains("改了 1 张卡"))
        #expect(doc.questions[1].contains("没想明白"))
        #expect(doc.questions[2].contains("已经用上"))
    }

    @Test("markdown carries the period, books, cards and footer")
    func markdown() {
        let doc = builder.build(
            cards: [card("关系是一圈圈推出去的", book: "乡土中国", at: 5, stance: .agree)],
            periodStart: start,
            periodEnd: end,
            periodLabel: "12 月 6 日 – 12 月 12 日"
        )
        let text = doc.markdown
        #expect(text.contains("# 本周回看"))
        #expect(text.contains("12 月 6 日 – 12 月 12 日"))
        #expect(text.contains("入档 1 张 · 涉及 1 本书 · 改看法 0 张"))
        #expect(text.contains("- 乡土中国"))
        #expect(text.contains("关系是一圈圈推出去的（乡土中国）· 仍认同"))
        #expect(text.contains("> 只根据你自己确认过的卡片生成"))
    }

    @Test("disabled preferences stay out of the summary")
    func notes() {
        let doc = builder.build(
            cards: [card("a", book: "A", at: 1)],
            notes: [
                CoachNoteSnapshot(text: "开着的", enabled: true),
                CoachNoteSnapshot(text: "关着的", enabled: false),
            ],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.enabledNotes.map(\.text) == ["开着的"])
        #expect(doc.markdown.contains("- 开着的"))
        #expect(!doc.markdown.contains("关着的"))
    }

    @Test("feedback joins the summary and can lead the questions")
    func feedback() {
        let doc = builder.build(
            cards: [card("a", book: "A", at: 1, stance: .changed), card("b", book: "B", at: 2)],
            feedback: [
                FeedbackRecord(signal: .missed, createdAt: start.addingTimeInterval(3)),
                FeedbackRecord(signal: .helped, createdAt: start.addingTimeInterval(4)),
                FeedbackRecord(signal: .helped, createdAt: start.addingTimeInterval(5)),
            ],
            periodStart: start,
            periodEnd: end,
            periodLabel: "本周"
        )
        #expect(doc.helpedCount == 2)
        #expect(doc.missedCount == 1)
        #expect(doc.questions.first?.contains("没接住") == true)
        #expect(doc.markdown.contains("帮到了 2 · 没接住 1"))
    }

    @Test("the same input produces the same document")
    func deterministic() {
        let cards = [card("a", book: "A", at: 1), card("b", book: "B", at: 2)]
        let first = builder.build(cards: cards, periodStart: start, periodEnd: end, periodLabel: "本周")
        let second = builder.build(cards: cards, periodStart: start, periodEnd: end, periodLabel: "本周")
        #expect(first == second)
    }
}

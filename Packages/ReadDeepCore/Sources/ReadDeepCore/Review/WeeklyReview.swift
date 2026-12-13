import Foundation

// =============================================================================
// Weekly review (P1): a local, on-demand summary of the last seven days.
//
// It only re-reads cards the reader already confirmed and reviewed. No model
// call, no new content, no scores.
// =============================================================================

public struct WeeklyCard: Sendable, Equatable, Identifiable {
    public var id: UUID { card.id }
    public var card: CardSnapshot
    public var bookTitle: String
    public var confirmedAt: Date
    public var stance: ReviewStance?

    public init(
        card: CardSnapshot,
        bookTitle: String = "",
        confirmedAt: Date,
        stance: ReviewStance? = nil
    ) {
        self.card = card
        self.bookTitle = bookTitle
        self.confirmedAt = confirmedAt
        self.stance = stance
    }
}

public struct WeeklyReviewDocument: Sendable, Equatable {
    public var periodLabel: String
    public var cards: [WeeklyCard]
    public var notes: [CoachNoteSnapshot]
    public var feedback: [FeedbackRecord]
    public var questions: [String]

    public init(
        periodLabel: String,
        cards: [WeeklyCard],
        notes: [CoachNoteSnapshot],
        feedback: [FeedbackRecord] = [],
        questions: [String]
    ) {
        self.periodLabel = periodLabel
        self.cards = cards
        self.notes = notes
        self.feedback = feedback
        self.questions = questions
    }

    public var changedCount: Int { cards.filter { $0.stance == .changed }.count }
    public var unresolvedCount: Int { cards.filter { $0.stance == .unclear }.count }
    public var appliedCount: Int { cards.filter { $0.stance == .applied }.count }

    /// Unique book titles, alphabetical so the summary is stable.
    public var bookTitles: [String] {
        Array(Set(cards.map(\.bookTitle).filter { !$0.isEmpty })).sorted()
    }

    public var enabledNotes: [CoachNoteSnapshot] { notes.filter(\.enabled) }
    public var helpedCount: Int { feedback.filter { $0.signal == .helped }.count }
    public var missedCount: Int { feedback.filter { $0.signal == .missed }.count }
    public var lectureCount: Int { feedback.filter { $0.signal == .lecture }.count }

    public var markdown: String {
        var lines: [String] = []
        lines.append("# 本周回看")
        lines.append("")
        lines.append(periodLabel)
        lines.append("")
        lines.append("入档 \(cards.count) 张 · 涉及 \(bookTitles.count) 本书 · 改看法 \(changedCount) 张")
        lines.append("")

        if !bookTitles.isEmpty {
            lines.append("## 书")
            lines.append("")
            for title in bookTitles {
                lines.append("- \(title)")
            }
            lines.append("")
        }

        if !cards.isEmpty {
            lines.append("## 卡")
            lines.append("")
            for entry in cards {
                let title = entry.card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let display = title.isEmpty
                    ? entry.card.expression.trimmingCharacters(in: .whitespacesAndNewlines)
                    : title
                let stance = entry.stance.map { "· \($0.displayName)" } ?? ""
                let book = entry.bookTitle.isEmpty ? "" : "（\(entry.bookTitle)）"
                lines.append("- \(display.isEmpty ? "一张卡" : display)\(book)\(stance)")
            }
            lines.append("")
        }

        if !feedback.isEmpty {
            lines.append("## 这周的反馈")
            lines.append("")
            lines.append(
                "帮到了 \(helpedCount) · 没接住 \(missedCount) · 太像讲课 \(lectureCount) · 跳过 \(feedback.count - helpedCount - missedCount - lectureCount)"
            )
            lines.append("")
        }

        if !questions.isEmpty {
            lines.append("## 下周可以接着问")
            lines.append("")
            for (index, question) in questions.enumerated() {
                lines.append("\(index + 1). \(question)")
            }
            lines.append("")
        }

        if !enabledNotes.isEmpty {
            lines.append("## 正在生效的陪读偏好")
            lines.append("")
            for note in enabledNotes {
                lines.append("- \(note.text)")
            }
            lines.append("")
        }

        lines.append("> 只根据你自己确认过的卡片生成，没有调用模型，也没有打分。")
        return lines.joined(separator: "\n")
    }
}

public struct WeeklyReviewBuilder: Sendable {
    public init() {}

    /// Keeps cards confirmed in `[periodStart, periodEnd)`, newest first.
    public func build(
        cards: [WeeklyCard],
        notes: [CoachNoteSnapshot] = [],
        feedback: [FeedbackRecord] = [],
        periodStart: Date,
        periodEnd: Date,
        periodLabel: String
    ) -> WeeklyReviewDocument {
        let inPeriod = cards
            .filter { $0.confirmedAt >= periodStart && $0.confirmedAt < periodEnd }
            .sorted { $0.confirmedAt > $1.confirmedAt }

        let inPeriodFeedback = feedback
            .filter { $0.createdAt >= periodStart && $0.createdAt < periodEnd }
            .sorted { $0.createdAt > $1.createdAt }
        let missed = inPeriodFeedback.filter { $0.signal == .missed }.count
        let changed = inPeriod.filter { $0.stance == .changed }.count
        let unresolved = inPeriod.filter { $0.stance == .unclear }.count
        let applied = inPeriod.filter { $0.stance == .applied }.count

        var questions: [String] = []
        if inPeriod.isEmpty {
            questions = ["这周还没有入档的卡。下周想先读哪一本？"]
        } else {
            if missed > 0 {
                questions.append("这周有 \(missed) 轮没接住，哪一轮最想重来？")
            }
            if changed > 0 {
                questions.append("这周你改了 \(changed) 张卡的看法，哪一张的变化最大？")
            }
            if unresolved > 0 {
                questions.append("还有 \(unresolved) 个没想明白的问题，下周想先碰哪一个？")
            }
            if applied > 0 {
                questions.append("有 \(applied) 张卡已经用上了，具体是在哪件事上？")
            }
            if questions.count < 3 {
                questions.append("下周想继续追问哪一个问题？")
            }
        }

        return WeeklyReviewDocument(
            periodLabel: periodLabel,
            cards: inPeriod,
            notes: notes,
            feedback: inPeriodFeedback,
            questions: Array(questions.prefix(3))
        )
    }
}

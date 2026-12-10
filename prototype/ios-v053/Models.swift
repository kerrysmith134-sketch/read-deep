import Foundation
import SwiftUI

// MARK: - Shelf

enum ShelfStatus: String, CaseIterable, Identifiable, Hashable {
    case want = "想读"
    case reading = "在读"
    case done = "读完"

    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .want: return RDColor.muted
        case .reading: return RDColor.accent
        case .done: return RDColor.pine
        }
    }

    var soft: Color {
        switch self {
        case .want: return RDColor.line.opacity(0.5)
        case .reading: return RDColor.accentSoft
        case .done: return RDColor.pineSoft
        }
    }
}

enum CoverTone: String, CaseIterable, Hashable {
    case ink, vermilion, pine, umber, slate, ochre, clay

    var color: Color {
        switch self {
        case .ink: return RDColor.coverInk
        case .vermilion: return RDColor.coverVermilion
        case .pine: return RDColor.coverPine
        case .umber: return RDColor.coverUmber
        case .slate: return RDColor.coverSlate
        case .ochre: return RDColor.coverOchre
        case .clay: return RDColor.coverClay
        }
    }
}

struct Chapter: Identifiable, Hashable {
    let id: UUID
    var title: String
    var cardCount: Int

    init(id: UUID = UUID(), title: String, cardCount: Int = 0) {
        self.id = id
        self.title = title
        self.cardCount = cardCount
    }
}

struct Book: Identifiable, Hashable {
    let id: UUID
    var title: String
    var author: String
    var status: ShelfStatus
    var chapters: [Chapter]
    /// 0-based index of the chapter currently being read.
    var currentChapter: Int
    var tone: CoverTone
    var year: String?
    var isbn: String?
    var addedAt: Date
    var lastOpenedAt: Date

    init(id: UUID = UUID(),
         title: String,
         author: String,
         status: ShelfStatus,
         chapters: [Chapter],
         currentChapter: Int = 0,
         tone: CoverTone,
         year: String? = nil,
         isbn: String? = nil,
         addedAt: Date = .now,
         lastOpenedAt: Date = .now) {
        self.id = id
        self.title = title
        self.author = author
        self.status = status
        self.chapters = chapters
        self.currentChapter = currentChapter
        self.tone = tone
        self.year = year
        self.isbn = isbn
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
    }

    var chapterCount: Int { chapters.count }
    var displayChapter: Int { chapters.isEmpty ? 0 : min(currentChapter + 1, chapters.count) }
    var chapterTitle: String {
        guard !chapters.isEmpty else { return "未分章" }
        return chapters[min(currentChapter, chapters.count - 1)].title
    }
    var progressLine: String {
        if status == .done { return "已读完 · \(chapterCount) 章" }
        if chapters.isEmpty { return "未分章" }
        return "第 \(displayChapter) 章 / 共 \(chapterCount) 章"
    }
    var fraction: Double {
        if status == .done { return 1 }
        guard chapterCount > 0 else { return 0 }
        return Double(displayChapter) / Double(chapterCount)
    }
}

// MARK: - Thought cards

enum CardField: String, CaseIterable, Identifiable, Hashable {
    case expression, judgment, evidence, question, transfer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expression: return "我的表达"
        case .judgment: return "当前判断"
        case .evidence: return "我的依据"
        case .question: return "我的疑问"
        case .transfer: return "现实迁移"
        }
    }

    var hint: String {
        switch self {
        case .expression: return "读完这一章，你先说了什么"
        case .judgment: return "现在最想留下的一句话"
        case .evidence: return "你凭什么这么想"
        case .question: return "还没想通的地方"
        case .transfer: return "你会把它用到哪里"
        }
    }
}

enum CardSource: String, Hashable {
    case user = "你的原话"
    case speech = "语音转写"
    case ai = "AI 整理"
    case edited = "你改过的"
}

enum Stance: String, CaseIterable, Identifiable, Hashable {
    case agree = "仍认同"
    case changed = "看法变了"
    case applied = "已应用"
    case unresolved = "还没想明白"

    var id: String { rawValue }

    var question: String {
        switch self {
        case .agree: return "如果现在要补一个反例，你会补什么？"
        case .changed: return "哪里变了——证据、前提，还是结论？"
        case .applied: return "在哪件事上用上了？结果和预期一样吗？"
        case .unresolved: return "卡住你的是哪个词，或哪一步？"
        }
    }
}

struct ThoughtCard: Identifiable, Equatable {
    let id: UUID
    var bookID: UUID
    var bookTitle: String
    var author: String
    var chapterTitle: String
    var createdAt: Date
    var expression: String
    var judgment: String
    var evidence: String
    var question: String
    var transfer: String
    var sources: [CardField: CardSource]
    var stance: Stance?
    var version: Int
    var isDraft: Bool
    var reviewNote: String
    var lastReviewedAt: Date?

    init(id: UUID = UUID(),
         bookID: UUID,
         bookTitle: String,
         author: String,
         chapterTitle: String,
         createdAt: Date = .now,
         expression: String = "",
         judgment: String = "",
         evidence: String = "",
         question: String = "",
         transfer: String = "",
         sources: [CardField: CardSource] = [:],
         stance: Stance? = nil,
         version: Int = 1,
         isDraft: Bool = false,
         reviewNote: String = "",
         lastReviewedAt: Date? = nil) {
        self.id = id
        self.bookID = bookID
        self.bookTitle = bookTitle
        self.author = author
        self.chapterTitle = chapterTitle
        self.createdAt = createdAt
        self.expression = expression
        self.judgment = judgment
        self.evidence = evidence
        self.question = question
        self.transfer = transfer
        self.sources = sources
        self.stance = stance
        self.version = version
        self.isDraft = isDraft
        self.reviewNote = reviewNote
        self.lastReviewedAt = lastReviewedAt
    }

    func value(for field: CardField) -> String {
        switch field {
        case .expression: return expression
        case .judgment: return judgment
        case .evidence: return evidence
        case .question: return question
        case .transfer: return transfer
        }
    }

    mutating func setValue(_ value: String, for field: CardField) {
        switch field {
        case .expression: expression = value
        case .judgment: judgment = value
        case .evidence: evidence = value
        case .question: question = value
        case .transfer: transfer = value
        }
    }

    var daysOld: Int {
        Calendar.current.dateComponents([.day], from: createdAt, to: .now).day ?? 0
    }
}

// MARK: - Session

struct SessionMessage: Identifiable, Equatable {
    enum Role: Equatable { case companion, reader, note }

    let id: UUID
    var role: Role
    var text: String

    init(id: UUID = UUID(), role: Role, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

struct SessionContext: Identifiable, Equatable {
    let id: UUID
    var bookID: UUID
    var chapterIndex: Int

    init(id: UUID = UUID(), bookID: UUID, chapterIndex: Int) {
        self.id = id
        self.bookID = bookID
        self.chapterIndex = chapterIndex
    }
}

// MARK: - Navigation & chrome

enum AppTab: Hashable {
    case read, archive, settings
}

enum ReadRoute: Hashable {
    case book(UUID)
    case card(UUID)
}

enum ArchiveRoute: Hashable {
    case card(UUID)
    case weekly
}

enum AppSheet: Identifiable {
    case addBook
    case cardDraft(ThoughtCard)
    case memory

    var id: String {
        switch self {
        case .addBook: return "addBook"
        case .cardDraft(let card): return "card-\(card.id.uuidString)"
        case .memory: return "memory"
        }
    }
}

enum AppCover: Identifiable {
    case session(SessionContext)

    var id: String {
        switch self {
        case .session(let context): return "session-\(context.id.uuidString)"
        }
    }
}

enum RDDate {
    private static let kickerFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 · EEEE"
        return formatter
    }()

    private static let shortFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日"
        return formatter
    }()

    static func kicker(_ date: Date = .now) -> String {
        kickerFormatter.string(from: date)
    }

    static func short(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return shortFormatter.string(from: date)
    }

    static func ago(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: .now).day ?? 0
        if days <= 0 { return "今天" }
        if days == 1 { return "昨天" }
        return "\(days) 天前"
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var undoTitle: String? = nil
}

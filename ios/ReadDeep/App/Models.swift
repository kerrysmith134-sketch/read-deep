import Foundation
import SwiftUI

// MARK: - Chrome

enum AppTab: Hashable {
    case read, archive, settings

    var identifier: String {
        switch self {
        case .read: "read"
        case .archive: "archive"
        case .settings: "settings"
        }
    }
}

/// Seven cover colours, drawn from the physical objects on a desk.
enum CoverTone: String, CaseIterable, Hashable {
    case ink, vermilion, pine, umber, slate, ochre, clay

    var color: Color {
        switch self {
        case .ink: RDColor.coverInk
        case .vermilion: RDColor.coverVermilion
        case .pine: RDColor.coverPine
        case .umber: RDColor.coverUmber
        case .slate: RDColor.coverSlate
        case .ochre: RDColor.coverOchre
        case .clay: RDColor.coverClay
        }
    }

    /// Deterministic so a book keeps the same cover between launches.
    static func forTitle(_ title: String) -> CoverTone {
        let scalarSum = title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return allCases[abs(scalarSum) % allCases.count]
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var undoTitle: String? = nil
}

// MARK: - Status styling (Core enum lives in Contracts.swift)

extension ShelfStatus {
    var tint: Color {
        switch self {
        case .wantToRead: RDColor.muted
        case .reading: RDColor.accent
        case .finished: RDColor.pine
        }
    }

    var soft: Color {
        switch self {
        case .wantToRead: RDColor.line.opacity(0.5)
        case .reading: RDColor.accentSoft
        case .finished: RDColor.pineSoft
        }
    }
}

// MARK: - Card copy

extension CardFieldKey {
    var label: String {
        switch self {
        case .expression: "我的表达"
        case .judgment: "当前判断"
        case .evidence: "我的依据"
        case .openQuestion: "我的疑问"
        case .transfer: "现实迁移"
        }
    }

    var hint: String {
        switch self {
        case .expression: "读完这一章，你先说了什么"
        case .judgment: "现在最想留下的一句话"
        case .evidence: "你凭什么这么想"
        case .openQuestion: "还没想通的地方"
        case .transfer: "你会把它用到哪里"
        }
    }
}

enum CardSourceKind: String, Hashable, CaseIterable {
    case user = "你的原话"
    case speech = "语音转写"
    case ai = "AI 整理"
    case edited = "你改过的"

    var isMachine: Bool { self == .ai }
}

extension CardSnapshot {
    func value(for key: CardFieldKey) -> String {
        switch key {
        case .expression: expression
        case .judgment: judgment
        case .evidence: evidence
        case .openQuestion: openQuestion
        case .transfer: transfer
        }
    }

    mutating func setValue(_ value: String, for key: CardFieldKey) {
        switch key {
        case .expression: expression = value
        case .judgment: judgment = value
        case .evidence: evidence = value
        case .openQuestion: openQuestion = value
        case .transfer: transfer = value
        }
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let expression = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        if !expression.isEmpty { return expression }
        let judgment = judgment.trimmingCharacters(in: .whitespacesAndNewlines)
        return judgment.isEmpty ? "一张还没有标题的卡" : judgment
    }

    var isBlank: Bool {
        [expression, judgment, evidence, openQuestion, transfer]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

// MARK: - Demo metadata (the Core snapshot has no book/title/sources fields)

struct DemoCardMeta: Equatable {
    var bookID: UUID?
    var bookTitle: String
    var chapterTitle: String
    var createdAt: Date
    var sources: [CardFieldKey: CardSourceKind]
    var stance: ReviewStance?
    var reviewNote: String?
    var lastReviewedAt: Date?

    static let empty = DemoCardMeta(
        bookID: nil,
        bookTitle: "",
        chapterTitle: "",
        createdAt: .now,
        sources: [:],
        stance: nil,
        reviewNote: nil,
        lastReviewedAt: nil
    )
}

struct DraftBundle: Identifiable, Equatable {
    var id: UUID { card.id }
    var card: CardSnapshot
    var meta: DemoCardMeta
}

// MARK: - Session

struct ActiveSession: Identifiable, Equatable {
    var id: UUID { snapshot.id }
    var snapshot: SessionSnapshot
    var book: BookSnapshot
    var goal: String

    var profile: ProfileContext { snapshot.profile }
    var stage: ReadingStage { snapshot.stage }
}

enum SessionFeedback: String, CaseIterable, Identifiable {
    case helped = "帮到了"
    case missed = "没接住"
    case lecture = "太像讲课"
    case skip = "跳过"

    var id: String { rawValue }

    var identifier: String {
        switch self {
        case .helped: "helped"
        case .missed: "missed"
        case .lecture: "lecture"
        case .skip: "skip"
        }
    }
}

// MARK: - Chapters (Core BookSnapshot has no chapter list; demo keeps a small map)

enum DemoChapters {
    static let byTitle: [String: [String]] = [
        "乡土中国": [
            "乡土本色", "文字下乡", "再论文字下乡", "差序格局",
            "维系着私人的道德", "家族", "男女有别", "礼治秩序",
            "无讼", "无为政治", "长老统治", "血缘和地缘"
        ],
        "活着": [
            "家道中落", "被抓壮丁", "回乡", "饥荒", "有庆之死",
            "凤霞之死", "家珍", "苦根", "老牛", "讲述"
        ],
        "置身事内": [
            "地方政府的权力与事务", "财税与政府行为", "政府投融资与债务",
            "工业化中的政府角色", "城市化与不平衡", "债务与风险",
            "国内国际失衡", "总结"
        ],
        "三体": [
            "科学边界", "台球", "射手与农场主", "三体游戏", "红岸基地", "宇宙闪烁"
        ],
        "人类简史": [
            "认知革命", "农业革命", "人类的融合统一", "科学革命"
        ]
    ]

    static func titles(for book: BookSnapshot) -> [String] {
        if let known = byTitle[book.title], !known.isEmpty { return known }
        if let subgenre = book.subgenre, !subgenre.isEmpty {
            return (1...8).map { "\(subgenre) · 第 \($0) 节" }
        }
        return (1...8).map { "第 \($0) 章" }
    }

    static func total(for book: BookSnapshot) -> Int {
        max(titles(for: book).count, 1)
    }

    static func title(for book: BookSnapshot, chapterIndex: Int) -> String {
        let titles = titles(for: book)
        guard !titles.isEmpty else { return "未分章" }
        return titles[min(max(chapterIndex, 0), titles.count - 1)]
    }
}

// MARK: - Dates

enum AppVersion {
    /// Marketing version from the bundle, so the privacy page never goes stale.
    static var display: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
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

    /// Fixed day label, ignoring "今天/昨天" (used for ranges).
    static func day(_ date: Date) -> String {
        shortFormatter.string(from: date)
    }

    static func ago(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: .now).day ?? 0
        if days <= 0 { return "今天" }
        if days == 1 { return "昨天" }
        return "\(days) 天前"
    }
}

/// Closing comparison feedback context: the assistant lines the reader can
/// pick from (at most five), tied to the session that just ended.
struct SessionComparisonContext: Identifiable, Equatable {
    var sessionID: UUID
    var turns: [TurnSnapshot]
    var id: UUID { sessionID }
}

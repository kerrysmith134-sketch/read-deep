import Foundation

// =============================================================================
// Export (PRD P0-06): the reader's own words, never AI-invented content.
//
// Pure formatting so the app only assembles metadata; every rule is covered by
// `ExportServiceTests` (this used to be an untested 60-line app function).
// =============================================================================

public struct CardExportEntry: Sendable, Equatable {
    public var card: CardSnapshot
    /// Empty means the card is not linked to a book.
    public var bookTitle: String
    public var chapterTitle: String
    /// Per-field provenance label, e.g. 你的原话 / AI 整理 / 你改过的.
    public var sourceLabels: [CardFieldKey: String]
    public var stance: ReviewStance?

    public init(
        card: CardSnapshot,
        bookTitle: String = "",
        chapterTitle: String = "",
        sourceLabels: [CardFieldKey: String] = [:],
        stance: ReviewStance? = nil
    ) {
        self.card = card
        self.bookTitle = bookTitle
        self.chapterTitle = chapterTitle
        self.sourceLabels = sourceLabels
        self.stance = stance
    }
}

public struct ExportDocument: Sendable, Equatable {
    public var confirmed: [CardExportEntry]
    public var drafts: [CardExportEntry]
    public var notes: [CoachNoteSnapshot]
    /// Pre-formatted by the caller so formatting stays locale-free and testable.
    public var exportedAtLabel: String

    public init(
        confirmed: [CardExportEntry],
        drafts: [CardExportEntry] = [],
        notes: [CoachNoteSnapshot] = [],
        exportedAtLabel: String
    ) {
        self.confirmed = confirmed
        self.drafts = drafts
        self.notes = notes
        self.exportedAtLabel = exportedAtLabel
    }
}

public struct ExportService: Sendable {
    public init() {}

    // MARK: - Markdown

    public func markdown(_ document: ExportDocument) -> String {
        var lines: [String] = []
        lines.append("# 读透 · 思考卡导出")
        lines.append("")
        lines.append("导出时间：\(document.exportedAtLabel)")
        lines.append("")

        lines.append("## 已确认 · \(document.confirmed.count) 张")
        lines.append("")
        if document.confirmed.isEmpty {
            lines.append("还没有确认入档的思考卡。")
            lines.append("")
        }
        for entry in document.confirmed {
            append(entry, to: &lines)
        }

        if !document.drafts.isEmpty {
            lines.append("## 未入档草稿 · \(document.drafts.count) 张")
            lines.append("")
            for draft in document.drafts {
                lines.append("- \(Self.title(of: draft.card))（\(Self.bookLabel(draft.bookTitle))）")
            }
            lines.append("")
        }

        if !document.notes.isEmpty {
            lines.append("## 陪读偏好")
            lines.append("")
            for note in document.notes {
                lines.append("- \(note.enabled ? "开启" : "关闭")：\(note.text)")
            }
            lines.append("")
        }

        lines.append("> 这份导出只包含你自己写下的文字。AI 只整理，没有改你的意思。")
        return lines.joined(separator: "\n")
    }

    private func append(_ entry: CardExportEntry, to lines: inout [String]) {
        let card = entry.card
        lines.append("### \(Self.title(of: card))")
        lines.append("")
        lines.append("- 书：\(Self.bookLabel(entry.bookTitle))")
        if !entry.chapterTitle.isEmpty {
            lines.append("- 章节：\(entry.chapterTitle)")
        }
        lines.append("- 版本：第 \(card.version) 版")

        for key in CardFieldKey.allCases {
            let value = Self.value(of: card, for: key)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            lines.append("")
            lines.append("**\(Self.label(of: key))**（\(entry.sourceLabels[key] ?? "你的原话")）")
            lines.append("")
            lines.append(value)
        }

        if let stance = entry.stance {
            lines.append("")
            lines.append("- 现在怎么看：\(stance.displayName)")
        }
        lines.append("")
        lines.append("---")
        lines.append("")
    }

    // MARK: - JSON

    public func jsonData(_ document: ExportDocument) throws -> Data {
        struct JSONEntry: Encodable {
            struct Fields: Encodable {
                let expression: String
                let judgment: String
                let evidence: String
                let openQuestion: String
                let transfer: String
            }

            let id: UUID
            let title: String
            let book: String
            let chapter: String
            let version: Int
            let fields: Fields
            let sources: [String: String]
            let stance: String?
        }

        struct JSONNote: Encodable {
            let text: String
            let enabled: Bool
        }

        struct Document: Encodable {
            let schemaVersion: Int
            let exportedAt: String
            let confirmed: [JSONEntry]
            let drafts: [JSONEntry]
            let notes: [JSONNote]
        }

        func convert(_ entry: CardExportEntry) -> JSONEntry {
            JSONEntry(
                id: entry.card.id,
                title: Self.title(of: entry.card),
                book: entry.bookTitle,
                chapter: entry.chapterTitle,
                version: entry.card.version,
                fields: .init(
                    expression: entry.card.expression,
                    judgment: entry.card.judgment,
                    evidence: entry.card.evidence,
                    openQuestion: entry.card.openQuestion,
                    transfer: entry.card.transfer
                ),
                sources: Dictionary(
                    uniqueKeysWithValues: entry.sourceLabels.map { ($0.key.rawValue, $0.value) }
                ),
                stance: entry.stance?.rawValue
            )
        }

        let payload = Document(
            schemaVersion: 1,
            exportedAt: document.exportedAtLabel,
            confirmed: document.confirmed.map(convert),
            drafts: document.drafts.map(convert),
            notes: document.notes.map { JSONNote(text: $0.text, enabled: $0.enabled) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    // MARK: - Field helpers

    /// Mirrors the card title rule: user title → 我的表达 → 当前判断 → placeholder.
    static func title(of card: CardSnapshot) -> String {
        for candidate in [card.title, card.expression, card.judgment] {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return "一张还没有标题的卡"
    }

    static func bookLabel(_ title: String) -> String {
        title.isEmpty ? "未关联" : title
    }

    static func label(of key: CardFieldKey) -> String {
        switch key {
        case .expression: "我的表达"
        case .judgment: "当前判断"
        case .evidence: "我的依据"
        case .openQuestion: "我的疑问"
        case .transfer: "现实迁移"
        }
    }

    static func value(of card: CardSnapshot, for key: CardFieldKey) -> String {
        switch key {
        case .expression: card.expression
        case .judgment: card.judgment
        case .evidence: card.evidence
        case .openQuestion: card.openQuestion
        case .transfer: card.transfer
        }
    }
}

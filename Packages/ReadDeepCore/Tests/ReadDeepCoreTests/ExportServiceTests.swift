import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Export service")
struct ExportServiceTests {
    private let service = ExportService()

    private func card(
        title: String = "",
        expression: String = "我的表达",
        judgment: String = "我的判断",
        evidence: String = "",
        openQuestion: String = "",
        transfer: String = "",
        version: Int = 1
    ) -> CardSnapshot {
        CardSnapshot(
            title: title,
            expression: expression,
            judgment: judgment,
            evidence: evidence,
            openQuestion: openQuestion,
            transfer: transfer,
            version: version
        )
    }

    private func document(
        confirmed: [CardExportEntry] = [],
        drafts: [CardExportEntry] = [],
        notes: [CoachNoteSnapshot] = []
    ) -> ExportDocument {
        ExportDocument(
            confirmed: confirmed,
            drafts: drafts,
            notes: notes,
            exportedAtLabel: "2026-12-11 09:41"
        )
    }

    @Test("header carries the timestamp and confirmed count")
    func header() {
        let markdown = service.markdown(document(confirmed: [CardExportEntry(card: card())]))
        #expect(markdown.hasPrefix("# 读透 · 思考卡导出\n\n导出时间：2026-12-11 09:41"))
        #expect(markdown.contains("## 已确认 · 1 张"))
    }

    @Test("an empty archive says so instead of rendering a bare heading")
    func emptyArchive() {
        let markdown = service.markdown(document())
        #expect(markdown.contains("还没有确认入档的思考卡。"))
        #expect(markdown.contains("> 这份导出只包含你自己写下的文字。"))
    }

    @Test("a full card exports every non-empty field with its provenance")
    func fullCard() {
        var entry = CardExportEntry(
            card: card(
                title: "关系是一圈圈推出去的",
                evidence: "我爸妈和我哥在最里圈",
                openQuestion: "这套逻辑在城市里还成立吗",
                transfer: "做产品时先想谁离得近",
                version: 3
            ),
            bookTitle: "乡土中国",
            chapterTitle: "差序格局"
        )
        entry.sourceLabels = [
            .expression: "语音转写",
            .judgment: "AI 整理",
            .evidence: "你的原话",
        ]
        entry.stance = .agree

        let markdown = service.markdown(document(confirmed: [entry]))
        #expect(markdown.contains("### 关系是一圈圈推出去的"))
        #expect(markdown.contains("- 书：乡土中国"))
        #expect(markdown.contains("- 章节：差序格局"))
        #expect(markdown.contains("- 版本：第 3 版"))
        #expect(markdown.contains("**我的表达**（语音转写）"))
        #expect(markdown.contains("**当前判断**（AI 整理）"))
        #expect(markdown.contains("**我的依据**（你的原话）"))
        #expect(markdown.contains("我爸妈和我哥在最里圈"))
        #expect(markdown.contains("**我的疑问**（你的原话）"))
        #expect(markdown.contains("**现实迁移**（你的原话）"))
        #expect(markdown.contains("- 现在怎么看：仍认同"))
        #expect(markdown.contains("\n---\n"))
    }

    @Test("blank fields are omitted, and so is an empty chapter")
    func blankFields() {
        let markdown = service.markdown(document(confirmed: [CardExportEntry(card: card())]))
        #expect(markdown.contains("**我的表达**"))
        #expect(!markdown.contains("**我的依据**"))
        #expect(!markdown.contains("**我的疑问**"))
        #expect(!markdown.contains("- 章节："))
        #expect(!markdown.contains("- 现在怎么看："))
    }

    @Test("a card without a book is labelled as unlinked")
    func unlinkedBook() {
        let markdown = service.markdown(document(confirmed: [CardExportEntry(card: card())]))
        #expect(markdown.contains("- 书：未关联"))
    }

    @Test("title falls back to expression, then judgment, then placeholder")
    func titleFallbacks() {
        let expressionTitle = service.markdown(
            document(confirmed: [CardExportEntry(card: card(title: "", expression: "表达即标题"))])
        )
        #expect(expressionTitle.contains("### 表达即标题"))

        let judgmentTitle = service.markdown(
            document(confirmed: [
                CardExportEntry(card: card(title: " ", expression: "", judgment: "判断即标题")),
            ])
        )
        #expect(judgmentTitle.contains("### 判断即标题"))

        let placeholder = service.markdown(
            document(confirmed: [CardExportEntry(card: card(title: "", expression: "", judgment: ""))])
        )
        #expect(placeholder.contains("### 一张还没有标题的卡"))
    }

    @Test("drafts are listed without dumping their body")
    func drafts() {
        let draft = CardExportEntry(card: card(title: "还没入档"), bookTitle: "置身事内")
        let markdown = service.markdown(document(drafts: [draft]))
        #expect(markdown.contains("## 未入档草稿 · 1 张"))
        #expect(markdown.contains("- 还没入档（置身事内）"))
        #expect(!markdown.contains("### 还没入档"))
    }

    @Test("preferences keep their on/off state")
    func notes() {
        let notes = [
            CoachNoteSnapshot(text: "先讲具体例子", enabled: true),
            CoachNoteSnapshot(text: "别问作者背景", enabled: false),
        ]
        let markdown = service.markdown(document(notes: notes))
        #expect(markdown.contains("## 陪读偏好"))
        #expect(markdown.contains("- 开启：先讲具体例子"))
        #expect(markdown.contains("- 关闭：别问作者背景"))
    }

    @Test("user text is preserved verbatim")
    func verbatim() {
        let raw = "第一行\n第二行 **不是加粗** # 不是标题"
        let markdown = service.markdown(
            document(confirmed: [CardExportEntry(card: card(expression: raw))])
        )
        #expect(markdown.contains(raw))
    }

    @Test("JSON export round-trips the structure")
    func jsonRoundTrip() throws {
        var entry = CardExportEntry(
            card: card(evidence: "依据", version: 2),
            bookTitle: "乡土中国",
            chapterTitle: "差序格局",
            stance: .changed
        )
        entry.sourceLabels = [.judgment: "AI 整理"]
        let data = try service.jsonData(document(confirmed: [entry], notes: [
            CoachNoteSnapshot(text: "先接情绪", enabled: true),
        ]))
        let object = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        #expect(object["schemaVersion"] as? Int == 1)
        #expect(object["exportedAt"] as? String == "2026-12-11 09:41")

        let confirmed = try #require(object["confirmed"] as? [[String: Any]])
        #expect(confirmed.count == 1)
        #expect(confirmed[0]["book"] as? String == "乡土中国")
        #expect(confirmed[0]["stance"] as? String == "changed")
        let fields = try #require(confirmed[0]["fields"] as? [String: Any])
        #expect(fields["evidence"] as? String == "依据")
        let sources = try #require(confirmed[0]["sources"] as? [String: String])
        #expect(sources["judgment"] == "AI 整理")

        let notes = try #require(object["notes"] as? [[String: Any]])
        #expect(notes[0]["text"] as? String == "先接情绪")
    }

    @Test("markdown is deterministic")
    func deterministic() {
        let doc = document(confirmed: [CardExportEntry(card: card())])
        #expect(service.markdown(doc) == service.markdown(doc))
    }
}

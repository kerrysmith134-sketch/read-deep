import CryptoKit
import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/PromptAssembler")
struct PromptAssemblerTests {
    let assembler = PromptAssembler()

    private func referenceSHA(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func context(
        genre: GenreProfile = .literature,
        subgenre: String? = "fiction",
        mode: ReadingMode? = .character,
        secondaryLens: GenreProfile? = nil,
        stage: ReadingStage = .clarify,
        goal: String? = "弄清叙述者知道什么",
        turns: [TurnSnapshot] = [Fixtures.userTurn("我觉得叙述者在隐瞒"), Fixtures.assistantTurn("哪里让你这么觉得？")],
        cards: [CardSnapshot] = [CardSnapshot(title: "不可靠叙述", judgment: "叙述者知道得比读者少")],
        notes: [CoachNoteSnapshot] = [CoachNoteSnapshot(text: "别急着给结论")]
    ) -> CoachContext {
        CoachContext(
            goal: goal,
            profile: ProfileContext(genre: genre, subgenre: subgenre, mode: mode, secondaryLens: secondaryLens),
            stage: stage,
            recentTurns: turns,
            authorizedCards: cards,
            coachNotes: notes
        )
    }

    private let candidates = [
        Fixtures.move("lit_fict_narrator", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "区分叙述者知道什么与读者知道什么"),
        Fixtures.move("lit_fict_want", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "区分人物嘴上说的与真正想要的"),
        Fixtures.move("uni_unknown", stage: "any", move: "降抽象，给一个中性例子或换问法"),
    ]

    @Test("prompt version and sha are correct")
    func versionAndSHA() {
        let bundle = assembler.render(context: context(), candidates: candidates)
        #expect(bundle.version == "coach-v1")
        #expect(bundle.sha256.count == 64)
        #expect(bundle.sha256 == bundle.sha256.lowercased())
        #expect(bundle.sha256.allSatisfy { $0.isHexDigit })
        #expect(bundle.sha256 == referenceSHA(bundle.text))
    }

    @Test("rendering is deterministic")
    func deterministic() {
        let first = assembler.render(context: context(), candidates: candidates)
        let second = assembler.render(context: context(), candidates: candidates)
        #expect(first.text == second.text)
        #expect(first.sha256 == second.sha256)
    }

    @Test("six sections appear once each and in order")
    func sectionOrder() {
        let text = assembler.render(context: context(), candidates: candidates).text
        let headers = ["[System]", "[Profile]", "[Methodology]", "[Context]", "[Task]", "[Guard]"]
        let ranges = headers.map { header -> Range<String.Index>? in
            guard let range = text.range(of: header) else { return nil }
            return range
        }
        #expect(ranges.allSatisfy { $0 != nil })
        let found = ranges.compactMap { $0 }
        for index in 1..<found.count {
            #expect(found[index - 1].lowerBound < found[index].lowerBound, "\(headers[index]) out of order")
        }
        for header in headers {
            #expect(text.components(separatedBy: header).count == 2, "\(header) should appear once")
        }
    }

    @Test("profile section carries the three short tags and forbidden questions")
    func profileSection() {
        let text = assembler.render(
            context: context(secondaryLens: .history),
            candidates: candidates
        ).text
        #expect(text.contains("genre: literature"))
        #expect(text.contains("subgenre: fiction"))
        #expect(text.contains("mode: character"))
        #expect(text.contains("secondaryLens: history"))
        #expect(text.contains("禁止："))
    }

    @Test("optional profile tags are omitted when nil")
    func profileOmissions() {
        let text = assembler.render(
            context: context(subgenre: nil, mode: nil),
            candidates: candidates
        ).text
        #expect(text.contains("genre: literature"))
        #expect(!text.contains("subgenre:"))
        #expect(!text.contains("mode:"))
        #expect(!text.contains("secondaryLens:"))
    }

    @Test("methodology lists the current stage and candidates as - id: move")
    func methodology() {
        let text = assembler.render(context: context(), candidates: candidates).text
        #expect(text.contains("当前阶段：clarify"))
        for candidate in candidates {
            #expect(text.contains("- \(candidate.id): \(candidate.move)"))
        }
    }

    @Test("candidates are capped at five")
    func candidateCap() {
        let six = (0..<6).map { Fixtures.move("move_\($0)", stage: "clarify", move: "动作\($0)") }
        let text = assembler.render(context: context(), candidates: six).text
        #expect(text.contains("- move_0:"))
        #expect(text.contains("- move_4:"))
        #expect(!text.contains("- move_5:"))
    }

    @Test("fewer than three candidates are rendered as-is, without padding")
    func candidateFloor() {
        let two = Array(candidates.prefix(2))
        let text = assembler.render(context: context(), candidates: two).text
        #expect(text.contains("- lit_fict_narrator:"))
        #expect(text.contains("- lit_fict_want:"))
        #expect(!text.contains("- uni_unknown:"))
        #expect(text.contains("当前阶段：clarify"))
    }

    @Test("context carries the goal, turns, card titles + judgments, and notes")
    func contextSection() {
        let text = assembler.render(context: context(), candidates: candidates).text
        #expect(text.contains("本次目标：弄清叙述者知道什么"))
        #expect(text.contains("用户：我觉得叙述者在隐瞒"))
        #expect(text.contains("陪读：哪里让你这么觉得？"))
        #expect(text.contains("不可靠叙述"))
        #expect(text.contains("叙述者知道得比读者少"))
        #expect(text.contains("- 别急着给结论"))
    }

    @Test("context caps cards and notes at three even if more are supplied")
    func contextCaps() {
        let cards = (0..<5).map { CardSnapshot(title: "卡\($0)", judgment: "判断\($0)") }
        let notes = (0..<5).map { CoachNoteSnapshot(text: "偏好\($0)") }
        let text = assembler.render(
            context: context(cards: cards, notes: notes),
            candidates: candidates
        ).text
        #expect(text.contains("卡2"))
        #expect(!text.contains("卡3"))
        #expect(text.contains("偏好2"))
        #expect(!text.contains("偏好3"))
    }

    @Test("task section contains the six JSON keys verbatim")
    func taskKeys() {
        let text = assembler.render(context: context(), candidates: candidates).text
        for key in ["\"profile\"", "\"stage\"", "\"move_id\"", "\"acknowledgment\"", "\"question\"", "\"stop\""] {
            #expect(text.contains(key), "\(key)")
        }
    }

    @Test("guard section carries the four rules")
    func guardSection() {
        let text = assembler.render(context: context(), candidates: candidates).text
        #expect(text.contains("只问一个问题"))
        #expect(text.contains("不提书名/作者/章节/原文/页码"))
        #expect(text.contains("不替用户总结"))
        #expect(text.contains("用户说停立即停"))
    }

    @Test("nil goal omits the goal line")
    func noGoal() {
        let text = assembler.render(context: context(goal: nil), candidates: candidates).text
        #expect(!text.contains("本次目标："))
        #expect(text.contains("[Context]"))
    }

    @Test("empty candidates keep the methodology heading without invented moves")
    func emptyCandidates() {
        let text = assembler.render(context: context(), candidates: []).text
        #expect(text.contains("当前阶段：clarify"))
        #expect(!text.contains("- lit_fict_narrator:"))
    }
}

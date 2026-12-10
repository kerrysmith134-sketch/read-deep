import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.4 — PromptAssembler.render
//
// Six sections in order: [System] [Profile] [Methodology] [Context] [Task]
// [Guard]. version "coach-v1"; sha256 = lowercase hex SHA-256 of text; fully
// deterministic; at most five candidates; JSON keys named verbatim in [Task].
// =============================================================================

@Suite("PromptAssembler")
struct PromptAssemblerTests {
    private let assembler = PromptAssembler()

    private var profile: ProfileContext {
        ProfileContext(genre: .literature, subgenre: "fiction", mode: .character, secondaryLens: .philosophy)
    }

    private var moves: [CoachMove] {
        [
            makeMove(id: "m1", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "区分叙述者知道什么"),
            makeMove(id: "m2", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "区分人物嘴上说的与真正想要的"),
            makeMove(id: "m3", genre: "any", stage: "clarify", move: "降抽象，给一个例子"),
        ]
    }

    private func context() -> CoachContext {
        makeContext(
            goal: "读懂人物真正的动机",
            profile: profile,
            stage: .clarify,
            recentTurns: [
                makeTurn(role: .user, content: "我觉得主角很矛盾"),
                makeTurn(role: .assistant, content: "你看到了哪一处矛盾？"),
            ],
            authorizedCards: [
                makeCard(title: "旧卡一", judgment: "判断一"),
                makeCard(title: "旧卡二", judgment: "判断二"),
            ],
            coachNotes: [
                CoachNoteSnapshot(text: "别讲书"),
                CoachNoteSnapshot(text: "多给时间"),
            ]
        )
    }

    private func render() -> PromptBundle {
        assembler.render(context: context(), candidates: moves)
    }

    // MARK: - Shape and version

    @Test("the six section headers appear in the documented order")
    func sixSectionsInOrder() {
        let text = render().text
        let headers = ["[System]", "[Profile]", "[Methodology]", "[Context]", "[Task]", "[Guard]"]
        var lastIndex = -1
        for header in headers {
            guard let range = text.range(of: header) else {
                Issue.record("missing section \(header)")
                return
            }
            let index = text.distance(from: text.startIndex, to: range.lowerBound)
            #expect(index > lastIndex, "\(header) must come after the previous section")
            lastIndex = index
        }
    }

    @Test("the prompt version is coach-v1")
    func version() {
        #expect(render().version == "coach-v1")
    }

    // MARK: - SHA-256

    @Test("sha256 is the lowercase 64-character hex digest of text")
    func sha256MatchesText() {
        let bundle = render()
        #expect(bundle.sha256.count == 64)
        #expect(bundle.sha256 == bundle.sha256.lowercased())
        let lowercaseHex = bundle.sha256.allSatisfy { $0.isHexDigit && !$0.isUppercase }
        #expect(lowercaseHex)
        #expect(bundle.sha256 == sha256Hex(bundle.text))
    }

    @Test("rendering the same input twice is byte-for-byte identical")
    func deterministic() {
        let context = context()
        let first = assembler.render(context: context, candidates: moves)
        let second = assembler.render(context: context, candidates: moves)
        #expect(first.text == second.text)
        #expect(first.sha256 == second.sha256)
    }

    @Test("a different context changes the digest")
    func sha256SensitiveToContext() {
        var changed = context()
        changed.goal = "换一个目标"
        let other = assembler.render(context: changed, candidates: moves)
        #expect(render().sha256 != other.sha256)
    }

    // MARK: - [Profile]

    @Test("the profile section carries genre and the optional short tags")
    func profileSection() {
        let text = render().text
        #expect(text.contains("genre: literature"))
        #expect(text.contains("fiction"))
        #expect(text.contains("character"))
        #expect(text.contains("philosophy"))
    }

    @Test("absent optional tags are simply not rendered")
    func profileSectionWithoutOptionals() {
        let context = makeContext(profile: ProfileContext(genre: .science), stage: .retell)
        let text = assembler.render(context: context, candidates: [makeMove(id: "m1", stage: "retell")]).text
        #expect(text.contains("genre: science"))
        #expect(!text.contains("subgenre"))
    }

    // MARK: - [Methodology]

    @Test("the methodology section names the current stage and one line per candidate")
    func methodologySection() {
        let text = render().text
        #expect(text.contains("当前阶段：clarify"))
        #expect(text.contains("- m1: 区分叙述者知道什么"))
        #expect(text.contains("- m2: 区分人物嘴上说的与真正想要的"))
        #expect(text.contains("- m3: 降抽象，给一个例子"))
    }

    @Test("at most five candidates are rendered, first five win")
    func candidateCapIsFive() {
        let many = (1...7).map { makeMove(id: "m\($0)", move: "招式\($0)") }
        let text = assembler.render(context: context(), candidates: many).text
        for index in 1...5 {
            #expect(text.contains("- m\(index): 招式\(index)"), "candidate m\(index) must be present")
        }
        for index in 6...7 {
            #expect(!text.contains("- m\(index): 招式\(index)"), "candidate m\(index) must be dropped")
        }
    }

    private func methodologySection(of text: String) -> String {
        guard let start = text.range(of: "[Methodology]"),
              let end = text.range(of: "[Context]", range: start.upperBound..<text.endIndex)
        else { return "" }
        return String(text[start.upperBound..<end.lowerBound])
    }

    @Test("fewer than three candidates are rendered as-is without padding")
    func fewerCandidatesRendered() {
        let two = [makeMove(id: "a", move: "甲"), makeMove(id: "b", move: "乙")]
        let text = assembler.render(context: context(), candidates: two).text
        #expect(text.contains("- a: 甲"))
        #expect(text.contains("- b: 乙"))
        // No fabricated third candidate line inside the methodology section.
        let candidateLines = methodologySection(of: text)
            .split(separator: "\n")
            .filter { $0.hasPrefix("- ") }
        #expect(candidateLines.count == 2)
    }

    // MARK: - [Context]

    @Test("the context section contains the goal")
    func contextGoal() {
        #expect(render().text.contains("读懂人物真正的动机"))
    }

    @Test("recent turns are rendered with the documented prefixes")
    func contextTurnPrefixes() {
        let text = render().text
        #expect(text.contains("用户："))
        #expect(text.contains("陪读："))
        #expect(text.contains("我觉得主角很矛盾"))
        #expect(text.contains("你看到了哪一处矛盾？"))
    }

    @Test("authorized cards are capped at three inside the prompt")
    func contextCardsCap() {
        var context = context()
        context.authorizedCards = (1...4).map { makeCard(title: "卡\($0)", judgment: "判\($0)") }
        let text = assembler.render(context: context, candidates: moves).text
        for index in 1...3 {
            #expect(text.contains("卡\(index)"))
            #expect(text.contains("判\(index)"))
        }
        #expect(!text.contains("卡4"))
    }

    @Test("coach notes are capped at three inside the prompt")
    func contextNotesCap() {
        var context = context()
        context.coachNotes = (1...4).map { CoachNoteSnapshot(text: "偏好\($0)") }
        let text = assembler.render(context: context, candidates: moves).text
        for index in 1...3 {
            #expect(text.contains("偏好\(index)"))
        }
        #expect(!text.contains("偏好4"))
    }

    // MARK: - [Task] and [Guard]

    @Test("the task section names every JSON key verbatim")
    func taskJSONKeys() {
        let text = render().text
        for key in ["\"profile\"", "\"stage\"", "\"move_id\"", "\"acknowledgment\"", "\"question\"", "\"stop\""] {
            #expect(text.contains(key), "missing JSON key \(key)")
        }
    }

    @Test("the guard section states the four hard rules")
    func guardRules() {
        let text = render().text
        #expect(text.contains("只问一个问题"))
        #expect(text.contains("不提书名"))
        #expect(text.contains("不替用户总结"))
        #expect(text.contains("立即停"))
    }

    @Test("the prompt never mentions book metadata keys")
    func noBookMetadata() {
        let text = render().text
        for token in ["ISBN", "isbn", "workKey", "章节号"] {
            #expect(!text.contains(token), "prompt must not contain \(token)")
        }
    }
}

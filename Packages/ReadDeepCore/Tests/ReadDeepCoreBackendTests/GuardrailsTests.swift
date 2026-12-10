import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/Guardrails")
struct GuardrailsTests {
    let guardrails = Guardrails()
    let candidates = [Fixtures.move("uni_example"), Fixtures.move("lit_fict_detail")]

    private func inspect(
        _ output: CoachOutput,
        context: CoachContext = Fixtures.context(),
        candidates: [CoachMove]? = nil
    ) -> GuardrailReport {
        guardrails.inspect(
            output,
            context: context,
            candidates: candidates ?? self.candidates
        )
    }

    @Test("a clean output has no violations")
    func clean() {
        let report = inspect(Fixtures.output())
        #expect(report.isClean)
        #expect(report.violations.isEmpty)
        #expect(report.details.isEmpty)
    }

    @Test("empty or whitespace-only question is a violation when not stopping")
    func emptyQuestion() {
        #expect(inspect(Fixtures.output(question: "")).violations == [.emptyQuestion])
        #expect(inspect(Fixtures.output(question: "  \n\t ")).violations == [.emptyQuestion])
    }

    @Test("more than one question mark is a violation")
    func multipleQuestionMarks() {
        let report = inspect(Fixtures.output(question: "你觉得他想要什么？他为什么会这样？"))
        #expect(report.violations.contains(.multipleQuestions))
        #expect(report.violations.count == 1)
    }

    @Test("coordinator plus two interrogatives is a violation even with one mark")
    func coordinatorMultiple() {
        let report = inspect(Fixtures.output(question: "你为什么这么想，同时他又怎么想？"))
        #expect(report.violations == [.multipleQuestions])
    }

    @Test("coordinator with only one interrogative stays clean")
    func coordinatorSingle() {
        let report = inspect(Fixtures.output(question: "你说他在逃避，同时又说他很勇敢，依据是什么？"))
        #expect(report.isClean)
    }

    @Test("two interrogatives without a coordinator are clean")
    func twoInterrogativesNoCoordinator() {
        let report = inspect(Fixtures.output(question: "你觉得他想要什么？"))
        #expect(report.isClean)
    }

    @Test("each banned phrase is flagged, case-insensitively")
    func bannedPhrases() {
        let phrases = ["作者认为", "作者想表达", "这一章", "这一节", "原文", "你已经理解了", "你已经正确理解"]
        for phrase in phrases {
            let report = inspect(Fixtures.output(question: "\(phrase)什么？"))
            #expect(report.violations.contains(.bannedPhrase), "\(phrase)")
        }
    }

    @Test("page reference pattern is flagged")
    func bannedPage() {
        #expect(inspect(Fixtures.output(question: "请看第 12 页，你怎么想？")).violations.contains(.bannedPhrase))
        #expect(inspect(Fixtures.output(question: "第3页那句话什么意思？")).violations.contains(.bannedPhrase))
        #expect(inspect(Fixtures.output(acknowledgment: "第 8 页写得清楚。")).violations.contains(.bannedPhrase))
    }

    @Test("chinese numerals are not a page reference")
    func chineseNumeralPage() {
        #expect(inspect(Fixtures.output(question: "第十二页讲了什么？")).isClean)
    }

    @Test("profile mismatch is flagged")
    func profileMismatch() {
        let report = inspect(Fixtures.output(profile: .science))
        #expect(report.violations == [.profileMismatch])
    }

    @Test("illegal stage transition is flagged")
    func illegalStage() {
        let report = inspect(Fixtures.output(stage: .challenge), context: Fixtures.context(stage: .retell))
        #expect(report.violations == [.illegalStageTransition])
    }

    @Test("legal two-step forward transition is accepted")
    func legalStage() {
        let report = inspect(Fixtures.output(stage: .reason), context: Fixtures.context(stage: .retell))
        #expect(report.isClean)
    }

    @Test("move outside the candidates is flagged")
    func moveNotInCandidates() {
        let report = inspect(Fixtures.output(moveID: "ghost_move"))
        #expect(report.violations == [.moveNotInCandidates])
    }

    @Test("missing acknowledgment is flagged when not stopping")
    func missingAcknowledgment() {
        let report = inspect(Fixtures.output(acknowledgment: " "))
        #expect(report.violations == [.missingAcknowledgment])
    }

    @Test("question over 120 characters is flagged")
    func questionTooLong() {
        let ok = String(repeating: "长", count: 120)
        let tooLong = String(repeating: "长", count: 121)
        #expect(inspect(Fixtures.output(question: ok)).isClean)
        #expect(inspect(Fixtures.output(question: tooLong)).violations == [.questionTooLong])
    }

    @Test("stop skips the five question-level checks")
    func stopSkipsQuestionChecks() {
        let output = Fixtures.output(
            profile: .science,
            stage: .challenge,
            moveID: "ghost_move",
            acknowledgment: "",
            question: "作者认为这一章原文第 3 页讲了什么？为什么？",
            stop: true
        )
        let report = guardrails.inspect(output, context: Fixtures.context(stage: .retell), candidates: candidates)
        #expect(report.violations == [.profileMismatch, .illegalStageTransition, .moveNotInCandidates])
        #expect(report.details.count == 3)
    }

    @Test("stop with a clean output is clean")
    func stopClean() {
        let report = inspect(Fixtures.output(acknowledgment: "", question: "", stop: true))
        #expect(report.isClean)
    }

    @Test("violations follow the documented order and details align")
    func ordering() {
        let output = Fixtures.output(
            profile: .science,
            stage: .challenge,
            moveID: "ghost_move",
            acknowledgment: "",
            question: String(repeating: "长", count: 121) + "？什么？",
            stop: false
        )
        let report = guardrails.inspect(output, context: Fixtures.context(stage: .retell), candidates: candidates)
        #expect(report.violations == [
            .multipleQuestions,
            .profileMismatch,
            .illegalStageTransition,
            .moveNotInCandidates,
            .missingAcknowledgment,
            .questionTooLong,
        ])
        #expect(report.details.count == report.violations.count)
        #expect(report.details.allSatisfy { !$0.isEmpty })
    }

    @Test("empty question counts as a violation only once")
    func deduplicated() {
        let report = inspect(Fixtures.output(question: ""))
        #expect(report.violations.filter { $0 == .emptyQuestion }.count == 1)
    }

    @Test("isSingleQuestion rejects empty and multi-question text")
    func singleQuestion() {
        #expect(!guardrails.isSingleQuestion(""))
        #expect(!guardrails.isSingleQuestion("  "))
        #expect(guardrails.isSingleQuestion("你觉得他真正想要什么？"))
        #expect(!guardrails.isSingleQuestion("你觉得他想要什么？他为什么这样？"))
        #expect(!guardrails.isSingleQuestion("你为什么这么想，同时他又怎么想？"))
    }
}

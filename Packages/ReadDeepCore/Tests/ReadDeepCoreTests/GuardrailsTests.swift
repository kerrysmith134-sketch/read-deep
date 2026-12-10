import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.2 — Guardrails.inspect / isSingleQuestion
//
// Checks run in this order, each violation recorded once, `details` parallel to
// `violations`:
//   emptyQuestion, multipleQuestions, bannedPhrase, profileMismatch,
//   illegalStageTransition, moveNotInCandidates, missingAcknowledgment,
//   questionTooLong
// stop == true skips the five content checks (empty/multiple/banned/ack/long).
// =============================================================================

@Suite("Guardrails")
struct GuardrailsTests {
    private let guardrails = Guardrails()
    private let context = makeContext(
        profile: ProfileContext(genre: .literature),
        stage: .clarify
    )
    private var candidates: [CoachMove] {
        [makeMove(id: "m1", genre: "literature", stage: "clarify", move: "问视角")]
    }

    private func inspect(_ output: CoachOutput) -> GuardrailReport {
        guardrails.inspect(output, context: context, candidates: candidates)
    }

    // MARK: - Clean baseline

    @Test("a clean output produces no violations and no details")
    func cleanOutput() {
        let report = inspect(makeOutput())
        #expect(report.isClean)
        #expect(report.violations.isEmpty)
        #expect(report.details.isEmpty)
    }

    // MARK: - emptyQuestion

    @Test("a blank question is a violation when stop is false")
    func emptyQuestionFlagged() {
        let report = inspect(makeOutput(question: "   "))
        #expect(report.violations.contains(.emptyQuestion))
    }

    @Test("emptyQuestion is skipped when stop is true")
    func emptyQuestionSkippedWhenStop() {
        let report = inspect(makeOutput(acknowledgment: "", question: "", stop: true))
        #expect(!report.violations.contains(.emptyQuestion))
        #expect(!report.violations.contains(.missingAcknowledgment))
    }

    // MARK: - multipleQuestions

    @Test("two question marks trigger multipleQuestions")
    func multipleQuestionsByQuestionMarks() {
        let report = inspect(makeOutput(question: "这段是谁在讲？为什么这样安排？"))
        #expect(report.violations.contains(.multipleQuestions))
    }

    @Test("full-width question marks count the same as ASCII ones")
    func multipleQuestionsFullWidth() {
        let report = inspect(makeOutput(question: "你怎么看？？"))
        #expect(report.violations.contains(.multipleQuestions))
    }

    @Test("coordinator plus two interrogatives triggers multipleQuestions without two marks")
    func multipleQuestionsByCoordinator() {
        let report = inspect(makeOutput(question: "你怎么看这件事，同时你为什么会这样想"))
        #expect(report.violations.contains(.multipleQuestions))
    }

    @Test("a coordinator with only one interrogative is not multipleQuestions")
    func coordinatorAloneIsFine() {
        let report = inspect(makeOutput(question: "你怎么看这件事，同时说说你的感受。"))
        #expect(!report.violations.contains(.multipleQuestions))
    }

    @Test("two interrogatives without a coordinator are not multipleQuestions")
    func interrogativesWithoutCoordinatorAreFine() {
        // "什么...怎么" joined by a comma is one cognitive task; SPEC only counts
        // the coordinator heuristic as a trigger.
        let report = inspect(makeOutput(question: "你觉得这一段什么最让你意外，怎么解释"))
        #expect(!report.violations.contains(.multipleQuestions))
    }

    @Test("an English coordinator with two Chinese interrogatives triggers multipleQuestions")
    func englishCoordinator() {
        let report = inspect(makeOutput(question: "你为什么这样想 and 怎么看这个细节"))
        #expect(report.violations.contains(.multipleQuestions))
    }

    // MARK: - bannedPhrase

    @Test("every banned phrase is detected in the question")
    func bannedPhrasesInQuestion() {
        let phrases = [
            "作者认为这里很好",
            "作者想表达的是孤独",
            "这一章讲了什么",
            "这一节很重要",
            "原文里是怎么写的",
            "你已经理解了",
            "你已经正确理解了",
        ]
        for phrase in phrases {
            let report = inspect(makeOutput(question: phrase))
            #expect(report.violations.contains(.bannedPhrase), "expected bannedPhrase for \(phrase)")
        }
    }

    @Test("page-number regex catches the documented variants")
    func pageNumberVariants() {
        for question in ["第12页说了什么", "第 12 页说了什么", "第3 页"] {
            let report = inspect(makeOutput(question: question))
            #expect(report.violations.contains(.bannedPhrase), "expected bannedPhrase for \(question)")
        }
    }

    @Test("page numbers written without digits are not treated as page references")
    func pageNumberBoundary() {
        for question in ["第三页讲了什么", "第 十二 页"] {
            let report = inspect(makeOutput(question: question))
            #expect(!report.violations.contains(.bannedPhrase), "unexpected bannedPhrase for \(question)")
        }
    }

    @Test("a banned phrase in the acknowledgment is also detected")
    func bannedPhraseInAcknowledgment() {
        let report = inspect(makeOutput(acknowledgment: "你已经理解了这一点。"))
        #expect(report.violations.contains(.bannedPhrase))
    }

    @Test("multiple banned phrases still record a single bannedPhrase violation")
    func bannedPhraseRecordedOnce() {
        let report = inspect(makeOutput(
            acknowledgment: "作者认为你说得对。",
            question: "这一章和原文的差别在哪？"
        ))
        #expect(report.violations.filter { $0 == .bannedPhrase }.count == 1)
    }

    // MARK: - profileMismatch / stage / move

    @Test("profile mismatch with the context is flagged")
    func profileMismatch() {
        let report = inspect(makeOutput(profile: .philosophy))
        #expect(report.violations.contains(.profileMismatch))
    }

    @Test("matching profile is not flagged")
    func profileMatch() {
        let report = inspect(makeOutput(profile: .literature))
        #expect(!report.violations.contains(.profileMismatch))
    }

    @Test("a stage jump beyond the stage machine is flagged")
    func illegalStageTransition() {
        // clarify -> transfer is neither adjacent, forward two, nor one step back.
        let report = inspect(makeOutput(stage: .transfer))
        #expect(report.violations.contains(.illegalStageTransition))
    }

    @Test("a legal stage transition is not flagged")
    func legalStageTransition() {
        let report = inspect(makeOutput(stage: .reason))
        #expect(!report.violations.contains(.illegalStageTransition))
    }

    @Test("wrapping up into internalize is a legal stage transition")
    func internalizeTransition() {
        let report = inspect(makeOutput(stage: .internalize, acknowledgment: "好。", question: "想带走哪一句？"))
        #expect(!report.violations.contains(.illegalStageTransition))
    }

    @Test("a move id outside the candidates is flagged")
    func moveNotInCandidates() {
        let report = inspect(makeOutput(moveID: "move-not-offered"))
        #expect(report.violations.contains(.moveNotInCandidates))
    }

    @Test("a move id from the candidates is accepted")
    func moveInCandidates() {
        let report = inspect(makeOutput(moveID: "m1"))
        #expect(!report.violations.contains(.moveNotInCandidates))
    }

    // MARK: - missingAcknowledgment / questionTooLong

    @Test("a blank acknowledgment is flagged when stop is false")
    func missingAcknowledgment() {
        let report = inspect(makeOutput(acknowledgment: "   "))
        #expect(report.violations.contains(.missingAcknowledgment))
    }

    @Test("a 121-character question is too long")
    func questionTooLong() {
        let report = inspect(makeOutput(question: String(repeating: "字", count: 121)))
        #expect(report.violations.contains(.questionTooLong))
    }

    @Test("a 120-character question is still allowed")
    func questionAtLimit() {
        let report = inspect(makeOutput(question: String(repeating: "字", count: 120)))
        #expect(!report.violations.contains(.questionTooLong))
    }

    // MARK: - stop = true

    @Test("stop=true skips every content check")
    func stopSkipsContentChecks() {
        let report = inspect(makeOutput(
            acknowledgment: "",
            question: "作者认为？这一章？" + String(repeating: "字", count: 200),
            stop: true
        ))
        #expect(report.isClean, "violations: \(report.violations)")
    }

    @Test("stop=true still flags a profile mismatch")
    func stopStillChecksProfile() {
        let report = inspect(makeOutput(profile: .science, stop: true))
        #expect(report.violations == [.profileMismatch])
    }

    @Test("stop=true still flags an illegal stage transition")
    func stopStillChecksStage() {
        let report = inspect(makeOutput(stage: .transfer, stop: true))
        #expect(report.violations == [.illegalStageTransition])
    }

    @Test("stop=true still flags a move outside the candidates")
    func stopStillChecksMove() {
        let report = inspect(makeOutput(moveID: "nope", stop: true))
        #expect(report.violations == [.moveNotInCandidates])
    }

    // MARK: - Report shape

    @Test("details are parallel to violations, in the same order, and non-empty")
    func detailsParallel() {
        let report = inspect(makeOutput(
            profile: .science,
            stage: .transfer,
            moveID: "nope",
            acknowledgment: "  ",
            question: "   "
        ))
        #expect(report.violations == [
            .emptyQuestion,
            .profileMismatch,
            .illegalStageTransition,
            .moveNotInCandidates,
            .missingAcknowledgment,
        ])
        #expect(report.details.count == report.violations.count)
        let detailsNonEmpty = report.details.allSatisfy { !$0.isEmpty }
        #expect(detailsNonEmpty)
    }

    @Test("the second violation cluster keeps the documented order")
    func detailsParallelSecondCluster() {
        let longQuestion = "这一章" + String(repeating: "字", count: 120) + "？为什么？"
        let report = inspect(makeOutput(
            profile: .history,
            moveID: "nope",
            acknowledgment: "我听到了。",
            question: longQuestion
        ))
        #expect(report.violations == [
            .multipleQuestions,
            .bannedPhrase,
            .profileMismatch,
            .moveNotInCandidates,
            .questionTooLong,
        ])
        #expect(report.details.count == report.violations.count)
    }

    @Test("no violation is recorded twice")
    func noDuplicateViolations() {
        let report = inspect(makeOutput(question: "这一章和原文有什么区别？为什么？"))
        let unique = Set(report.violations)
        #expect(unique.count == report.violations.count)
    }

    // MARK: - isSingleQuestion

    @Test("isSingleQuestion accepts one clear question")
    func singleQuestionAccepted() {
        #expect(guardrails.isSingleQuestion("这段是谁在讲？"))
        #expect(guardrails.isSingleQuestion("你注意到了哪个细节"))
    }

    @Test("isSingleQuestion rejects empty input")
    func singleQuestionRejectsEmpty() {
        #expect(!guardrails.isSingleQuestion(""))
        #expect(!guardrails.isSingleQuestion("   "))
    }

    @Test("isSingleQuestion rejects two question marks")
    func singleQuestionRejectsTwoMarks() {
        #expect(!guardrails.isSingleQuestion("是谁在讲？你为什么这么看？"))
    }

    @Test("isSingleQuestion rejects coordinator plus two interrogatives")
    func singleQuestionRejectsCoordinator() {
        #expect(!guardrails.isSingleQuestion("你怎么看，同时你为什么会这样想"))
    }

    @Test("isSingleQuestion treats a plain statement as a single task")
    func singleQuestionPlainStatement() {
        // SPEC: non-empty and no multiple-question trigger -> true, even without "?".
        #expect(guardrails.isSingleQuestion("说说你看到的细节。"))
    }
}

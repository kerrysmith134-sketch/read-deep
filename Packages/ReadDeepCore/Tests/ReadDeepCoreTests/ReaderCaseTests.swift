import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Reader case value")
struct ReaderCaseValueTests {
    @Test("round 1: value round-trips through Codable")
    func roundTrip() throws {
        let turnID = UUID()
        let sessionID = UUID()
        let created = Date(timeIntervalSince1970: 1_800_000_000)
        let value = ReaderCase(
            turnID: turnID,
            sessionID: sessionID,
            profile: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            signal: .missed,
            situation: "我觉得他说得不对",
            createdAt: created
        )
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(ReaderCase.self, from: data)
        #expect(decoded == value)
        #expect(decoded.id == value.id)
        #expect(decoded.turnID == turnID)
        #expect(decoded.profile == .philosophy)
        #expect(decoded.signal == .missed)
    }
}

@Suite("Reader case builder")
struct ReaderCaseBuilderTests {
    private let turnID = UUID()
    private let sessionID = UUID()
    private let created = Date(timeIntervalSince1970: 1_800_000_000)

    func feedback(_ signal: FeedbackSignal, createdAt: Date? = nil) -> FeedbackRecord {
        FeedbackRecord(
            sessionID: sessionID,
            turnID: turnID,
            signal: signal,
            createdAt: createdAt ?? created
        )
    }

    @Test("round 2: skipped feedback never becomes a reader case")
    func skippedIsNotACase() {
        let builder = ReaderCaseBuilder()
        let made = builder.make(
            feedback: feedback(.skipped),
            profile: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            userText: "我觉得他说得不对"
        )
        #expect(made == nil)
    }
    @Test("round 3: helped feedback becomes a positive case with the turn's context")
    func helpedMakesCase() throws {
        let made = try #require(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            userText: "我觉得他说得不对"
        ))
        #expect(made.profile == .philosophy)
        #expect(made.stage == .challenge)
        #expect(made.moveID == "phil_objection")
        #expect(made.signal == .helped)
        #expect(made.situation == "我觉得他说得不对")
        #expect(made.turnID == turnID)
        #expect(made.sessionID == sessionID)
        #expect(made.createdAt == created)
    }
    @Test("round 4: missed and lecture feedback keep their negative signal")
    func negativeSignalsMakeCases() throws {
        for signal in [FeedbackSignal.missed, .lecture] {
            let made = try #require(ReaderCaseBuilder().make(
                feedback: feedback(signal),
                profile: .science,
                stage: .reason,
                moveID: "sci_method",
                userText: "这个实验的样本太小"
            ))
            #expect(made.signal == signal)
            #expect(made.moveID == "sci_method")
        }
    }
    @Test("round 5: situation is trimmed and capped at 80 characters")
    func situationTrimming() throws {
        let long = "  " + String(repeating: "字", count: 100) + "  "
        let made = try #require(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "prac_claim",
            userText: long
        ))
        #expect(made.situation.count == 80)
        #expect(!made.situation.hasPrefix(" "))

        let short = try #require(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "prac_claim",
            userText: "  我  说  "
        ))
        #expect(short.situation == "我  说")
    }
    @Test("round 6: a case needs a non-empty move id, trimmed")
    func moveIDRequired() throws {
        #expect(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "   ",
            userText: "一句话"
        ) == nil)

        let made = try #require(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "  prac_claim  ",
            userText: "一句话"
        ))
        #expect(made.moveID == "prac_claim")
    }
    @Test("round 21: a blank situation never becomes a reader case")
    func blankSituationRejected() {
        let made = ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "prac_claim",
            userText: "  \n  "
        )
        #expect(made == nil)
    }

    @Test("round 22: newlines inside a situation collapse to single spaces")
    func situationWhitespaceCollapsed() throws {
        let made = try #require(ReaderCaseBuilder().make(
            feedback: feedback(.helped),
            profile: .practical,
            stage: .retell,
            moveID: "prac_claim",
            userText: "第一行\n\n  第二行\t第三行"
        ))
        #expect(made.situation == "第一行 第二行 第三行")
        #expect(!made.situation.contains("\n"))
    }

}

@Suite("Reader case retriever")
struct ReaderCaseRetrieverTests {
    private func makeCase(
        _ signal: FeedbackSignal,
        profile: GenreProfile = .philosophy,
        stage: ReadingStage = .challenge,
        move: String = "phil_objection",
        at seconds: TimeInterval = 1_800_000_000,
        text: String = "我觉得他说得不对"
    ) -> ReaderCase {
        ReaderCase(
            profile: profile,
            stage: stage,
            moveID: move,
            signal: signal,
            situation: text,
            createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    private let retriever = ReaderCaseRetriever()

    @Test("round 7: only cases from the same genre are retrieved")
    func sameProfileOnly() {
        let mine = makeCase(.helped, profile: .philosophy)
        let other = makeCase(.helped, profile: .science)
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [mine, other]
        )
        #expect(selection.positives.map(\.id) == [mine.id])
        #expect(selection.negatives.isEmpty)
    }
    @Test("round 8: helped is positive; missed and lecture are negative")
    func partition() {
        let helped = makeCase(.helped, at: 1)
        let missed = makeCase(.missed, at: 2)
        let lecture = makeCase(.lecture, at: 3)
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [helped, missed, lecture]
        )
        #expect(selection.positives.map(\.id) == [helped.id])
        #expect(Set(selection.negatives.map(\.id)) == [missed.id, lecture.id])
    }
    @Test("round 9: cases from the current stage rank first")
    func prefersSameStage() {
        let otherStage = makeCase(.helped, stage: .retell, at: 100)
        let sameStage = makeCase(.helped, stage: .challenge, at: 1)
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [otherStage, sameStage]
        )
        #expect(selection.positives.first?.id == sameStage.id)
    }
    @Test("round 10: the same move ranks above another move in the same stage")
    func prefersSameMove() {
        let otherMove = makeCase(.helped, stage: .challenge, move: "phil_other", at: 100)
        let sameMove = makeCase(.helped, stage: .challenge, move: "phil_objection", at: 1)
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [otherMove, sameMove]
        )
        #expect(selection.positives.first?.id == sameMove.id)
    }
    @Test("round 11: among equally close cases, the newest comes first")
    func recencyTieBreak() {
        let older = makeCase(.helped, at: 1)
        let newer = makeCase(.helped, at: 100)
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [older, newer]
        )
        #expect(selection.positives.first?.id == newer.id)
    }
    @Test("round 12: at most two positive and two negative cases by default")
    func defaultLimit() {
        let positives = (0..<3).map { makeCase(.helped, at: Double($0 + 1)) }
        let negatives = (0..<3).map { makeCase(.missed, at: Double($0 + 1)) }
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: positives + negatives
        )
        #expect(selection.positives.count == 2)
        #expect(selection.negatives.count == 2)
    }
    @Test("round 13: a negative limit clamps to zero instead of trapping")
    func negativeLimit() {
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [makeCase(.helped), makeCase(.missed)],
            limit: -1
        )
        #expect(selection.positives.isEmpty)
        #expect(selection.negatives.isEmpty)
    }
    @Test("round 14: duplicate feedback for one turn keeps only the newest case")
    func duplicateTurnDeduped() {
        let turn = UUID()
        let older = ReaderCase(
            turnID: turn, profile: .philosophy, stage: .challenge,
            moveID: "phil_objection", signal: .missed,
            situation: "旧反馈", createdAt: Date(timeIntervalSince1970: 1)
        )
        let newer = ReaderCase(
            turnID: turn, profile: .philosophy, stage: .challenge,
            moveID: "phil_objection", signal: .helped,
            situation: "改口了", createdAt: Date(timeIntervalSince1970: 100)
        )
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [older, newer]
        )
        #expect(selection.positives.map(\.id) == [newer.id])
        #expect(selection.negatives.isEmpty)
    }
    @Test("round 24: retrieval ignores cases whose situation is blank")
    func blankSituationNotRetrieved() {
        let blank = makeCase(.helped, text: "   ")
        let good = makeCase(.helped, text: "有内容")
        let selection = retriever.retrieve(
            for: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            from: [blank, good]
        )
        #expect(selection.positives.map(\.id) == [good.id])
    }

}

@Suite("Reader case storage")
struct ReaderCaseStorageTests {
    private func readerCase(
        _ signal: FeedbackSignal,
        at seconds: TimeInterval,
        turn: UUID? = nil,
        situation: String = "情境"
    ) -> ReaderCase {
        ReaderCase(
            turnID: turn,
            profile: .practical,
            stage: .transfer,
            moveID: "prac_next_step",
            signal: signal,
            situation: situation,
            createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    @Test("round 15: in-memory log returns cases newest first")
    func inMemoryNewestFirst() async {
        let log = InMemoryReaderCaseLog()
        let older = readerCase(.helped, at: 1)
        let newer = readerCase(.missed, at: 2)
        await log.logReaderCase(older)
        await log.logReaderCase(newer)
        let all = await log.readerCases()
        #expect(all.map(\.id) == [newer.id, older.id])
        #expect(all.first?.situation == "情境")
        #expect(all.first?.moveID == "prac_next_step")
    }
    @Test("round 16: in-memory deletes one case and erases the rest")
    func inMemoryDelete() async {
        let log = InMemoryReaderCaseLog()
        let first = readerCase(.helped, at: 1)
        let second = readerCase(.missed, at: 2)
        await log.logReaderCase(first)
        await log.logReaderCase(second)

        await log.deleteReaderCase(id: second.id)
        #expect(await log.readerCases().map(\.id) == [first.id])

        #expect(await log.eraseAllReaderCases() == 1)
        #expect(await log.readerCases().isEmpty)
    }
    @Test("round 17: store persists reader cases across a reopen")
    func storePersists() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = readerCase(.helped, at: 1)
        let second = readerCase(.missed, at: 2)

        try await withOnDiskStore(database) { store in
            await store.logReaderCase(first)
            await store.logReaderCase(second)
            #expect(await store.readerCases().map(\.id) == [second.id, first.id])
        }

        try await withOnDiskStore(database) { store in
            let cases = await store.readerCases()
            #expect(cases.count == 2)
            #expect(cases.first?.id == second.id)
            #expect(cases.first?.moveID == "prac_next_step")
            #expect(cases.first?.signal == .missed)
            #expect(cases.first?.situation == "情境")
            #expect(cases.first?.profile == .practical)
            #expect(cases.first?.stage == .transfer)
            #expect(cases.first?.turnID == nil)
        }
    }
    @Test("round 23: the in-memory library keeps only the 200 newest cases")
    func libraryCap() async {
        let log = InMemoryReaderCaseLog()
        for index in 0..<202 {
            await log.logReaderCase(ReaderCase(
                profile: .practical,
                stage: .transfer,
                moveID: "prac_next_step",
                signal: .helped,
                situation: "s\(index)",
                createdAt: Date(timeIntervalSince1970: Double(index))
            ))
        }
        let all = await log.readerCases()
        #expect(all.count == ReaderCaseLimit.maxStored)
        #expect(all.count == 200)
        #expect(all.first?.createdAt == Date(timeIntervalSince1970: 201))
        #expect(all.last?.createdAt == Date(timeIntervalSince1970: 2))
    }

}

@Suite("Reader case store deletes")
struct ReaderCaseStoreDeleteTests {
    @Test("store deletion survives a reopen and erase-all clears the table")
    func storeDeletes() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = ReaderCase(profile: .practical, stage: .transfer, moveID: "prac_next_step", signal: .helped, situation: "一", createdAt: Date(timeIntervalSince1970: 1))
        let second = ReaderCase(profile: .practical, stage: .transfer, moveID: "prac_next_step", signal: .missed, situation: "二", createdAt: Date(timeIntervalSince1970: 2))

        try await withOnDiskStore(database) { store in
            await store.logReaderCase(first)
            await store.logReaderCase(second)
            await store.deleteReaderCase(id: second.id)
            #expect(await store.readerCases().map(\.id) == [first.id])
        }
        try await withOnDiskStore(database) { store in
            #expect(await store.readerCases().map(\.id) == [first.id])
            #expect(await store.eraseAllReaderCases() == 1)
            #expect(await store.readerCases().isEmpty)
        }
        try await withOnDiskStore(database) { store in
            #expect(await store.readerCases().isEmpty)
        }
    }
}

@Suite("Reader case context")
struct ReaderCaseContextTests {
    @Test("round 18: CoachContext defaults to no reader cases")
    func defaultEmpty() {
        let context = CoachContext(profile: ProfileContext(genre: .philosophy))
        #expect(context.readerCases.isEmpty)
        #expect(context.readerCases.positives.isEmpty)
        #expect(context.readerCases.negatives.isEmpty)
    }
}

@Suite("Reader case context builder")
struct ReaderCaseContextBuilderTests {
    @Test("round 19: ContextBuilder passes the reader case selection through")
    func passesSelection() {
        let positive = ReaderCase(
            profile: .philosophy,
            stage: .challenge,
            moveID: "phil_objection",
            signal: .helped,
            situation: "我觉得他说得不对"
        )
        let selection = ReaderCaseSelection(positives: [positive])
        let context = ContextBuilder().build(
            goal: nil,
            profile: ProfileContext(genre: .philosophy),
            stage: .challenge,
            turns: [],
            cards: [],
            notes: [],
            readerCases: selection
        )
        #expect(context.readerCases == selection)
    }
}

@Suite("Reader case prompt")
struct ReaderCasePromptTests {
    private let assembler = PromptAssembler()

    private func makeReaderCase(_ signal: FeedbackSignal, situation: String, move: String = "phil_objection") -> ReaderCase {
        ReaderCase(
            profile: .philosophy,
            stage: .challenge,
            moveID: move,
            signal: signal,
            situation: situation,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func render(_ selection: ReaderCaseSelection) -> String {
        var context = makeContext(profile: ProfileContext(genre: .philosophy), stage: .challenge)
        context.readerCases = selection
        return assembler.render(
            context: context,
            candidates: [makeMove(id: "m1", genre: "philosophy", stage: "challenge", move: "反驳")]
        ).text
    }

    @Test("round 20: prompt renders positive and negative reader cases")
    func rendersCases() {
        let selection = ReaderCaseSelection(
            positives: [makeReaderCase(.helped, situation: "我觉得他说得不对")],
            negatives: [makeReaderCase(.missed, situation: "太空了")]
        )
        let text = render(selection)
        #expect(text.contains("这个读者过去类似情境"))
        #expect(text.contains("+ 当他说「我觉得他说得不对」时，你用了 phil_objection；他说：帮到了。"))
        #expect(text.contains("- 当他说「太空了」时，你用了 phil_objection；他说：没接住。"))
        #expect(text.contains("是偏好，不是事实"))
    }
}

@Suite("Reader case end to end")
struct ReaderCaseEndToEndTests {
    @Test("reader cases reach the CoachService prompt sent to the model")
    func promptReachesLLM() async throws {
        var context = makeContext(profile: ProfileContext(genre: .philosophy), stage: .challenge)
        context.readerCases = ReaderCaseSelection(
            positives: [
                ReaderCase(
                    profile: .philosophy,
                    stage: .challenge,
                    moveID: "m1",
                    signal: .helped,
                    situation: "我上次这样说"
                ),
            ]
        )
        let mock = MockLLMClient(steps: [
            .events([.delta(coachJSON(profile: "philosophy", stage: "challenge", moveID: "m1"))]),
        ])
        let service = CoachService(llm: mock, model: "test-model")
        _ = try await service.respond(
            context: context,
            candidates: [makeMove(id: "m1", genre: "philosophy", stage: "challenge", move: "问一句")]
        )
        let prompt = await mock.requests().first?.messages.first?.content ?? ""
        #expect(prompt.contains("这个读者过去类似情境"))
        #expect(prompt.contains("+ 当他说「我上次这样说」时，你用了 m1；他说：帮到了。"))
    }
}

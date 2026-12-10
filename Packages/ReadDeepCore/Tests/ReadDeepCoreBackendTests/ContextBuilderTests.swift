import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/ContextBuilder")
struct ContextBuilderTests {
    let builder = ContextBuilder()

    @Test("goal keeps only the first line, trimmed")
    func goalFirstLine() {
        let context = builder.build(
            goal: "  弄懂第三章的论证  \n第二行不该出现",
            profile: ProfileContext(genre: .philosophy),
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal == "弄懂第三章的论证")
    }

    @Test("goal is truncated to 120 characters")
    func goalTruncated() {
        let long = String(repeating: "长", count: 121)
        let context = builder.build(
            goal: long,
            profile: ProfileContext(genre: .practical),
            stage: .clarify,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal?.count == 120)
        #expect(context.goal == String(repeating: "长", count: 120))

        let emoji = String(repeating: "📚", count: 121)
        let emojiContext = builder.build(
            goal: emoji,
            profile: ProfileContext(genre: .practical),
            stage: .clarify,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(emojiContext.goal?.count == 120)
    }

    @Test("blank goal becomes nil")
    func blankGoal() {
        for goal in [nil, "", "   ", "\n\t  \n"] as [String?] {
            let context = builder.build(
                goal: goal,
                profile: ProfileContext(genre: .literature),
                stage: .retell,
                turns: [],
                cards: [],
                notes: []
            )
            #expect(context.goal == nil)
        }
    }

    @Test("exactly 120 characters is kept intact")
    func goalExactlyLimit() {
        let exact = String(repeating: "字", count: 120)
        let context = builder.build(
            goal: exact,
            profile: ProfileContext(genre: .literature),
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal == exact)
    }

    @Test("recentTurns keeps the last 6 in order")
    func recentTurns() {
        let turns = (0..<10).map { Fixtures.userTurn("第\($0)轮") }
        let context = builder.build(
            goal: nil,
            profile: ProfileContext(genre: .literature),
            stage: .retell,
            turns: turns,
            cards: [],
            notes: []
        )
        #expect(context.recentTurns.count == 6)
        #expect(context.recentTurns.map(\.content) == ["第4轮", "第5轮", "第6轮", "第7轮", "第8轮", "第9轮"])
    }

    @Test("custom limits cap turns and keep chronological order")
    func customTurnLimit() {
        let custom = ContextBuilder(limits: ContextLimits(recentTurns: 2, authorizedCards: 1, coachNotes: 1))
        let turns = (0..<4).map { Fixtures.userTurn("t\($0)") }
        let context = custom.build(
            goal: nil,
            profile: ProfileContext(genre: .science),
            stage: .reason,
            turns: turns,
            cards: [],
            notes: []
        )
        #expect(context.recentTurns.map(\.content) == ["t2", "t3"])
    }

    @Test("authorizedCards keeps the first 3 in order")
    func authorizedCards() {
        let cards = (0..<5).map { CardSnapshot(title: "卡\($0)", expression: "表达\($0)") }
        let context = builder.build(
            goal: nil,
            profile: ProfileContext(genre: .literature),
            stage: .challenge,
            turns: [],
            cards: cards,
            notes: []
        )
        #expect(context.authorizedCards.map(\.title) == ["卡0", "卡1", "卡2"])
    }

    @Test("coachNotes drops disabled notes and caps at 3")
    func coachNotes() {
        let notes = [
            CoachNoteSnapshot(text: "a", enabled: true),
            CoachNoteSnapshot(text: "b", enabled: false),
            CoachNoteSnapshot(text: "c", enabled: true),
            CoachNoteSnapshot(text: "d", enabled: true),
            CoachNoteSnapshot(text: "e", enabled: true),
        ]
        let context = builder.build(
            goal: nil,
            profile: ProfileContext(genre: .history),
            stage: .transfer,
            turns: [],
            cards: [],
            notes: notes
        )
        #expect(context.coachNotes.map(\.text) == ["a", "c", "d"])
    }

    @Test("profile and stage are preserved verbatim")
    func passthrough() {
        let profile = ProfileContext(genre: .mathematics, subgenre: "algebra", mode: .proof)
        let context = builder.build(
            goal: nil,
            profile: profile,
            stage: .challenge,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.profile == profile)
        #expect(context.stage == .challenge)
    }

    @Test("empty inputs produce an empty context, never nil-filled extras")
    func emptyInputs() {
        let context = builder.build(
            goal: nil,
            profile: ProfileContext(genre: .practical),
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal == nil)
        #expect(context.recentTurns.isEmpty)
        #expect(context.authorizedCards.isEmpty)
        #expect(context.coachNotes.isEmpty)
    }
}

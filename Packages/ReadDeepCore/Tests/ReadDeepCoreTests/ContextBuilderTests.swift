import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.3 — ContextBuilder.build
//
// - goal: first line, trimmed, truncated to 120 Characters, nil when empty
// - recentTurns: last limits.recentTurns, chronological order preserved
// - authorizedCards: first limits.authorizedCards
// - coachNotes: enabled only, first limits.coachNotes
// - stage/profile preserved; no book metadata fields may exist
// =============================================================================

@Suite("ContextBuilder")
struct ContextBuilderTests {
    private let builder = ContextBuilder()
    private let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)

    // MARK: - Shape

    @Test("stage and profile are preserved verbatim")
    func preservesProfileAndStage() {
        let context = builder.build(
            goal: "目标",
            profile: profile,
            stage: .challenge,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.profile == profile)
        #expect(context.stage == .challenge)
    }

    @Test("the context exposes exactly the eight whitelisted fields and no book metadata")
    func noBookMetadataFields() {
        let context = builder.build(
            goal: nil,
            profile: profile,
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        let labels = Mirror(reflecting: context).children.compactMap(\.label)
        #expect(labels == ["goal", "profile", "stage", "recentTurns", "authorizedCards", "coachNotes", "readerCases", "repair"])

        // The reader's own cases are a whitelisted context input too. They may
        // carry a situation, a move id and a feedback signal — never a book.
        let sample = ReaderCase(
            profile: .literature,
            stage: .retell,
            moveID: "m1",
            signal: .helped,
            situation: "一句话"
        )
        let caseLabels = Mirror(reflecting: sample).children.compactMap(\.label)
        for forbidden in ["title", "author", "bookID", "bookTitle", "authorName"] {
            #expect(!caseLabels.contains(forbidden))
        }
    }

    // MARK: - goal

    @Test("a missing goal stays nil")
    func goalNil() {
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: [], notes: [])
        #expect(context.goal == nil)
    }

    @Test("an empty or whitespace-only goal becomes nil")
    func goalEmptyBecomesNil() {
        for goal in ["", "   ", "\n", "  \n\t  "] {
            let context = builder.build(goal: goal, profile: profile, stage: .retell, turns: [], cards: [], notes: [])
            #expect(context.goal == nil, "goal \(goal.debugDescription) should be nil")
        }
    }

    @Test("the goal keeps only its first line")
    func goalFirstLineOnly() {
        let context = builder.build(
            goal: "第一条目标\n第二条目标\n第三条",
            profile: profile,
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal == "第一条目标")
    }

    @Test("the goal is trimmed before being kept")
    func goalTrimmed() {
        let context = builder.build(
            goal: "   读懂论证的第二步   \n多余的",
            profile: profile,
            stage: .retell,
            turns: [],
            cards: [],
            notes: []
        )
        #expect(context.goal == "读懂论证的第二步")
    }

    @Test("a 121-character goal is truncated to exactly 120 characters")
    func goalTruncated() {
        let goal = String(repeating: "字", count: 121)
        let context = builder.build(goal: goal, profile: profile, stage: .retell, turns: [], cards: [], notes: [])
        #expect(context.goal?.count == 120)
        #expect(context.goal == String(goal.prefix(120)))
    }

    @Test("truncation counts Characters, not UTF-8 bytes")
    func goalTruncationByCharacter() {
        let goal = String(repeating: "📚", count: 130)
        let context = builder.build(goal: goal, profile: profile, stage: .retell, turns: [], cards: [], notes: [])
        #expect(context.goal?.count == 120)
        #expect(context.goal == String(repeating: "📚", count: 120))
    }

    @Test("a goal of exactly 120 characters is untouched")
    func goalAtLimit() {
        let goal = String(repeating: "字", count: 120)
        let context = builder.build(goal: goal, profile: profile, stage: .retell, turns: [], cards: [], notes: [])
        #expect(context.goal == goal)
    }

    // MARK: - recentTurns

    @Test("recentTurns keeps the last six of eight, in chronological order")
    func recentTurnsLastSix() {
        let turns = (1...8).map { makeTurn(content: "t\($0)") }
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: turns, cards: [], notes: [])
        #expect(context.recentTurns.map(\.content) == ["t3", "t4", "t5", "t6", "t7", "t8"])
    }

    @Test("recentTurns leaves fewer than six turns untouched")
    func recentTurnsUnderLimit() {
        let turns = (1...3).map { makeTurn(content: "t\($0)") }
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: turns, cards: [], notes: [])
        #expect(context.recentTurns.map(\.content) == ["t1", "t2", "t3"])
    }

    @Test("recentTurns honours a custom limit")
    func recentTurnsCustomLimit() {
        let local = ContextBuilder(limits: ContextLimits(recentTurns: 2, authorizedCards: 3, coachNotes: 3))
        let turns = (1...5).map { makeTurn(content: "t\($0)") }
        let context = local.build(goal: nil, profile: profile, stage: .retell, turns: turns, cards: [], notes: [])
        #expect(context.recentTurns.map(\.content) == ["t4", "t5"])
    }

    @Test("recentTurns keeps every user/assistant turn including streaming ones")
    func recentTurnsRolesUnchanged() {
        let turns = [
            makeTurn(role: .user, content: "u1"),
            makeTurn(role: .assistant, content: "a1", status: .streaming),
        ]
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: turns, cards: [], notes: [])
        #expect(context.recentTurns == turns)
    }

    // MARK: - authorizedCards

    @Test("authorizedCards keeps the first three in the given order")
    func cardsFirstThree() {
        let cards = (1...4).map { makeCard(title: "c\($0)") }
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: cards, notes: [])
        #expect(context.authorizedCards.map(\.title) == ["c1", "c2", "c3"])
    }

    @Test("authorizedCards keeps fewer than three cards untouched")
    func cardsUnderLimit() {
        let cards = [makeCard(title: "c1"), makeCard(title: "c2")]
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: cards, notes: [])
        #expect(context.authorizedCards.map(\.title) == ["c1", "c2"])
    }

    // MARK: - coachNotes

    @Test("coachNotes keeps enabled notes only")
    func notesEnabledOnly() {
        let notes = [
            CoachNoteSnapshot(text: "n1", enabled: true),
            CoachNoteSnapshot(text: "n2", enabled: false),
            CoachNoteSnapshot(text: "n3", enabled: true),
        ]
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: [], notes: notes)
        #expect(context.coachNotes.map(\.text) == ["n1", "n3"])
    }

    @Test("coachNotes keeps the first three enabled notes")
    func notesFirstThree() {
        let notes = [
            CoachNoteSnapshot(text: "n1", enabled: true),
            CoachNoteSnapshot(text: "n2", enabled: true),
            CoachNoteSnapshot(text: "n3", enabled: false),
            CoachNoteSnapshot(text: "n4", enabled: true),
            CoachNoteSnapshot(text: "n5", enabled: true),
        ]
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: [], notes: notes)
        #expect(context.coachNotes.map(\.text) == ["n1", "n2", "n4"])
    }

    @Test("disabled notes alone produce an empty list")
    func notesAllDisabled() {
        let notes = [
            CoachNoteSnapshot(text: "n1", enabled: false),
            CoachNoteSnapshot(text: "n2", enabled: false),
        ]
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: [], notes: notes)
        #expect(context.coachNotes.isEmpty)
    }

    @Test("authorizedCards never grow past the limit even with many inputs")
    func cardsNeverExceedLimit() {
        let cards = (1...20).map { makeCard(title: "c\($0)") }
        let context = builder.build(goal: nil, profile: profile, stage: .retell, turns: [], cards: cards, notes: [])
        #expect(context.authorizedCards.count == 3)
        #expect(context.authorizedCards.map(\.title) == ["c1", "c2", "c3"])
    }
}

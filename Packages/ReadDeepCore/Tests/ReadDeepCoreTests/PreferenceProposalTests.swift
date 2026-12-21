import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Preference proposal")
struct PreferenceProposalTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let engine = PreferenceProposalEngine()

    private func at(minutesAgo: Double) -> Date {
        now.addingTimeInterval(-minutesAgo * 60)
    }

    private func rc(_ signal: FeedbackSignal, at minutesAgo: Double) -> ReaderCase {
        ReaderCase(
            profile: .practical,
            stage: .retell,
            moveID: "prac_claim",
            signal: signal,
            situation: "我自己的想法",
            createdAt: at(minutesAgo: minutesAgo)
        )
    }

    @Test("round 1: fewer than three cases never proposes a preference")
    func needsThreeCases() {
        let cases = [rc(.helped, at: 30), rc(.helped, at: 20)]
        let proposal = engine.propose(cases: cases, existingNotes: [], dismissedIDs: [], now: now)
        #expect(proposal == nil)
    }
    @Test("round 2: three helped reactions propose a preference with stable identity")
    func helpedProposal() throws {
        let a = rc(.helped, at: 30)
        let b = rc(.helped, at: 20)
        let c = rc(.helped, at: 10)
        let proposal = try #require(engine.propose(cases: [a, b, c], existingNotes: [], dismissedIDs: [], now: now))
        #expect(proposal.signal == .helped)
        #expect(proposal.text == PreferenceProposalEngine.template(for: .helped))
        #expect(proposal.evidenceIDs == [c.id, b.id, a.id])
        #expect(proposal.createdAt == at(minutesAgo: 10))
        let again = engine.propose(cases: [a, b, c], existingNotes: [], dismissedIDs: [], now: now)
        #expect(again?.id == proposal.id)
    }

    @Test("round 3: a mixed latest three never proposes")
    func mixedSignals() {
        let cases = [rc(.missed, at: 30), rc(.helped, at: 20), rc(.missed, at: 10)]
        let proposal = engine.propose(cases: cases, existingNotes: [], dismissedIDs: [], now: now)
        #expect(proposal == nil)
    }

    @Test("round 4: a streak older than the lookback window is stale")
    func staleStreak() {
        let old = 20.0 * 24 * 60
        let cases = [rc(.helped, at: old + 2), rc(.helped, at: old + 1), rc(.helped, at: old)]
        let proposal = engine.propose(cases: cases, existingNotes: [], dismissedIDs: [], now: now)
        #expect(proposal == nil)
    }

    @Test("round 5: a dismissed proposal is not shown again")
    func dismissed() throws {
        let cases = [rc(.helped, at: 30), rc(.helped, at: 20), rc(.helped, at: 10)]
        let first = try #require(engine.propose(cases: cases, existingNotes: [], dismissedIDs: [], now: now))
        let again = engine.propose(cases: cases, existingNotes: [], dismissedIDs: [first.id], now: now)
        #expect(again == nil)
    }

    @Test("round 6: an existing note with the same text suppresses the proposal")
    func existingNote() {
        let cases = [rc(.helped, at: 30), rc(.helped, at: 20), rc(.helped, at: 10)]
        let text = PreferenceProposalEngine.template(for: .helped)!
        let proposal = engine.propose(
            cases: cases,
            existingNotes: [CoachNoteSnapshot(text: text)],
            dismissedIDs: [],
            now: now
        )
        #expect(proposal == nil)
    }

    @Test("round 7: a full notebook (five notes) blocks new proposals")
    func notesFull() {
        let cases = [rc(.helped, at: 30), rc(.helped, at: 20), rc(.helped, at: 10)]
        let notes = (0..<5).map { CoachNoteSnapshot(text: "已有偏好 \($0)") }
        let proposal = engine.propose(cases: cases, existingNotes: notes, dismissedIDs: [], now: now)
        #expect(proposal == nil)
    }

    @Test("skipped feedback neither counts nor breaks a streak")
    func skippedIgnored() throws {
        let cases = [rc(.helped, at: 30), rc(.helped, at: 20), rc(.helped, at: 10), rc(.skipped, at: 5)]
        let proposal = try #require(engine.propose(cases: cases, existingNotes: [], dismissedIDs: [], now: now))
        #expect(proposal.evidenceIDs.count == 3)
        #expect(proposal.signal == .helped)
    }

    @Test("only the latest three matter; an older different streak is ignored")
    func latestStreakOnly() throws {
        let old = [rc(.missed, at: 60), rc(.missed, at: 50), rc(.missed, at: 40)]
        let new = [rc(.helped, at: 30), rc(.helped, at: 20), rc(.helped, at: 10)]
        let proposal = try #require(engine.propose(cases: old + new, existingNotes: [], dismissedIDs: [], now: now))
        #expect(proposal.signal == .helped)
        #expect(proposal.evidenceIDs == new.reversed().map(\.id))
    }

    @Test("each signal has its own preference text")
    func templates() {
        #expect(PreferenceProposalEngine.template(for: .helped) != PreferenceProposalEngine.template(for: .missed))
        #expect(PreferenceProposalEngine.template(for: .missed) != PreferenceProposalEngine.template(for: .lecture))
        #expect(PreferenceProposalEngine.template(for: .skipped) == nil)
    }
}

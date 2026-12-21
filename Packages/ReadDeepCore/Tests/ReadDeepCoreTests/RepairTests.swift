import Foundation
import Testing
@testable import ReadDeepCore

@Suite("L1 repair")
struct RepairTests {
    @Test("round 1: a missed reaction asks for a repair with the previous move")
    func missedRequestsRepair() throws {
        let request = try #require(RepairPolicy.request(for: .missed, previousMoveID: "phil_objection"))
        #expect(request.signal == .missed)
        #expect(request.previousMoveID == "phil_objection")
    }

    @Test("round 2: helped and skipped never request a repair")
    func positiveDoesNotRepair() {
        #expect(RepairPolicy.request(for: .helped, previousMoveID: "phil_objection") == nil)
        #expect(RepairPolicy.request(for: .skipped, previousMoveID: "phil_objection") == nil)
    }

    @Test("round 3: the previous move is removed from the next turn's candidates")
    func candidateFilter() {
        let candidates = [
            makeMove(id: "m1", genre: "philosophy", stage: "challenge", move: "问一句"),
            makeMove(id: "m2", genre: "philosophy", stage: "challenge", move: "换个角度"),
        ]
        let repair = RepairRequest(signal: .missed, previousMoveID: "m1")
        let filtered = RepairPolicy.candidates(candidates, repair: repair)
        #expect(filtered.map(\.id) == ["m2"])
    }

    @Test("round 4: if only the previous move exists, the list is not emptied")
    func candidateFallback() {
        let only = makeMove(id: "m1", genre: "philosophy", stage: "challenge", move: "问一句")
        let repair = RepairRequest(signal: .lecture, previousMoveID: "m1")
        #expect(RepairPolicy.candidates([only], repair: repair).map(\.id) == ["m1"])
    }

    @Test("round 5: no repair leaves candidates untouched")
    func noRepairKeepsCandidates() {
        let candidates = [makeMove(id: "m1"), makeMove(id: "m2")]
        #expect(RepairPolicy.candidates(candidates, repair: nil).map(\.id) == ["m1", "m2"])
    }

    @Test("round 6: ContextBuilder carries a repair request into the context")
    func contextCarriesRepair() {
        let repair = RepairRequest(signal: .missed, previousMoveID: "m1")
        let context = ContextBuilder().build(
            goal: nil,
            profile: ProfileContext(genre: .philosophy),
            stage: .challenge,
            turns: [],
            cards: [],
            notes: [],
            repair: repair
        )
        #expect(context.repair == repair)
    }

    private func prompt(repair: RepairRequest?) -> String {
        var context = makeContext(profile: ProfileContext(genre: .philosophy), stage: .challenge)
        context.repair = repair
        return PromptAssembler().render(
            context: context,
            candidates: [makeMove(id: "m1", genre: "philosophy", stage: "challenge", move: "问一句")]
        ).text
    }

    @Test("round 7: a missed repair asks the coach to acknowledge and switch move")
    func promptMissedRepair() {
        let text = prompt(repair: RepairRequest(signal: .missed, previousMoveID: "phil_objection"))
        #expect(text.contains("上一轮反馈：没接住"))
        #expect(text.contains("不要重复 phil_objection"))
        #expect(text.contains("换一个"))
    }

    @Test("round 8: lecture repair wording is distinct")
    func promptLectureRepair() {
        let text = prompt(repair: RepairRequest(signal: .lecture, previousMoveID: "phil_objection"))
        #expect(text.contains("上一轮反馈：太像讲课"))
        #expect(text.contains("不要重复 phil_objection"))
        #expect(!text.contains("上一轮反馈：没接住"))
    }

    @Test("round 9: no repair means no repair block")
    func promptNoRepair() {
        #expect(!prompt(repair: nil).contains("上一轮反馈："))
    }
}

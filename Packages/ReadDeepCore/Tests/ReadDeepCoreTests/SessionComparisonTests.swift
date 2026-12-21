import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Session comparison feedback")
struct SessionComparisonTests {
    @Test("round 1: only assistant turns with text are offered")
    func assistantOnly() {
        let turns = [
            makeTurn(role: .user, content: "我说的话"),
            makeTurn(role: .assistant, content: "你看到了什么？"),
            makeTurn(role: .assistant, content: "   "),
        ]
        let candidates = SessionComparison.candidates(from: turns)
        #expect(candidates.map(\.content) == ["你看到了什么？"])
    }

    @Test("round 2: at most the last five assistant turns are offered")
    func lastFive() {
        let turns = (1...8).map { makeTurn(role: .assistant, content: "第\($0)句") }
        let candidates = SessionComparison.candidates(from: turns)
        #expect(candidates.count == 5)
        #expect(candidates.map(\.content) == ["第4句", "第5句", "第6句", "第7句", "第8句"])
    }

    @Test("round 3: a session needs at least two lines to compare")
    func needsTwo() {
        let one = [makeTurn(role: .assistant, content: "只有一句")]
        #expect(SessionComparison.hasEnoughToCompare(one) == false)
        let two = one + [makeTurn(role: .assistant, content: "第二句")]
        #expect(SessionComparison.hasEnoughToCompare(two) == true)
    }
}

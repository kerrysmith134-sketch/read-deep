import Foundation
import Testing
@testable import ReadDeepCore

@Suite("Reader case exploration")
struct ReaderCaseExplorationTests {
    @Test("every fifth reader turn explores without old cases")
    func everyFifthTurn() {
        #expect(ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: 5))
        #expect(ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: 10))
        #expect(ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: 1) == false)
        #expect(ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: 4) == false)
        #expect(ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: 0) == false)
    }

    @Test("an exploration turn still injects nothing even with a rich library")
    func explorationIsEmpty() {
        let cases = [
            ReaderCase(profile: .practical, stage: .retell, moveID: "m1", signal: .helped, situation: "一"),
            ReaderCase(profile: .practical, stage: .retell, moveID: "m2", signal: .helped, situation: "二"),
            ReaderCase(profile: .practical, stage: .retell, moveID: "m3", signal: .helped, situation: "三"),
        ]
        let selection = ReaderCaseRetriever().retrieve(for: .practical, stage: .retell, moveID: "m4", from: cases)
        #expect(!selection.isEmpty)
        let exploration = ReaderCaseInjectionPolicy.selection(selection, userTurnCount: 5)
        #expect(exploration.isEmpty)
        let normal = ReaderCaseInjectionPolicy.selection(selection, userTurnCount: 4)
        #expect(normal == selection)
    }
}

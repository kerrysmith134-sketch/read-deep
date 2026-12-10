import Testing
@testable import ReadDeepCore

@Suite("Scaffold")
struct ScaffoldTests {
    @Test("stage display names are localized")
    func stageNames() {
        #expect(ReadingStage.allCases.map(\.displayName) == ["复述", "澄清", "推理", "挑战", "迁移", "内化"])
    }

    @Test("review stances cover the four states")
    func stances() {
        #expect(ReviewStance.allCases.count == 4)
    }
}

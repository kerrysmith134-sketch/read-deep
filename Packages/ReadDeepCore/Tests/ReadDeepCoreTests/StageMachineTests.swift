import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.1 — StageMachine
//
// canTransition is true iff:
//   1. from == to, or
//   2. to == .internalize, or
//   3. forward 1–2 steps, or
//   4. back exactly 1 step.
// resolve returns proposed when legal, current otherwise.
// =============================================================================

@Suite("StageMachine")
struct StageMachineTests {
    private let machine = StageMachine()

    private var allStages: [ReadingStage] { ReadingStage.allCases }

    @Test("all 36 stage transitions match the SPEC §3.1 truth table")
    func fullTruthTable() {
        for from in allStages {
            for to in allStages {
                let expected = specTransitionAllowed(from: from, to: to)
                #expect(
                    machine.canTransition(from: from, to: to) == expected,
                    "transition \(from.rawValue) -> \(to.rawValue) should be \(expected)"
                )
            }
        }
    }

    @Test("every stage may stay where it is")
    func selfTransitionsAllowed() {
        for stage in allStages {
            #expect(machine.canTransition(from: stage, to: stage), "\(stage.rawValue) -> self")
        }
    }

    @Test("forward one step is allowed")
    func forwardOneStepAllowed() {
        let pairs: [(ReadingStage, ReadingStage)] = [
            (.retell, .clarify),
            (.clarify, .reason),
            (.reason, .challenge),
            (.challenge, .transfer),
            (.transfer, .internalize),
        ]
        for (from, to) in pairs {
            #expect(machine.canTransition(from: from, to: to), "\(from.rawValue) -> \(to.rawValue)")
        }
    }

    @Test("forward two steps is allowed")
    func forwardTwoStepsAllowed() {
        let pairs: [(ReadingStage, ReadingStage)] = [
            (.retell, .reason),
            (.clarify, .challenge),
            (.reason, .transfer),
        ]
        for (from, to) in pairs {
            #expect(machine.canTransition(from: from, to: to), "\(from.rawValue) -> \(to.rawValue)")
        }
        // transfer -> internalize is only one step forward; retell -> internalize is
        // allowed by rule 2, not by rule 3. The truth table above is authoritative.
    }

    @Test("going back exactly one step is allowed")
    func backOneStepAllowed() {
        let pairs: [(ReadingStage, ReadingStage)] = [
            (.clarify, .retell),
            (.reason, .clarify),
            (.challenge, .reason),
            (.transfer, .challenge),
            (.internalize, .transfer),
        ]
        for (from, to) in pairs {
            #expect(machine.canTransition(from: from, to: to), "\(from.rawValue) -> \(to.rawValue)")
        }
    }

    @Test("any stage can wrap up into internalize")
    func anyStageToInternalize() {
        for stage in allStages {
            #expect(machine.canTransition(from: stage, to: .internalize), "\(stage.rawValue) -> internalize")
        }
    }

    @Test("internalize cannot leave to any other stage")
    func internalizeCannotLeave() {
        let others = allStages.filter { $0 != .internalize }
        for target in others {
            #expect(!machine.canTransition(from: .internalize, to: target), "internalize -> \(target.rawValue)")
        }
    }

    @Test("forward three or more steps is rejected (no skipping)")
    func forwardJumpsRejected() {
        let pairs: [(ReadingStage, ReadingStage)] = [
            (.retell, .challenge),
            (.retell, .transfer),
            (.clarify, .transfer),
            (.clarify, .internalize), // legal only because of rule 2, checked elsewhere
            (.reason, .internalize),
        ]
        for (from, to) in pairs where to != .internalize {
            #expect(!machine.canTransition(from: from, to: to), "\(from.rawValue) -> \(to.rawValue)")
        }
        // internalize is the documented wrap-up exception even from a 3-step gap.
        #expect(machine.canTransition(from: .retell, to: .internalize))
    }

    @Test("going back two or more steps is rejected")
    func backJumpsRejected() {
        let pairs: [(ReadingStage, ReadingStage)] = [
            (.challenge, .retell),
            (.challenge, .clarify),
            (.transfer, .retell),
            (.transfer, .reason),
            (.internalize, .retell),
            (.internalize, .reason),
        ]
        for (from, to) in pairs {
            #expect(!machine.canTransition(from: from, to: to), "\(from.rawValue) -> \(to.rawValue)")
        }
    }

    @Test("resolve returns the proposed stage for every legal transition")
    func resolveLegalReturnsProposed() {
        for from in allStages {
            for to in allStages where specTransitionAllowed(from: from, to: to) {
                #expect(machine.resolve(current: from, proposed: to) == to, "\(from.rawValue) -> \(to.rawValue)")
            }
        }
    }

    @Test("resolve keeps the current stage for every illegal transition")
    func resolveIllegalKeepsCurrent() {
        for from in allStages {
            for to in allStages where !specTransitionAllowed(from: from, to: to) {
                #expect(machine.resolve(current: from, proposed: to) == from, "\(from.rawValue) -> \(to.rawValue)")
            }
        }
    }

    @Test("resolve never loses a stage: result is always one of the two inputs")
    func resolveReturnsKnownStage() {
        for from in allStages {
            for to in allStages {
                let resolved = machine.resolve(current: from, proposed: to)
                #expect(resolved == from || resolved == to)
            }
        }
    }

    @Test("stage order is the canonical 0...5 sequence")
    func stageOrderIsCanonical() {
        #expect(ReadingStage.allCases.map(\.order) == [0, 1, 2, 3, 4, 5])
        #expect(ReadingStage.allCases.map(\.rawValue) == [
            "retell", "clarify", "reason", "challenge", "transfer", "internalize",
        ])
    }
}

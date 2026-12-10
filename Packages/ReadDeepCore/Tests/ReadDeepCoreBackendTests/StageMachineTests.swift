import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/StageMachine")
struct StageMachineTests {
    let machine = StageMachine()

    @Test("same stage always allowed")
    func sameStage() {
        for stage in ReadingStage.allCases {
            #expect(machine.canTransition(from: stage, to: stage))
        }
    }

    @Test("any stage may wrap up into internalize")
    func wrapUp() {
        for stage in ReadingStage.allCases {
            #expect(machine.canTransition(from: stage, to: .internalize))
        }
    }

    @Test("forward one and two steps allowed, three not")
    func forward() {
        #expect(machine.canTransition(from: .retell, to: .clarify))
        #expect(machine.canTransition(from: .retell, to: .reason))
        #expect(!machine.canTransition(from: .retell, to: .challenge))
        #expect(machine.canTransition(from: .reason, to: .transfer))
        #expect(machine.canTransition(from: .reason, to: .internalize))
    }

    @Test("back one step allowed, two not")
    func backward() {
        #expect(machine.canTransition(from: .reason, to: .clarify))
        #expect(!machine.canTransition(from: .reason, to: .retell))
        #expect(machine.canTransition(from: .transfer, to: .challenge))
        #expect(!machine.canTransition(from: .transfer, to: .reason))
    }

    @Test("internalize cannot go back to any earlier stage")
    func internalizeIsTerminal() {
        for stage in ReadingStage.allCases where stage != .internalize {
            #expect(!machine.canTransition(from: .internalize, to: stage))
        }
    }

    @Test("full truth table matches the four rules exactly")
    func truthTable() {
        for from in ReadingStage.allCases {
            for to in ReadingStage.allCases {
                let delta = to.order - from.order
                let expected = from == to
                    || (from != .internalize
                        && (to == .internalize || (1...2).contains(delta) || delta == -1))
                #expect(
                    machine.canTransition(from: from, to: to) == expected,
                    "from \(from) to \(to)"
                )
            }
        }
    }

    @Test("resolve keeps current on illegal transitions")
    func resolve() {
        #expect(machine.resolve(current: .retell, proposed: .clarify) == .clarify)
        #expect(machine.resolve(current: .challenge, proposed: .retell) == .challenge)
        #expect(machine.resolve(current: .internalize, proposed: .retell) == .internalize)
        #expect(machine.resolve(current: .retell, proposed: .internalize) == .internalize)
        #expect(machine.resolve(current: .reason, proposed: .reason) == .reason)
    }
}

import Foundation

/// L1 repair: after a "没接住 / 太像讲课" reaction the next turn must own it
/// briefly, switch the move, and never repeat the move that just failed.
public struct RepairRequest: Codable, Sendable, Equatable {
    public var signal: FeedbackSignal
    public var previousMoveID: String

    public init(signal: FeedbackSignal, previousMoveID: String) {
        self.signal = signal
        self.previousMoveID = previousMoveID
    }
}

public enum RepairPolicy {
    public static func request(for signal: FeedbackSignal, previousMoveID: String?) -> RepairRequest? {
        guard signal == .missed || signal == .lecture else { return nil }
        let move = (previousMoveID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !move.isEmpty else { return nil }
        return RepairRequest(signal: signal, previousMoveID: move)
    }

    public static func candidates(_ candidates: [CoachMove], repair: RepairRequest?) -> [CoachMove] {
        guard let repair else { return candidates }
        let filtered = candidates.filter { $0.id != repair.previousMoveID }
        return filtered.isEmpty ? candidates : filtered
    }
}

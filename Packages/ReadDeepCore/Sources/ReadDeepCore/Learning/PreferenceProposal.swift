import Foundation

/// A proposal the reader has to accept explicitly: after three consecutive
/// reactions of the same kind we ask whether to remember a preference.
/// Nothing is saved until the reader says yes.
public struct PreferenceProposal: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var text: String
    public var signal: FeedbackSignal
    public var evidenceIDs: [UUID]
    public var createdAt: Date

    public init(id: String, text: String, signal: FeedbackSignal, evidenceIDs: [UUID], createdAt: Date) {
        self.id = id
        self.text = text
        self.signal = signal
        self.evidenceIDs = evidenceIDs
        self.createdAt = createdAt
    }
}

public struct PreferenceProposalEngine: Sendable {
    public let lookbackDays: Int
    public let maxNotes: Int

    public init(lookbackDays: Int = 14, maxNotes: Int = 5) {
        self.lookbackDays = lookbackDays
        self.maxNotes = maxNotes
    }

    public static func template(for signal: FeedbackSignal) -> String? {
        switch signal {
        case .helped: "你更喜欢先接住你的话，再问一个具体问题。"
        case .missed: "没接住时先换一个角度，不要重复同一种问法。"
        case .lecture: "少解释，多问一个具体的问题；一次只问一件事。"
        case .skipped: nil
        }
    }

    public func propose(
        cases: [ReaderCase],
        existingNotes: [CoachNoteSnapshot],
        dismissedIDs: Set<String>,
        now: Date = Date()
    ) -> PreferenceProposal? {
        guard existingNotes.count < maxNotes else { return nil }
        let eligible = cases.filter { $0.signal != .skipped }
        let sorted = eligible.sorted { $0.createdAt > $1.createdAt }
        guard sorted.count >= 3 else { return nil }
        let picked = Array(sorted.prefix(3))
        let signal = picked[0].signal
        guard picked.allSatisfy({ $0.signal == signal }) else { return nil }
        let cutoff = now.addingTimeInterval(-Double(lookbackDays) * 86_400)
        guard picked[0].createdAt >= cutoff else { return nil }
        guard let text = Self.template(for: signal) else { return nil }
        guard !existingNotes.contains(where: { $0.text == text }) else { return nil }
        let evidenceIDs = picked.map(\.id)
        let id = "pref.\(signal.rawValue)." + evidenceIDs.map(\.uuidString).joined(separator: ".")
        guard !dismissedIDs.contains(id) else { return nil }
        return PreferenceProposal(
            id: id,
            text: text,
            signal: signal,
            evidenceIDs: evidenceIDs,
            createdAt: picked[0].createdAt
        )
    }
}

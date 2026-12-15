import Foundation

/// Local retention rules from PRD v0.5.3 §5.4.
///
/// Only turns are persisted today; analytics and safety events still live in
/// memory, so their windows are declared here for the next store iteration.
public struct RetentionPolicy: Sendable, Equatable {
    public var turnRetention: TimeInterval
    public var analyticsRetention: TimeInterval
    public var safetyRetention: TimeInterval
    /// Soft-deleted cards can be restored for this long, then hard-delete.
    public var deletedCardRetention: TimeInterval

    public init(
        turnRetention: TimeInterval = 90 * 24 * 60 * 60,
        analyticsRetention: TimeInterval = 13 * 30 * 24 * 60 * 60,
        safetyRetention: TimeInterval = 180 * 24 * 60 * 60,
        deletedCardRetention: TimeInterval = 30 * 24 * 60 * 60
    ) {
        self.turnRetention = turnRetention
        self.analyticsRetention = analyticsRetention
        self.safetyRetention = safetyRetention
        self.deletedCardRetention = deletedCardRetention
    }

    public static let `default` = RetentionPolicy()

    /// Turns created strictly before this instant are expired.
    public func turnCutoff(now: Date) -> Date {
        now.addingTimeInterval(-turnRetention)
    }

    public func deletedCardCutoff(now: Date) -> Date {
        now.addingTimeInterval(-deletedCardRetention)
    }
}

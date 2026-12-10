import Foundation

// =============================================================================
// Sync surface — FROZEN for v0.4.1.
//
// The probe is injected: the app uses CloudKit, tests use fakes. A missing
// entitlement, a signed-out account or an offline device must degrade to local
// mode instead of blocking the reader.
// =============================================================================

public enum SyncStatus: Sendable, Equatable {
    /// iCloud account available; CloudKit sync can run.
    case available
    /// No iCloud account on this device.
    case noAccount
    /// Parental controls / MDM restriction.
    case restricted
    /// Entitlement missing, container missing, network unavailable, …
    case unavailable(String)
    case unknown

    /// Short, non-alarming label for settings.
    public var userMessage: String {
        switch self {
        case .available: "iCloud 可用"
        case .noAccount: "未登录 iCloud · 本地模式"
        case .restricted: "iCloud 受限 · 本地模式"
        case .unavailable: "本地模式 · 未启用 iCloud"
        case .unknown: "正在检查 iCloud…"
        }
    }

    /// True when data stays on this device only.
    public var isLocalOnly: Bool {
        switch self {
        case .available: false
        default: true
        }
    }
}

public protocol SyncStatusProviding: Sendable {
    func status() async -> SyncStatus
}

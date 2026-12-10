import CloudKit
import Foundation

/// Real iCloud availability probe.
///
/// The app runs local-first: a missing entitlement, a signed-out account or an
/// offline device must degrade to local mode, never block the reader. That is
/// why every CloudKit failure is folded into `SyncStatus` instead of thrown.
struct CloudKitSyncProbe: SyncStatusProviding {
    /// `CKContainer.default()` raises an Objective-C exception when the app has
    /// no iCloud entitlement, which Swift cannot catch. So the real probe only
    /// runs once the build opts in (Info.plist flag + entitlements); until then
    /// we stay in local mode without touching CloudKit at all.
    static let enabledInfoKey = "ReadDeepCloudKitEnabled"

    func status() async -> SyncStatus {
        guard Bundle.main.object(forInfoDictionaryKey: Self.enabledInfoKey) as? Bool == true else {
            return .unavailable("未启用 iCloud 同步")
        }
        do {
            let account = try await CKContainer.default().accountStatus()
            switch account {
            case .available:
                return .available
            case .noAccount:
                return .noAccount
            case .restricted:
                return .restricted
            case .couldNotDetermine:
                return .unavailable("无法确定 iCloud 状态")
            case .temporarilyUnavailable:
                return .unavailable("iCloud 暂时不可用")
            @unknown default:
                return .unknown
            }
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }
}

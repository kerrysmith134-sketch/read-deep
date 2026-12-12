import Foundation

#if os(macOS)
import Security

/// Reads the process's own iCloud entitlements.
///
/// Used to fail fast instead of handing a CloudKit container to a process that
/// cannot use it: without the entitlement, `CKContainer` raises an Objective-C
/// exception that Swift cannot catch (that crash happened once already).
enum CloudKitEntitlements {
    static func containerIdentifiers() -> [String] {
        guard
            let task = SecTaskCreateFromSelf(nil),
            let value = SecTaskCopyValueForEntitlement(
                task,
                "com.apple.developer.icloud-container-identifiers" as CFString,
                nil
            ),
            let identifiers = value as? [String]
        else {
            return []
        }
        return identifiers
    }

    static func isEntitled(for containerIdentifier: String) -> Bool {
        containerIdentifiers().contains(containerIdentifier)
    }
}
#endif

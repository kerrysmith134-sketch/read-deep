import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// CloudKit store mode (v0.5): fails closed instead of crashing.
//
// An unsigned test host has no iCloud entitlement, so the store must refuse
// before it ever constructs a CloudKit container (that used to be an
// uncatchable Objective-C exception).
// =============================================================================

@Suite("CloudKit store mode")
struct CloudKitStoreModeTests {
    @Test("cloudKit mode refuses to start without the iCloud entitlement")
    func failsClosedWithoutEntitlement() async throws {
        #if os(macOS)
        guard CloudKitEntitlements.containerIdentifiers().isEmpty else {
            // Signed host with entitlements: the environment cannot exercise
            // the fail-closed path. Skip rather than assert the opposite.
            return
        }
        #endif

        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        do {
            _ = try await ReadDeepStore(
                mode: .cloudKit(
                    containerIdentifier: "iCloud.com.readdeep.entitlement-test",
                    url: database
                )
            )
            Issue.record("cloudKit mode unexpectedly started without an entitlement")
        } catch let error as CoreError {
            guard case .cloudKitUnavailable = error else {
                Issue.record("unexpected CoreError: \(error)")
                return
            }
        } catch {
            Issue.record("unexpected error type: \(error)")
        }

        #expect(!FileManager.default.fileExists(atPath: database.path))
    }

    @Test("an empty container identifier is rejected before any I/O")
    func emptyContainerIdentifier() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        do {
            _ = try await ReadDeepStore(mode: .cloudKit(containerIdentifier: "  ", url: database))
            Issue.record("empty container identifier was accepted")
        } catch let error as CoreError {
            guard case let .cloudKitUnavailable(reason) = error else {
                Issue.record("unexpected CoreError: \(error)")
                return
            }
            #expect(reason.contains("empty"))
        }
    }

    @Test("onDisk mode still ignores CloudKit entirely")
    func onDiskUnaffected() async throws {
        let (directory, database) = try makeTemporaryStoreDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try await withOnDiskStore(database) { store in
            let entry = try await store.add(BookSnapshot(title: "书", genre: .practical))
            #expect(entry.status == .wantToRead)
        }
        #expect(FileManager.default.fileExists(atPath: database.path))
    }
}

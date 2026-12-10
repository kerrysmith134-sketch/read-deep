import Foundation

// =============================================================================
// Runtime storage boot — SPEC v0.3 §4.1.
//
// The App used to keep shelf / sessions / cards / notes in four in-memory demo
// actors, so every relaunch started from the seed again. Boot now opens
// `ReadDeepStore` on SQLite and hands the same four protocols to the container.
//
// Degradation is explicit and one-way (better → worse), and every step down is
// visible to the reader through a toast plus `StoreBackend.notice`:
//
//   .persistent  Application Support/ReadDeep/readdeep.sqlite
//   .ephemeral   ReadDeepStore(.inMemory)      — on-disk open failed
//   .demo        DemoShelfRepository & friends — the in-memory store failed too
//
// Nothing here talks to Core Data directly; `ReadDeepStore` owns the schema.
// =============================================================================

/// What actually backs the repository protocols for this launch.
enum StoreBackend: Equatable {
    /// The SQLite database opened; data survives relaunch.
    case persistent
    /// On-disk open failed, so this run uses an in-memory `ReadDeepStore`.
    case ephemeral(reason: String)
    /// Even the in-memory store failed; only the v0.1 demo actors are left.
    case demo(reason: String)

    var isPersistent: Bool { self == .persistent }

    /// One short sentence for the reader, or nil when nothing went wrong.
    var notice: String? {
        switch self {
        case .persistent:
            nil
        case .ephemeral:
            "书架这次存在内存里：重启会回到演示数据。"
        case .demo:
            "书架存储打不开：这次只能看演示数据。"
        }
    }

    /// Copy for the report / probe, without asking the reader to read an error.
    var diagnostic: String {
        switch self {
        case .persistent: "persistent"
        case .ephemeral(let reason): "ephemeral: \(reason)"
        case .demo(let reason): "demo: \(reason)"
        }
    }
}

/// One boot result: four protocol handles plus what backs them.
struct StoreHandle: Sendable {
    var shelf: any ShelfRepository
    var sessions: any SessionRepository
    var cards: any CardRepository
    var notes: any CoachNoteRepository
    var backend: StoreBackend
    /// `Application Support/ReadDeep` (nil only in `.demo`).
    var supportDirectory: URL?
    /// `…/readdeep.sqlite` (nil only in `.demo`).
    var databaseURL: URL?
    /// Non-nil only in `.demo`, so the container can keep the demo-only helpers
    /// (`advanceProgress`, `setGoal`, bulk clear) reachable.
    var demo: DemoBackend?
}

/// The v0.1/v0.2 in-memory repositories. Kept **only** as the last-resort
/// backend when even `ReadDeepStore(.inMemory)` cannot be created; the normal
/// paths never touch them.
struct DemoBackend: Sendable {
    let shelf = DemoShelfRepository()
    let sessions = DemoSessionRepository()
    let cards = DemoCardRepository()
    let notes = DemoCoachNoteRepository()
}

enum AppStoreLoader {
    static let folderName = "ReadDeep"
    static let databaseName = "readdeep.sqlite"

    /// `Application Support/ReadDeep`, created on demand.
    static func supportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = base.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Opens the runtime store. Never throws: a failed step degrades to the next
    /// backend so the App always has repositories to talk to.
    static func open() async -> StoreHandle {
        do {
            let directory = try supportDirectory()
            let url = directory.appendingPathComponent(databaseName)
            let store = try await ReadDeepStore(mode: .onDisk(url: url))
            return StoreHandle(
                shelf: store,
                sessions: store,
                cards: store,
                notes: store,
                backend: .persistent,
                supportDirectory: directory,
                databaseURL: url,
                demo: nil
            )
        } catch {
            let onDiskError = String(describing: error)
            do {
                let store = try await ReadDeepStore(mode: .inMemory)
                return StoreHandle(
                    shelf: store,
                    sessions: store,
                    cards: store,
                    notes: store,
                    backend: .ephemeral(reason: onDiskError),
                    supportDirectory: nil,
                    databaseURL: nil,
                    demo: nil
                )
            } catch {
                let demo = DemoBackend()
                return StoreHandle(
                    shelf: demo.shelf,
                    sessions: demo.sessions,
                    cards: demo.cards,
                    notes: demo.notes,
                    backend: .demo(reason: "onDisk: \(onDiskError); inMemory: \(String(describing: error))"),
                    supportDirectory: nil,
                    databaseURL: nil,
                    demo: demo
                )
            }
        }
    }
}

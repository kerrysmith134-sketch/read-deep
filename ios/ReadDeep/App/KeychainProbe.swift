import Foundation

// =============================================================================
// `-keychainProbe` — SPEC v0.3 §4.5.
//
// The BYOK path depends on `KeychainAPIKeyStore`, but until now "Keychain works
// on this simulator" was an assumption. The probe writes a throwaway value into
// its **own** service (`com.readdeep.probe`, never the LLM key service), reads
// it back, removes it, and records the outcome next to the database so the lead
// can inspect it with `xcrun simctl get_app_container`.
//
// The probe value is a random UUID in the `probe-<uuid>` shape. It is never
// printed, logged, or written anywhere except the Keychain item that is removed
// again a few milliseconds later.
// =============================================================================

enum KeychainProbe {
    static let service = "com.readdeep.probe"
    static let account = "probe"
    static let fileName = "keychain-probe.json"

    /// `{"ok": Bool, "error": String?}` — the exact shape SPEC v0.3 asks for.
    struct Report: Codable {
        var ok: Bool
        var error: String?

        init(ok: Bool, error: String? = nil) {
            self.ok = ok
            self.error = error
        }

        // Synthesised Codable drops nil optionals; the report keeps the key so
        // `"error": null` is visible when the probe succeeded.
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(ok, forKey: .ok)
            if let error {
                try container.encode(error, forKey: .error)
            } else {
                try container.encodeNil(forKey: .error)
            }
        }
    }

    /// Runs only when the app was launched with `-keychainProbe`; otherwise a
    /// no-op, so normal launches pay nothing.
    static func runIfRequested(arguments: [String] = ProcessInfo.processInfo.arguments) async {
        guard arguments.contains("-keychainProbe") else { return }
        let store = KeychainAPIKeyStore(service: service)
        let value = "probe-\(UUID().uuidString)"
        var report = Report(ok: true)
        do {
            try store.save(value, for: account)
            guard try store.key(for: account) == value else {
                throw ProbeError.readMismatch
            }
            try store.removeKey(for: account)
            guard try store.key(for: account) == nil else {
                throw ProbeError.removeFailed
            }
        } catch {
            report = Report(ok: false, error: describe(error))
        }
        write(report)
    }

    private enum ProbeError: Error {
        case readMismatch
        case removeFailed

        var message: String {
            switch self {
            case .readMismatch: "read back a different value"
            case .removeFailed: "item still present after remove"
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        if let probe = error as? ProbeError { return probe.message }
        if let keychain = error as? KeychainError {
            return "KeychainError(status: \(keychain.status))"
        }
        return String(describing: error)
    }

    private static func write(_ report: Report) {
        guard let directory = try? AppStoreLoader.supportDirectory() else { return }
        let url = directory.appendingPathComponent(fileName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}

import CryptoKit
import Foundation

/// Small deterministic helpers shared by the domain engine.
enum Hashing {
    /// Lowercase hexadecimal SHA-256 of the UTF-8 bytes of `text`.
    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

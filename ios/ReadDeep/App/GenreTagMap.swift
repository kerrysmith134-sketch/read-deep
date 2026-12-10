import Foundation

/// Maps the bundled catalog's Chinese labels onto the coach-v1 tag domain.
///
/// The move bank (`CoachMoves.generated.swift`) filters by English method tags
/// (`fiction`/`poetry`/`drama`) and by `ReadingMode` raw values, while
/// `catalog.json` labels books with Chinese subject words (`当代小说`,
/// `社会学`, `中国史`, …). Passing a Chinese label straight into
/// `ProfileContext.subgenre` makes `CoachMoveLibrary.candidates` reject every
/// move of that genre, because the filter only lets `nil`/`any`/equal through
/// (literature + 当代小说 → 0 candidates, v0.2 report §5.5).
///
/// Rules of this table:
/// 1. map only what the bank actually tags (`小说→fiction`, `诗→poetry`,
///    `戏剧→drama`);
/// 2. leave everything else nil — nil means "do not narrow", never "narrow to
///    nothing";
/// 3. `mode` is only set where the tag keeps the per-stage candidate map
///    usable; the other genres stay nil (see plan-v0.3 §2.4.1).
enum GenreTagMap {
    /// Chinese subject label → coach-v1 `subgenre` tag, or nil when the bank has
    /// no equivalent.
    static func subgenre(for book: BookSnapshot) -> String? {
        guard let raw = book.subgenre?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        if let exact = table[raw] { return exact }
        // Compound labels the table does not list verbatim ("科幻小说", "现代诗集").
        if raw.contains("诗") { return "poetry" }
        if raw.contains("戏剧") || raw.contains("话剧") || raw.contains("剧本") { return "drama" }
        if raw.contains("小说") { return "fiction" }
        return nil
    }

    /// Chinese subject label → the reading lens the move bank tags.
    static func mode(for book: BookSnapshot) -> ReadingMode? {
        switch subgenre(for: book) {
        case "fiction", "drama": .character
        case "poetry": .closeReading
        default: nil
        }
    }

    /// The profile the coach should see for this book.
    static func profile(for book: BookSnapshot) -> ProfileContext {
        ProfileContext(
            genre: book.genre,
            subgenre: subgenre(for: book),
            mode: mode(for: book)
        )
    }

    private static let table: [String: String] = [
        "小说": "fiction",
        "当代小说": "fiction",
        "现代小说": "fiction",
        "古典小说": "fiction",
        "外国小说": "fiction",
        "科幻": "fiction",
        "科幻小说": "fiction",
        "诗": "poetry",
        "诗歌": "poetry",
        "诗集": "poetry",
        "现代诗": "poetry",
        "戏剧": "drama",
        "话剧": "drama",
        "剧本": "drama",
    ]
}

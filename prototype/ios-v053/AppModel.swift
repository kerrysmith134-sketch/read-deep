import Foundation
import Observation
import SwiftUI

enum CompanionTone: String, CaseIterable, Identifiable {
    case gentle = "温和"
    case strict = "严格"

    var id: String { rawValue }

    var detail: String {
        switch self {
        case .gentle: return "先接住你的话，再问下一个问题。"
        case .strict: return "更直接地追问你的依据，不放过含糊。"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    var books: [Book] = SampleData.books
    var cards: [ThoughtCard] = SampleData.cards
    var draft: ThoughtCard?

    var tab: AppTab = .read
    var toast: ToastMessage?
    var sheet: AppSheet?
    var cover: AppCover?

    var tone: CompanionTone = .gentle
    var modelName: String = "GLM-4-Flash"
    var isConnected: Bool = true
    var memoryCardIDs: Set<UUID> = []

    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var pendingUndo: (() -> Void)?

    let demo: String

    init() {
        demo = UserDefaults.standard.string(forKey: "demoScreen") ?? ""
        memoryCardIDs = Set(cards.filter { !$0.isDraft }.prefix(2).map(\.id))
    }

    // MARK: Reads

    var currentBook: Book? {
        books.first { $0.status == .reading } ?? books.first
    }

    func book(id: UUID) -> Book? {
        books.first { $0.id == id }
    }

    func cards(for bookID: UUID) -> [ThoughtCard] {
        cards.filter { $0.bookID == bookID && !$0.isDraft }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var confirmedCards: [ThoughtCard] {
        cards.filter { !$0.isDraft }.sorted { $0.createdAt > $1.createdAt }
    }

    var memoryCards: [ThoughtCard] {
        confirmedCards.filter { memoryCardIDs.contains($0.id) }
    }

    func card(id: UUID) -> ThoughtCard? {
        cards.first { $0.id == id }
    }

    var booksWithCards: Int {
        Set(confirmedCards.map(\.bookID)).count
    }

    var weeklyCardCount: Int {
        let calendar = Calendar.current
        return confirmedCards.filter {
            calendar.isDate($0.createdAt, equalTo: .now, toGranularity: .weekOfYear)
        }.count
    }

    var staleCards: [ThoughtCard] {
        confirmedCards.filter { $0.daysOld >= 7 }
    }

    // MARK: Shelf

    func advance(bookID: UUID) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        let book = books[index]
        guard !book.chapters.isEmpty else { return }

        if book.currentChapter + 1 >= book.chapterCount {
            books[index].status = .done
            books[index].currentChapter = book.chapterCount - 1
        } else {
            books[index].currentChapter += 1
            books[index].status = .reading
        }
        books[index].lastOpenedAt = .now
        RDHaptic.success()
        let next = books[index]
        showToast("读到第 \(next.displayChapter) 章 · \(next.chapterTitle)",
                  undoTitle: "撤销") { [weak self] in
            guard let self, let i = self.books.firstIndex(where: { $0.id == bookID }) else { return }
            self.books[i] = book
        }
    }

    func removeBook(id: UUID) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        let removed = books.remove(at: index)
        showToast("已移出《\(removed.title)》，卡片还在档案里", undoTitle: "撤销") { [weak self] in
            guard let self else { return }
            let restoreAt = min(index, self.books.count)
            self.books.insert(removed, at: restoreAt)
        }
    }

    func setChapter(bookID: UUID, index: Int) {
        guard let bookIndex = books.firstIndex(where: { $0.id == bookID }),
              books[bookIndex].chapters.indices.contains(index) else { return }
        books[bookIndex].currentChapter = index
        if books[bookIndex].status != .done {
            books[bookIndex].status = .reading
        }
        books[bookIndex].lastOpenedAt = .now
        RDHaptic.select()
        showToast("从第 \(index + 1) 章开始 · \(books[bookIndex].chapters[index].title)")
    }

    func addBook(_ catalogBook: CatalogBook, status: ShelfStatus) {
        guard !books.contains(where: { $0.title == catalogBook.title }) else {
            showToast("《\(catalogBook.title)》已经在书架里")
            return
        }
        let book = Book(
            title: catalogBook.title,
            author: catalogBook.author,
            status: status,
            chapters: [],
            currentChapter: 0,
            tone: catalogBook.tone,
            year: catalogBook.year
        )
        books.insert(book, at: 0)
        RDHaptic.success()
        showToast("《\(book.title)》已加入书架")
        sheet = nil
    }

    func addManualBook(title: String, author: String, chapterCount: Int) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        guard !books.contains(where: { $0.title == trimmedTitle }) else {
            showToast("书架里已有《\(trimmedTitle)》")
            return
        }
        let chapters = (1...max(chapterCount, 0)).map { Chapter(title: "第 \($0) 章") }
        let book = Book(
            title: trimmedTitle,
            author: author.trimmingCharacters(in: .whitespacesAndNewlines),
            status: .reading,
            chapters: chapters,
            currentChapter: 0,
            tone: CoverTone.allCases.randomElement() ?? .ink
        )
        books.insert(book, at: 0)
        RDHaptic.success()
        showToast("《\(book.title)》已加入书架")
        sheet = nil
    }

    func appendChapter(bookID: UUID) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        let count = books[index].chapters.count + 1
        books[index].chapters.append(Chapter(title: "第 \(count) 章"))
        RDHaptic.tap()
        showToast("已补第 \(count) 章")
    }

    func setStatus(bookID: UUID, status: ShelfStatus) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[index].status = status
    }

    // MARK: Session & cards

    func startSession(for book: Book) {
        cover = .session(SessionContext(bookID: book.id, chapterIndex: book.currentChapter))
    }

    func makeDraft(book: Book, expression: String) -> ThoughtCard {
        ThoughtCard(
            bookID: book.id,
            bookTitle: book.title,
            author: book.author,
            chapterTitle: book.chapterTitle,
            createdAt: .now,
            expression: expression,
            judgment: "关系比规则更能解释中国人的合作方式。",
            evidence: "家里办事，先想到的是找熟人。",
            question: "这套逻辑在城市里还成立吗？",
            transfer: "",
            sources: [.expression: .speech, .judgment: .ai, .evidence: .user, .question: .user],
            isDraft: true
        )
    }

    func presentDraft(_ card: ThoughtCard) {
        draft = card
        cover = nil
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard let self, !Task.isCancelled else { return }
            self.sheet = .cardDraft(card)
        }
    }

    func confirmCard(_ card: ThoughtCard) {
        var saved = card
        saved.isDraft = false
        if let index = cards.firstIndex(where: { $0.id == saved.id }) {
            cards[index] = saved
        } else {
            cards.insert(saved, at: 0)
        }
        if let bookIndex = books.firstIndex(where: { $0.id == saved.bookID }),
           let chapterIndex = books[bookIndex].chapters.firstIndex(where: { $0.title == saved.chapterTitle }) {
            books[bookIndex].chapters[chapterIndex].cardCount += 1
        }
        draft = nil
        sheet = nil
        RDHaptic.success()
        showToast("已入档 · \(saved.chapterTitle)")
        tab = .archive
    }

    func keepDraftForLater(_ card: ThoughtCard) {
        draft = card
        sheet = nil
        showToast("草稿留在档案里")
    }

    func setStance(cardID: UUID, stance: Stance) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].stance = stance
        RDHaptic.select()
        showToast("已记下：\(stance.rawValue)")
    }

    func saveReview(cardID: UUID, stance: Stance, note: String) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].stance = stance
        cards[index].reviewNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        cards[index].lastReviewedAt = .now
        RDHaptic.success()
        showToast("回看已记下 · \(stance.rawValue)")
    }

    func exportData() {
        RDHaptic.success()
        showToast("导出文件已生成（示意）")
    }

    func deleteAllData() {
        books = []
        cards = []
        draft = nil
        memoryCardIDs = []
        RDHaptic.warning()
        showToast("所有数据已删除")
        tab = .read
    }

    func setModel(_ name: String) {
        modelName = name
        RDHaptic.select()
        showToast("模型已切换 · \(name)")
    }

    func toggleMemory(for cardID: UUID) {
        if memoryCardIDs.contains(cardID) {
            memoryCardIDs.remove(cardID)
        } else {
            memoryCardIDs.insert(cardID)
        }
        RDHaptic.tap()
    }

    // MARK: Toast

    func showToast(_ text: String, undoTitle: String? = nil, undo: (() -> Void)? = nil) {
        toastTask?.cancel()
        pendingUndo = undo
        let message = ToastMessage(text: text, undoTitle: undoTitle)
        withAnimation(RDMotion.quick) { toast = message }
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled, let self else { return }
            if self.toast?.id == message.id {
                withAnimation(RDMotion.fade) { self.toast = nil }
            }
        }
    }

    func runUndo() {
        pendingUndo?()
        pendingUndo = nil
        withAnimation(RDMotion.fade) { toast = nil }
    }

    func dismissToast() {
        toastTask?.cancel()
        withAnimation(RDMotion.fade) { toast = nil }
    }
}

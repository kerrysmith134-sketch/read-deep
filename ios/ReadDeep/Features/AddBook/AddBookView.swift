import SwiftUI

/// Catalog search + status choice. A third "在读" book is refused with real
/// choices (move one aside / mark as 想读 / cancel), never silently added.
struct AddBookView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss

    var initialBook: BookSnapshot?
    var autoStatus: ShelfStatus?

    @State private var query = ""
    @State private var selected: BookSnapshot?
    @State private var pendingStatus: ShelfStatus = .wantToRead
    @State private var limitBook: BookSnapshot?
    @State private var inlineError: String?

    private var results: [BookSnapshot] {
        app.catalog.search(query)
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "全部书目",
                subtitle: "本地 \(app.catalog.books.count) 本 · 不联网 · 演示",
                trailing: "演示",
                onClose: { dismiss() }
            )

            RDSearchField(text: $query, placeholder: "书名、拼音或首字母")
                .padding(.horizontal, RDSpace.page)
                .padding(.bottom, 12)
                .accessibilityIdentifier("addbook.search")

            ScrollView {
                VStack(spacing: 0) {
                    if results.isEmpty {
                        emptyResults
                    } else {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, book in
                            resultRow(book, index: index)
                            if book.id != results.last?.id {
                                RDDivider(inset: 52)
                            }
                        }
                    }
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            if let limitBook {
                limitPanel(for: limitBook)
            } else if let selected {
                selectionPanel(for: selected)
            }
        }
        .background(RDColor.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .task { await applyInitialState() }
    }

    private func applyInitialState() async {
        guard let initialBook, selected == nil, limitBook == nil else { return }
        selected = initialBook
        pendingStatus = autoStatus ?? .wantToRead
        guard let autoStatus else { return }
        pendingStatus = autoStatus
        await addSelected()
    }

    // MARK: Rows

    private func resultRow(_ book: BookSnapshot, index: Int) -> some View {
        let entry = app.entry(forBookID: book.id)
        return Button {
            RDHaptic.tap()
            if entry != nil {
                finish(book)
            } else {
                selected = book
                pendingStatus = .wantToRead
                limitBook = nil
                inlineError = nil
            }
        } label: {
            HStack(spacing: 14) {
                RDCover(title: book.title, tone: .forTitle(book.title), width: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title)
                        .font(RDFont.serif(17, relativeTo: .headline))
                        .foregroundStyle(RDColor.ink)
                    Text("\(book.author) · \(book.genre.displayName)")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                }
                Spacer(minLength: 8)
                if let entry {
                    RDStatusPill(status: entry.status)
                } else {
                    RDIcon(name: .plus, size: 14, lineWidth: 1.8)
                        .foregroundStyle(RDColor.muted)
                        .frame(width: 28, height: 28)
                        .background(RDColor.line.opacity(0.45), in: Circle())
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
        .accessibilityIdentifier("addbook.result.\(index)")
        .accessibilityLabel("\(book.title)，\(entry?.status.displayName ?? "未加入")")
    }

    private var emptyResults: some View {
        VStack(spacing: 10) {
            Text("没有找到「\(query)」")
                .font(RDFont.serif(19, relativeTo: .headline))
                .foregroundStyle(RDColor.ink)
            Text("换一个书名，或试试拼音。演示书目只有本地这些，不会联网搜索。")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    // MARK: Panels

    private func selectionPanel(for book: BookSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                RDCover(title: book.title, tone: .forTitle(book.title), width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title)
                        .font(RDFont.serif(18, relativeTo: .headline))
                        .foregroundStyle(RDColor.ink)
                    Text(book.author)
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                }
                Spacer()
                Button {
                    selected = nil
                } label: {
                    RDIcon(name: .close, size: 13, lineWidth: 1.8)
                        .foregroundStyle(RDColor.muted)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("取消选择")
            }

            HStack(spacing: 8) {
                ForEach(ShelfStatus.allCases, id: \.self) { status in
                    RDChip(
                        title: status.displayName,
                        selected: pendingStatus == status,
                        accent: status == .reading
                    ) {
                        pendingStatus = status
                    }
                    .accessibilityIdentifier("addbook.status.\(status.rawValue)")
                }
                Spacer(minLength: 0)
            }

            if let inlineError {
                Text(inlineError)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.accent)
            }

            RDButton(title: "加入书架", icon: .check) {
                Task { await addSelected() }
            }
            .accessibilityIdentifier("addbook.confirm")
        }
        .padding(16)
        .background(RDColor.surface)
        .overlay(alignment: .top) { RDDivider() }
    }

    private func limitPanel(for book: BookSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                RDIcon(name: .bookmark, size: 14, lineWidth: 1.6)
                    .foregroundStyle(RDColor.accent)
                Text("最多同时读 2 本")
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.ink)
                Spacer()
                Button("取消") {
                    limitBook = nil
                }
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
                .frame(minHeight: 44)
            }
            Text("《\(book.title)》要放进在读，得先腾出一本。或者先标为想读。")
                .font(RDFont.uiSmall)
                .lineSpacing(4)
                .foregroundStyle(RDColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(app.readingEntries) { entry in
                Button {
                    Task { await makeRoom(entry, for: book) }
                } label: {
                    HStack(spacing: 10) {
                        RDCover(title: entry.book.title, tone: .forTitle(entry.book.title), width: 26)
                        Text("把《\(entry.book.title)》移到想读")
                            .font(RDFont.uiSmall)
                            .foregroundStyle(RDColor.inkSecondary)
                        Spacer()
                        RDIcon(name: .arrowRight, size: 12, lineWidth: 1.8)
                            .foregroundStyle(RDColor.muted)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle(scale: 0.995))
                .accessibilityIdentifier("addbook.makeRoom")
            }

            RDButton(title: "先标为想读", kind: .secondary, icon: .bookmark) {
                Task { await addAsWantToRead(book) }
            }
            .accessibilityIdentifier("addbook.asWantToRead")
        }
        .padding(16)
        .background(RDColor.surface)
        .overlay(alignment: .top) { RDDivider() }
    }

    // MARK: Actions

    private func addSelected() async {
        guard let book = selected else { return }
        let outcome = await app.addBook(book, status: pendingStatus)
        switch outcome {
        case .added, .alreadyOnShelf:
            finish(book)
        case .readingLimitReached:
            limitBook = book
            selected = nil
            RDHaptic.warning()
        case .failed(let message):
            inlineError = message
        }
    }

    private func addAsWantToRead(_ book: BookSnapshot) async {
        let outcome = await app.addBook(book, status: .wantToRead)
        if outcome.isSuccess {
            finish(book)
        } else {
            inlineError = "没能加入，请再试一次。"
        }
    }

    private func makeRoom(_ entry: ShelfEntrySnapshot, for book: BookSnapshot) async {
        guard await app.makeRoom(entry) else { return }
        let outcome = await app.addBook(book, status: .reading)
        if outcome.isSuccess {
            finish(book)
        } else {
            inlineError = "还是没能放进在读，请再试一次。"
        }
    }

    private func finish(_ book: BookSnapshot) {
        RDHaptic.success()
        let bookID = book.id
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            app.openBook(bookID)
        }
    }
}

#Preview {
    AddBookView()
        .environment(AppContainer(screenshot: .shelf))
}

import SwiftUI

struct BookDetailView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss

    let bookID: UUID

    @State private var limitMessage: String?
    @State private var showRemoveConfirm = false

    private var book: BookSnapshot? { app.book(forID: bookID) }
    private var entry: ShelfEntrySnapshot? { app.entry(forBookID: bookID) }

    var body: some View {
        Group {
            if let book {
                content(book)
            } else {
                RDEmptyState(
                    icon: .book,
                    title: "这本书不在了",
                    message: "它可能被移出了书架。回书架再挑一本。",
                    actionTitle: "回书架"
                ) {
                    dismiss()
                }
            }
        }
        .background(RDColor.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func content(_ book: BookSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 22)

                bookHead(book)
                    .padding(.bottom, 26)

                if let entry {
                    progressCard(entry, book: book)
                        .padding(.bottom, 18)
                    primaryActions(entry, book: book)
                } else {
                    notOnShelf(book)
                }

                cardsSection(book)
                    .padding(.top, 30)

                if entry != nil {
                    removeRow
                        .padding(.top, 26)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .alert("最多同时读 2 本", isPresented: Binding(
            get: { limitMessage != nil },
            set: { if !$0 { limitMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { limitMessage = nil }
        } message: {
            Text(limitMessage ?? "")
        }
        .confirmationDialog("把这本书移出书架？", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("移出书架", role: .destructive) {
                if let entry {
                    Task { await app.removeFromShelf(entry) }
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("思考卡不随书删除，还会留在档案里。")
        }
    }

    // MARK: Chrome

    private var header: some View {
        HStack {
            Button {
                RDHaptic.tap()
                dismiss()
            } label: {
                RDIcon(name: .chevronLeft, size: 19, lineWidth: 1.7)
                    .foregroundStyle(RDColor.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("返回")
            .accessibilityIdentifier("book.back")

            Spacer()

            RDText.Kicker(text: "书")
                .frame(minWidth: 44)

            Spacer()

            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.top, 2)
    }

    private func bookHead(_ book: BookSnapshot) -> some View {
        HStack(alignment: .top, spacing: 18) {
            RDCover(title: book.title, tone: .forTitle(book.title), width: 88)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if let entry {
                        RDStatusPill(status: entry.status)
                    }
                    RDPill(
                        text: book.genre.displayName,
                        tint: RDColor.inkSecondary,
                        soft: RDColor.line.opacity(0.45)
                    )
                }
                .padding(.bottom, 2)

                Text(book.title)
                    .font(RDFont.serif(28, relativeTo: .title))
                    .tracking(0.5)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(book.author.isEmpty ? "佚名" : book.author)
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)

                if let subgenre = book.subgenre {
                    Text(subgenre)
                        .font(RDFont.uiTiny)
                        .tracking(0.5)
                        .foregroundStyle(RDColor.faint)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Status

    private func statusSwitcher(_ entry: ShelfEntrySnapshot) -> some View {
        HStack(spacing: 2) {
            ForEach(ShelfStatus.allCases, id: \.self) { status in
                Button {
                    RDHaptic.select()
                    Task { await changeStatus(entry, to: status) }
                } label: {
                    Text(status.displayName)
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(entry.status == status ? RDColor.inkButtonLabel : RDColor.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(entry.status == status ? RDColor.ink : Color.clear)
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityIdentifier("book.status.\(status.rawValue)")
                .accessibilityAddTraits(entry.status == status ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(RDColor.line, lineWidth: 1)
        }
    }

    private func changeStatus(_ entry: ShelfEntrySnapshot, to status: ShelfStatus) async {
        if let error = await app.setStatus(entry, to: status) {
            switch error {
            case .activeReadingLimitReached:
                RDHaptic.warning()
                limitMessage = "你已经有 2 本在读。先把其中一本移到想读或读完，再把这本标为在读。"
            case .entryNotFound:
                limitMessage = "这条书架记录不在了，回书架刷新一下。"
            }
        }
    }

    // MARK: Progress

    private func progressCard(_ entry: ShelfEntrySnapshot, book: BookSnapshot) -> some View {
        let total = DemoChapters.total(for: book)
        let chapter = entry.progressChapter
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("进度")
                    .font(RDFont.uiTiny)
                    .tracking(1.2)
                    .foregroundStyle(RDColor.muted)
                Spacer()
                Text("第 \(chapter + 1) 章 / 共 \(total) 章")
                    .font(RDFont.uiTiny)
                    .tracking(0.5)
                    .foregroundStyle(RDColor.faint)
            }

            Text(DemoChapters.title(for: book, chapterIndex: chapter))
                .font(RDFont.serif(22, relativeTo: .title3))
                .foregroundStyle(RDColor.ink)

            RDProgressDashes(total: total, filled: chapter + 1, height: 3)

            if entry.status == .reading {
                HStack(spacing: 10) {
                    Button {
                        RDHaptic.tap()
                        Task { await app.advanceChapter(entry) }
                    } label: {
                        HStack(spacing: 6) {
                            Text("读完本章")
                                .font(RDFont.uiSmallMedium)
                            RDIcon(name: .arrowRight, size: 12, lineWidth: 1.8)
                        }
                        .foregroundStyle(RDColor.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("book.advanceChapter")

                    Spacer()

                    Button {
                        RDHaptic.tap()
                        Task { await app.markFinished(entry) }
                    } label: {
                        Text("标为读完")
                            .font(RDFont.uiSmall)
                            .foregroundStyle(RDColor.muted)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("book.markFinished")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous))
        .rdShadow()
    }

    // MARK: Actions

    private func primaryActions(_ entry: ShelfEntrySnapshot, book: BookSnapshot) -> some View {
        VStack(spacing: 14) {
            statusSwitcher(entry)

            RDButton(title: entry.status == .finished ? "聊聊这本书" : "聊聊这一章", icon: .arrowRight) {
                Task { await app.startSession(book: book) }
            }
            .accessibilityIdentifier("book.startSession")
        }
        .padding(.top, 4)
    }

    private func notOnShelf(_ book: BookSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("这本书不在书架上")
                .font(RDFont.serif(20, relativeTo: .title3))
                .foregroundStyle(RDColor.ink)
            Text("把它加进想读，或者直接从在读开始。")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
            HStack(spacing: 10) {
                RDButton(title: "加入想读", kind: .secondary, icon: .plus) {
                    Task { _ = await app.addBook(book, status: .wantToRead) }
                }
                RDButton(title: "开始读", icon: .arrowRight) {
                    Task {
                        let outcome = await app.addBook(book, status: .reading)
                        if outcome == .readingLimitReached {
                            RDHaptic.warning()
                            limitMessage = "你已经有 2 本在读。先把其中一本移到想读或读完，再把这本标为在读。"
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous))
    }

    // MARK: Cards

    private func cardsSection(_ book: BookSnapshot) -> some View {
        let cards = app.cards(forBookID: book.id)
        return VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "这本书的思考卡", detail: "\(cards.count) 张")

            if cards.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("还没有卡")
                        .font(RDFont.serif(17, relativeTo: .headline))
                        .foregroundStyle(RDColor.inkSecondary)
                    Text("读完这一章，聊几句，就会有一张草稿。确认之后才入档。")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
            } else {
                VStack(spacing: 0) {
                    ForEach(cards) { card in
                        Button {
                            app.readPath.append(.card(card.id))
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(card.displayTitle)
                                        .font(RDFont.serif(16, relativeTo: .body))
                                        .lineSpacing(3)
                                        .foregroundStyle(RDColor.ink)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Text("\(app.meta(for: card.id).chapterTitle) · \(RDDate.short(app.meta(for: card.id).createdAt))")
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.faint)
                                }
                                Spacer(minLength: 6)
                                if let stance = app.meta(for: card.id).stance {
                                    RDStancePill(stance: stance)
                                }
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RDPressStyle(scale: 0.995))

                        if card.id != cards.last?.id {
                            RDDivider()
                        }
                    }
                }
            }
        }
    }

    // MARK: Remove

    private var removeRow: some View {
        HStack {
            Spacer()
            Button {
                RDHaptic.warning()
                showRemoveConfirm = true
            } label: {
                Text("移出书架")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("book.remove")
            Spacer()
        }
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    NavigationStack {
        BookDetailView(bookID: UUID())
            .environment(AppContainer(screenshot: .shelf))
    }
}

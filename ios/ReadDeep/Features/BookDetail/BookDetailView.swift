import SwiftUI

struct BookDetailView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let bookID: UUID

    @State private var limitMessage: String?
    @State private var showRemoveConfirm = false
    @State private var showChapterEditor = false
    @State private var pendingDeleteSession: SessionSnapshot?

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
        .task {
            if app.screenshot == .chapters {
                showChapterEditor = true
            }
        }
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
                    chapterManagerRow(entry, book: book)
                        .padding(.bottom, 18)
                    primaryActions(entry, book: book)
                } else {
                    notOnShelf(book)
                }

                cardsSection(book)
                    .padding(.top, 30)

                if !sessions(for: book).isEmpty {
                    sessionsSection(book)
                        .padding(.top, 30)
                }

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
        .sheet(isPresented: $showChapterEditor) {
            ChapterEditorView(bookID: bookID)
        }
        .confirmationDialog("删除这次陪读记录？", isPresented: Binding(
            get: { pendingDeleteSession != nil },
            set: { if !$0 { pendingDeleteSession = nil } }
        ), titleVisibility: .visible) {
            Button("删除这次记录", role: .destructive) {
                guard let session = pendingDeleteSession else { return }
                pendingDeleteSession = nil
                Task { await app.deleteSession(session.id) }
            }
            Button("取消", role: .cancel) { pendingDeleteSession = nil }
        } message: {
            Text("这次对话和轮次会被删除；已确认的思考卡不受影响。")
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
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 16) {
                    RDCover(title: book.title, tone: .forTitle(book.title), width: 72)
                    titleBlock(book)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 18) {
                    RDCover(title: book.title, tone: .forTitle(book.title), width: 88)
                    titleBlock(book)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func titleBlock(_ book: BookSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            statusPills(book)
                .padding(.bottom, 2)

            Text(book.title)
                .font(RDFont.serif(28, relativeTo: .title))
                .tracking(0.5)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(book.author.isEmpty ? "佚名" : book.author)
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
                .fixedSize(horizontal: false, vertical: true)

            if let subgenre = book.subgenre {
                Text(subgenre)
                    .font(RDFont.uiTiny)
                    .tracking(0.5)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func statusPills(_ book: BookSnapshot) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                if let entry {
                    RDStatusPill(status: entry.status)
                }
                genrePill(book)
            }
        } else {
            HStack(spacing: 8) {
                if let entry {
                    RDStatusPill(status: entry.status)
                }
                genrePill(book)
            }
        }
    }

    private func genrePill(_ book: BookSnapshot) -> some View {
        RDPill(
            text: book.genre.displayName,
            tint: RDColor.inkSecondary,
            soft: RDColor.line.opacity(0.45)
        )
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
                        .frame(minHeight: 34)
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
        let total = app.chapterCount(for: book)
        let chapter = entry.progressChapter
        return VStack(alignment: .leading, spacing: 14) {
            progressHeader(chapter: chapter, total: total)

            Text(total == 0 ? "还没有章节" : app.chapterTitle(for: book, at: chapter))
                .font(RDFont.serif(22, relativeTo: .title3))
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            RDProgressDashes(
                total: max(total, 1),
                filled: total == 0 ? 0 : min(chapter + 1, total),
                height: 3
            )

            if entry.status == .reading {
                progressActions(entry)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous))
        .rdShadow()
    }

    @ViewBuilder
    private func progressHeader(chapter: Int, total: Int) -> some View {
        let caption = total == 0
            ? "还没有章节"
            : "第 \(min(chapter + 1, total)) 章 / 共 \(total) 章"
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("进度")
                    .font(RDFont.uiTiny)
                    .tracking(1.2)
                    .foregroundStyle(RDColor.muted)
                Text(caption)
                    .font(RDFont.uiTiny)
                    .tracking(0.5)
                    .foregroundStyle(RDColor.faint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text("进度")
                    .font(RDFont.uiTiny)
                    .tracking(1.2)
                    .foregroundStyle(RDColor.muted)
                Spacer()
                Text(caption)
                    .font(RDFont.uiTiny)
                    .tracking(0.5)
                    .foregroundStyle(RDColor.faint)
            }
        }
    }

    private func chapterManagerRow(_ entry: ShelfEntrySnapshot, book: BookSnapshot) -> some View {
        let total = app.chapterCount(for: book)
        return Button {
            RDHaptic.tap()
            showChapterEditor = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("章节")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.ink)
                    Text(total == 0
                         ? "还没有章节 · 点这里添加"
                         : "第 \(min(entry.progressChapter + 1, total)) 章 · \(app.chapterTitle(for: book, at: entry.progressChapter)) · 共 \(total) 章")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("book.chapters")
        .accessibilityLabel(total == 0 ? "章节，还没有章节，点这里添加" : "章节，共 \(total) 章，编辑")
    }

    @ViewBuilder
    private func progressActions(_ entry: ShelfEntrySnapshot) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                advanceChapterButton(entry)
                markFinishedButton(entry)
            }
        } else {
            HStack(spacing: 10) {
                advanceChapterButton(entry)
                Spacer()
                markFinishedButton(entry)
            }
        }
    }

    private func advanceChapterButton(_ entry: ShelfEntrySnapshot) -> some View {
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
    }

    private func markFinishedButton(_ entry: ShelfEntrySnapshot) -> some View {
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
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 10) {
                        addToWantToReadButton(book)
                        startReadingButton(book)
                    }
                } else {
                    HStack(spacing: 10) {
                        addToWantToReadButton(book)
                        startReadingButton(book)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous))
    }

    private func addToWantToReadButton(_ book: BookSnapshot) -> some View {
        RDButton(title: "加入想读", kind: .secondary, icon: .plus) {
            Task { _ = await app.addBook(book, status: .wantToRead) }
        }
    }

    private func startReadingButton(_ book: BookSnapshot) -> some View {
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

    // MARK: Sessions

    private func sessions(for book: BookSnapshot) -> [SessionSnapshot] {
        app.sessionHistory.filter { $0.bookID == book.id }
    }

    private func sessionsSection(_ book: BookSnapshot) -> some View {
        let rows = sessions(for: book)
        return VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "陪读记录", detail: "\(rows.count) 次")

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, session in
                    sessionRow(session)
                    if index != rows.count - 1 {
                        RDDivider()
                    }
                }
            }

            Text("对话轮次在本机保留 90 天；删除记录不会删除已经确认的思考卡。")
                .font(RDFont.uiTiny)
                .lineSpacing(3)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    private func sessionRow(_ session: SessionSnapshot) -> some View {
        let goal = session.goal?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(goal.isEmpty ? "这次没有写目标" : goal)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(goal.isEmpty ? RDColor.muted : RDColor.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(RDDate.short(session.createdAt)) · \(session.turnCount) 轮 · \(session.isFinished ? "已结束" : "进行中")")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
            }
            Spacer(minLength: 6)
            Button {
                RDHaptic.tap()
                pendingDeleteSession = session
            } label: {
                RDIcon(name: .trash, size: 15, lineWidth: 1.6)
                    .foregroundStyle(RDColor.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("删除这次陪读记录")
            .accessibilityIdentifier("book.session.delete.\(session.id.uuidString)")
        }
        .padding(.vertical, 10)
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
                        cardRow(card)

                        if card.id != cards.last?.id {
                            RDDivider()
                        }
                    }
                }
            }
        }
    }

    // MARK: Remove

    private func cardRow(_ card: CardSnapshot) -> some View {
        Button {
            app.readPath.append(.card(card.id))
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        cardText(card)
                        stancePill(card)
                    }
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        cardText(card)
                        Spacer(minLength: 6)
                        stancePill(card)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
    }

    private func cardText(_ card: CardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.displayTitle)
                .font(RDFont.serif(16, relativeTo: .body))
                .lineSpacing(3)
                .foregroundStyle(RDColor.ink)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(app.meta(for: card.id).chapterTitle) · \(RDDate.short(app.meta(for: card.id).createdAt))")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func stancePill(_ card: CardSnapshot) -> some View {
        if let stance = app.meta(for: card.id).stance {
            RDStancePill(stance: stance)
        }
    }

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

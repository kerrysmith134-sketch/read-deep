import SwiftUI

struct ShelfView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topBar
                    .padding(.bottom, 22)

                greeting

                if app.entries.isEmpty {
                    if app.isBooting {
                        bootPlaceholder
                            .padding(.top, 24)
                            .accessibilityIdentifier("shelf.loading")
                    } else {
                        RDEmptyState(
                            icon: .book,
                            title: "书架还是空的",
                            message: "加一本你正在读的书。读完了，回来讲给我听。",
                            actionTitle: "加一本书",
                            actionIdentifier: "shelf.add.empty"
                        ) {
                            app.showAddBook = true
                        }
                        .padding(.top, 24)
                        .accessibilityIdentifier("shelf.empty")
                    }
                } else {
                    if let book = app.readingEntries.first?.book {
                        readingSection(book)
                            .padding(.top, 26)
                    } else {
                        noReadingCard
                    }

                    if let draft = app.drafts.first {
                        draftBanner(draft)
                            .padding(.top, 18)
                    }

                    if !app.entries(with: .wantToRead).isEmpty {
                        compactSection(title: "想读", entries: app.entries(with: .wantToRead))
                            .padding(.top, 30)
                    }
                    if !app.entries(with: .finished).isEmpty {
                        compactSection(title: "读完", entries: app.entries(with: .finished))
                            .padding(.top, 26)
                    }

                    addBookRow
                        .padding(.top, 22)

                    weeklyStats
                        .padding(.top, 32)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: Binding(get: { app.showAddBook }, set: { app.showAddBook = $0 })) {
            AddBookView(
                initialBook: app.addBookPreview,
                autoStatus: app.addBookAutoStatus
            )
        }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack(alignment: .center) {
            HStack(spacing: 8) {
                Text("读透")
                    .font(RDFont.serif(19, weight: .medium, relativeTo: .headline))
                    .tracking(3.5)
                    .foregroundStyle(RDColor.ink)
                Circle()
                    .fill(RDColor.accent)
                    .frame(width: 4, height: 4)
                    .offset(y: 4)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("读透")

            Spacer()

            Button {
                RDHaptic.tap()
                app.showAddBook = true
            } label: {
                RDIcon(name: .plus, size: 17, lineWidth: 1.8)
                    .foregroundStyle(RDColor.ink)
                    .frame(width: 44, height: 44)
                    .background(RDColor.surface, in: Circle())
                    .overlay(Circle().strokeBorder(RDColor.line, lineWidth: 0.8))
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("加一本书")
            .accessibilityIdentifier("shelf.add")
        }
        .padding(.top, 6)
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(RDDate.kicker())
                .font(RDFont.uiTiny)
                .tracking(1.6)
                .foregroundStyle(RDColor.faint)
                .padding(.bottom, 12)

            Text("\(timeGreeting)。\n今天读到哪儿了？")
                .font(RDFont.display)
                .tracking(0.8)
                .lineSpacing(9)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text("我不替你读。你读完，讲给我听。")
                .font(RDFont.uiSmall)
                .tracking(0.3)
                .foregroundStyle(RDColor.muted)
                .padding(.top, 13)
        }
    }

    /// First frame only: the store is opening (and seeding on first run). Kept
    /// to two lines so the shelf never looks broken while the database opens.
    private var bootPlaceholder: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("正在打开书架…")
                .font(RDFont.serif(20, relativeTo: .title3))
                .foregroundStyle(RDColor.ink)
            Text("第一次启动会放好演示数据，只放一次。")
                .font(RDFont.uiSmall)
                .tracking(0.3)
                .foregroundStyle(RDColor.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timeGreeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }

    // MARK: Reading

    private func readingSection(_ book: BookSnapshot) -> some View {
        let entry = app.entry(forBookID: book.id)
        let chapterIndex = entry?.progressChapter ?? 0
        let total = DemoChapters.total(for: book)
        let cardCount = app.cards(forBookID: book.id).count
        return VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "正在读", detail: "最多同时读 2 本")

            Button {
                app.openBook(book.id)
            } label: {
                VStack(alignment: .leading, spacing: 17) {
                    HStack(alignment: .top, spacing: 15) {
                        RDCover(title: book.title, tone: .forTitle(book.title), width: 66)

                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 8) {
                                RDText.Kicker(
                                    text: "在读 · 第 \(chapterIndex + 1) 章",
                                    color: RDColor.accent
                                )
                                Spacer(minLength: 8)
                                RDIcon(name: .bookmark, size: 13, lineWidth: 1.5)
                                    .foregroundStyle(RDColor.accent.opacity(0.55))
                            }
                            .padding(.bottom, 9)

                            Text(book.title)
                                .font(RDFont.serif(24, relativeTo: .title2))
                                .tracking(0.5)
                                .foregroundStyle(RDColor.ink)
                                .lineLimit(2)
                                .padding(.bottom, 3)

                            Text(book.author)
                                .font(RDFont.uiSmall)
                                .foregroundStyle(RDColor.muted)

                            Spacer(minLength: 10)

                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Text("本章")
                                    .font(RDFont.uiTiny)
                                    .tracking(0.8)
                                    .foregroundStyle(RDColor.faint)
                                Text(DemoChapters.title(for: book, chapterIndex: chapterIndex))
                                    .font(RDFont.serif(14, relativeTo: .subheadline))
                                    .foregroundStyle(RDColor.inkSecondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(minHeight: 96, alignment: .topLeading)
                    }

                    VStack(spacing: 10) {
                        RDProgressDashes(total: total, filled: chapterIndex + 1)
                        HStack {
                            Text("第 \(chapterIndex + 1) 章 / 共 \(total) 章")
                                .font(RDFont.uiTiny)
                                .tracking(0.4)
                                .foregroundStyle(RDColor.muted)
                            Spacer()
                            Text("\(cardCount) 张思考卡")
                                .font(RDFont.uiTiny)
                                .tracking(0.4)
                                .foregroundStyle(cardCount > 0 ? RDColor.pine : RDColor.faint)
                        }
                    }
                }
                .padding(18)
                .background {
                    RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous)
                        .fill(RDColor.surface)
                }
                .rdShadow()
            }
            .buttonStyle(RDPressStyle(scale: 0.99))
            .accessibilityLabel("\(book.title)，\(book.author)，第 \(chapterIndex + 1) 章")
            .accessibilityHint("打开书")
            .accessibilityIdentifier("shelf.readingCard")

            if app.readingEntries.count > 1 {
                VStack(spacing: 0) {
                    ForEach(Array(app.readingEntries.dropFirst())) { other in
                        readingRow(other)
                        if other.id != app.readingEntries.last?.id {
                            RDDivider(inset: 50)
                        }
                    }
                }
                .padding(.top, 4)
            }

            VStack(spacing: 4) {
                RDButton(title: "读完了，聊聊", icon: .arrowRight) {
                    Task { await app.startSession(book: book) }
                }
                .padding(.top, 18)
                .accessibilityIdentifier("shelf.startSession")

                RDTextButton(title: "换一本书", icon: .chevronDown, color: RDColor.muted) {
                    app.showAddBook = true
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func readingRow(_ entry: ShelfEntrySnapshot) -> some View {
        Button {
            app.openBook(entry.book.id)
        } label: {
            HStack(spacing: 14) {
                RDCover(title: entry.book.title, tone: .forTitle(entry.book.title), width: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.book.title)
                        .font(RDFont.serif(17, relativeTo: .headline))
                        .foregroundStyle(RDColor.ink)
                    Text("第 \(entry.progressChapter + 1) 章 / 共 \(DemoChapters.total(for: entry.book)) 章")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                }
                Spacer()
                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
    }

    private var noReadingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("现在没有在读的书")
                .font(RDFont.serif(20, relativeTo: .title3))
                .foregroundStyle(RDColor.ink)
            Text("从想读里挑一本，标成在读。最多同时读 2 本。")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
            RDTextButton(title: "去挑一本", icon: .chevronRight, color: RDColor.accent) {
                app.showAddBook = true
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous))
        .rdShadow()
        .padding(.top, 24)
    }

    // MARK: Compact sections

    private func compactSection(title: String, entries: [ShelfEntrySnapshot]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: title, detail: "\(entries.count) 本")
            VStack(spacing: 0) {
                ForEach(entries) { entry in
                    Button {
                        app.openBook(entry.book.id)
                    } label: {
                        HStack(spacing: 14) {
                            RDCover(title: entry.book.title, tone: .forTitle(entry.book.title), width: 38)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.book.title)
                                    .font(RDFont.serif(17, relativeTo: .headline))
                                    .foregroundStyle(RDColor.ink)
                                Text("\(entry.book.author) · \(entry.status.displayName)")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.muted)
                            }
                            Spacer()
                            RDStatusPill(status: entry.status)
                            RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RDPressStyle(scale: 0.995))
                    .accessibilityIdentifier("shelf.entry.\(entry.book.title)")

                    if entry.id != entries.last?.id {
                        RDDivider(inset: 52)
                    }
                }
            }
        }
    }

    private var addBookRow: some View {
        Button {
            RDHaptic.tap()
            app.showAddBook = true
        } label: {
            HStack(spacing: 10) {
                RDIcon(name: .plus, size: 14, lineWidth: 1.8)
                Text("加一本书")
                    .font(RDFont.uiSmallMedium)
            }
            .foregroundStyle(RDColor.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(RDColor.line, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.99))
        .accessibilityIdentifier("shelf.addRow")
    }

    // MARK: Draft

    private func draftBanner(_ draft: CardSnapshot) -> some View {
        Button {
            RDHaptic.tap()
            app.presentedDraft = DraftBundle(card: draft, meta: app.meta(for: draft.id))
        } label: {
            HStack(spacing: 12) {
                RDSeal(size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("有一张卡还没入档")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.ink)
                    Text(app.meta(for: draft.id).chapterTitle.isEmpty
                         ? "在档案里可以继续"
                         : "\(app.meta(for: draft.id).bookTitle) · \(app.meta(for: draft.id).chapterTitle)")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                }
                Spacer()
                RDIcon(name: .chevronRight, size: 14, lineWidth: 1.7)
                    .foregroundStyle(RDColor.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RDColor.accentSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(RDPressStyle())
        .accessibilityIdentifier("shelf.draftBanner")
    }

    // MARK: Stats

    private var weeklyStats: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "现在")
            HStack(spacing: 0) {
                stat(value: "\(app.readingEntries.count)", label: "本在读")
                verticalRule
                stat(value: "\(app.confirmedCards.count)", label: "张思考卡")
                verticalRule
                stat(value: "\(app.drafts.count)", label: "张未入档")
            }
            .padding(.vertical, 14)
            .overlay(alignment: .top) { RDDivider() }
            .overlay(alignment: .bottom) { RDDivider() }
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(RDFont.numeral)
                .foregroundStyle(RDColor.ink)
                .contentTransition(.numericText())
            Text(label)
                .font(RDFont.uiTiny)
                .tracking(0.7)
                .foregroundStyle(RDColor.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(RDColor.line)
            .frame(width: 0.5, height: 34)
            .padding(.horizontal, 14)
    }
}

#Preview {
    NavigationStack {
        ShelfView()
            .environment(AppContainer(screenshot: .shelf))
    }
}

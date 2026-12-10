import SwiftUI

struct ShelfView: View {
    @Environment(AppModel.self) private var model

    @State private var showBookPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topBar
                    .padding(.bottom, 22)

                if let book = model.currentBook {
                    greeting
                    bookSection(book)
                    primaryActions(book)

                    if let draft = model.draft {
                        draftBanner(draft)
                            .padding(.top, 18)
                    }

                    weekly
                        .padding(.top, 30)
                } else {
                    RDEmptyState(
                        icon: .book,
                        title: "书架还是空的",
                        message: "加一本你正在读的书。读完了，回来讲给我听。",
                        actionTitle: "加一本书"
                    ) {
                        model.sheet = .addBook
                    }
                    .padding(.top, 40)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationBarHidden(true)
        .sheet(isPresented: $showBookPicker) {
            BookPickerSheet()
                .environment(model)
        }
        .task {
            guard model.demo == "picker" else { return }
            try? await Task.sleep(for: .milliseconds(700))
            showBookPicker = true
        }
    }

    // MARK: Top bar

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
                model.sheet = .addBook
            } label: {
                RDIcon(name: .plus, size: 17, lineWidth: 1.8)
                    .foregroundStyle(RDColor.ink)
                    .frame(width: 44, height: 44)
                    .background(RDColor.surface, in: Circle())
                    .overlay(Circle().strokeBorder(RDColor.line, lineWidth: 0.8))
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("加一本书")
        }
        .padding(.top, 6)
    }

    // MARK: Greeting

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

    private var timeGreeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }

    // MARK: Current book

    private func bookSection(_ book: Book) -> some View {
        NavigationLink(value: ReadRoute.book(book.id)) {
            bookCard(book)
        }
        .buttonStyle(RDPressStyle(scale: 0.99))
        .padding(.top, 26)
        .accessibilityLabel("\(book.title)，\(book.author)，\(book.progressLine)")
        .accessibilityHint("打开书")
    }

    private func bookCard(_ book: Book) -> some View {
        let cardCount = model.cards(for: book.id).count
        return VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .top, spacing: 15) {
                RDCover(title: book.title, tone: book.tone, width: 66)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        RDText.Kicker(text: "在读 · 第 \(book.displayChapter) 章", color: RDColor.accent)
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
                        Text(book.chapterTitle)
                            .font(RDFont.serif(14, relativeTo: .subheadline))
                            .foregroundStyle(RDColor.inkSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(minHeight: 96, alignment: .topLeading)
            }

            VStack(spacing: 10) {
                RDProgressDashes(
                    total: max(book.chapterCount, 1),
                    filled: book.status == .done ? book.chapterCount : book.displayChapter
                )

                HStack {
                    Text(book.progressLine)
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

    // MARK: Actions

    private func primaryActions(_ book: Book) -> some View {
        VStack(spacing: 4) {
            RDButton(title: "读完了，聊聊") {
                model.startSession(for: book)
            }
            .padding(.top, 18)

            RDTextButton(title: "换一本书", icon: .chevronDown, color: RDColor.muted) {
                showBookPicker = true
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func draftBanner(_ draft: ThoughtCard) -> some View {
        Button {
            RDHaptic.tap()
            model.sheet = .cardDraft(draft)
        } label: {
            HStack(spacing: 12) {
                RDSeal(size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("有一张卡还没入档")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.ink)
                    Text(draft.chapterTitle)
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
    }

    // MARK: Weekly

    private var weekly: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "这一周")

            HStack(spacing: 0) {
                stat(value: "3", label: "章读完")
                verticalRule
                stat(value: "11", label: "次追问")
                verticalRule
                stat(value: "\(model.weeklyCardCount)", label: "张思考卡")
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

// MARK: - Book picker

struct BookPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(title: "换一本", subtitle: "在读的书只会有一本", onClose: { dismiss() })

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.books) { book in
                        Button {
                            switchReading(to: book)
                        } label: {
                            HStack(spacing: 14) {
                                RDCover(title: book.title, tone: book.tone, width: 38)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(book.title)
                                        .font(RDFont.serif(18, relativeTo: .headline))
                                        .foregroundStyle(RDColor.ink)
                                    Text("\(book.author) · \(pickerLine(book))")
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.muted)
                                }
                                Spacer()
                                if book.id == model.currentBook?.id {
                                    RDIcon(name: .check, size: 16, lineWidth: 2)
                                        .foregroundStyle(RDColor.accent)
                                }
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RDPressStyle(scale: 0.995))
                        .disabled(book.id == model.currentBook?.id)

                        if book.id != model.books.last?.id {
                            RDDivider(inset: 52)
                        }
                    }
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 4)
            }
            .scrollIndicators(.hidden)
        }
        .background(RDColor.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
    }

    private func pickerLine(_ book: Book) -> String {
        guard !book.chapters.isEmpty else { return "未分章" }
        switch book.status {
        case .want: return "想读 · 共 \(book.chapterCount) 章"
        case .done: return "已读完 · \(book.chapterCount) 章"
        case .reading: return "第 \(book.displayChapter) 章 / 共 \(book.chapterCount) 章"
        }
    }

    private func switchReading(to book: Book) {
        if let current = model.currentBook, current.id != book.id,
           let index = model.books.firstIndex(where: { $0.id == current.id }) {
            model.books[index].status = .want
        }
        if let index = model.books.firstIndex(where: { $0.id == book.id }) {
            model.books[index].status = .reading
            model.books[index].lastOpenedAt = .now
        }
        RDHaptic.success()
        model.showToast("现在读《\(book.title)》")
        dismiss()
    }
}

import SwiftUI

struct BookDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let bookID: UUID

    @State private var showRemoveConfirm = false

    private var book: Book? { model.book(id: bookID) }

    var body: some View {
        Group {
            if let book {
                content(book)
            } else {
                RDEmptyState(icon: .book, title: "找不到这本书", message: "它可能已经被移出书架。")
            }
        }
        .background(RDColor.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if let book {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if book.status != .done {
                            Button {
                                guard let index = model.books.firstIndex(where: { $0.id == book.id }) else { return }
                                model.books[index].status = .done
                                model.books[index].currentChapter = max(book.chapters.count - 1, 0)
                                model.showToast("已标为读完")
                            } label: {
                                Label("标为读完", systemImage: "checkmark")
                            }
                        }
                        Button(role: .destructive) {
                            showRemoveConfirm = true
                        } label: {
                            Label("移出书架", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(RDColor.ink)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .confirmationDialog("移出书架？", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("移出《\(book?.title ?? "这本书")》", role: .destructive) {
                model.removeBook(id: bookID)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("思考卡不会跟着删除，它们还在档案里。")
        }
    }

    private func content(_ book: Book) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(book)
                progress(book)
                startButton(book)
                chapters(book)
                thoughtCards(book)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 6)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
    }

    // MARK: Header

    private func header(_ book: Book) -> some View {
        HStack(alignment: .top, spacing: 18) {
            RDCover(title: book.title, tone: book.tone, width: 88)

            VStack(alignment: .leading, spacing: 0) {
                RDStatusPill(status: book.status)
                    .padding(.bottom, 10)

                Text(book.title)
                    .font(RDFont.serif(27, relativeTo: .title))
                    .tracking(0.5)
                    .lineSpacing(3)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 5)

                Text(book.author)
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)

                Spacer(minLength: 12)

                if let year = book.year {
                    Text("\(year) 年版")
                        .font(RDFont.uiTiny)
                        .tracking(0.4)
                        .foregroundStyle(RDColor.faint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 128, alignment: .topLeading)
        }
        .padding(.top, 12)
    }

    // MARK: Progress

    private func progress(_ book: Book) -> some View {
        VStack(spacing: 11) {
            HStack(alignment: .center) {
                Text(book.progressLine)
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)
                Spacer()
                advanceButton(book)
            }

            RDProgressDashes(
                total: max(book.chapterCount, 1),
                filled: book.status == .done ? book.chapterCount : book.displayChapter
            )
        }
        .padding(.top, 24)
    }

    private func advanceButton(_ book: Book) -> some View {
        let finished = book.status == .done || book.chapters.isEmpty
        return Button {
            guard !finished else { return }
            model.advance(bookID: book.id)
        } label: {
            HStack(spacing: 5) {
                RDIcon(name: finished ? .check : .plus, size: 12, lineWidth: 1.9)
                Text(finished ? "已读完" : "读完本章")
                    .font(RDFont.uiTiny)
                    .tracking(0.3)
            }
            .foregroundStyle(finished ? RDColor.muted : RDColor.ink)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(RDColor.surface, in: Capsule(style: .continuous))
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(RDColor.line, lineWidth: 1)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
        .disabled(finished)
        .opacity(finished ? 0.65 : 1)
        .accessibilityLabel(finished ? "已读完" : "读完本章，进度加一")
    }

    // MARK: Primary action

    private func startButton(_ book: Book) -> some View {
        VStack(spacing: 9) {
            RDButton(title: book.chapters.isEmpty ? "聊聊这本书" : "聊聊第 \(book.displayChapter) 章") {
                model.startSession(for: book)
            }

            Text(book.chapters.isEmpty
                 ? "我没有这本书的全文。你说，我来问。"
                 : "这一章：\(book.chapterTitle)")
                .font(RDFont.uiTiny)
                .tracking(0.3)
                .foregroundStyle(RDColor.faint)
        }
        .padding(.top, 20)
    }

    // MARK: Chapters

    private func chapters(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                RDText.Kicker(text: "章节")
                Spacer()
                Text("\(book.chapterCount) 章")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.bottom, 8)

            if book.chapters.isEmpty {
                HStack {
                    Text("还没有分章。读到哪儿，就记到哪儿。")
                        .font(RDFont.serif(14, relativeTo: .subheadline))
                        .foregroundStyle(RDColor.muted)
                    Spacer()
                    RDTextButton(title: "补一章", icon: .plus, color: RDColor.accent) {
                        model.appendChapter(bookID: book.id)
                    }
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(book.chapters.enumerated()), id: \.element.id) { index, chapter in
                        chapterRow(book: book, chapter: chapter, index: index)
                        if index != book.chapters.count - 1 {
                            RDDivider(inset: 38)
                        }
                    }
                }
            }
        }
        .padding(.top, 32)
    }

    private func chapterRow(book: Book, chapter: Chapter, index: Int) -> some View {
        let isCurrent = index == book.currentChapter && book.status != .done

        return Button {
            model.setChapter(bookID: book.id, index: index)
        } label: {
            HStack(spacing: 12) {
                Text(String(format: "%02d", index + 1))
                    .font(RDFont.serif(13, relativeTo: .footnote))
                    .foregroundStyle(isCurrent ? RDColor.accent : RDColor.faint)
                    .frame(width: 26, alignment: .leading)

                Text(chapter.title)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .foregroundStyle(isCurrent ? RDColor.ink : RDColor.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if isCurrent {
                    Text("在读")
                        .font(RDFont.uiTiny)
                        .tracking(0.6)
                        .foregroundStyle(RDColor.accent)
                } else if chapter.cardCount > 0 {
                    Text("\(chapter.cardCount) 张卡")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 11)
            .frame(minHeight: 44)
            .background {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RDColor.accentSoft.opacity(0.55))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
        .accessibilityLabel("第 \(index + 1) 章，\(chapter.title)\(isCurrent ? "，在读" : "")")
    }

    // MARK: Cards

    private func thoughtCards(_ book: Book) -> some View {
        let cards = model.cards(for: book.id)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                RDText.Kicker(text: "思考卡")
                Spacer()
                if !cards.isEmpty {
                    Text("\(cards.count) 张")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                }
            }
            .padding(.bottom, 6)

            if cards.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("还没有思考卡。")
                        .font(RDFont.serif(17, relativeTo: .body))
                        .foregroundStyle(RDColor.inkSecondary)
                    Text("读完这一章，聊几句，就有一张。")
                        .font(RDFont.serif(13, relativeTo: .footnote))
                        .foregroundStyle(RDColor.muted)
                }
                .padding(.vertical, 14)
            } else {
                VStack(spacing: 0) {
                    ForEach(cards) { card in
                        NavigationLink(value: ReadRoute.card(card.id)) {
                            cardRow(card)
                        }
                        .buttonStyle(RDPressStyle(scale: 0.995))
                        if card.id != cards.last?.id {
                            RDDivider()
                        }
                    }
                }
            }
        }
        .padding(.top, 32)
    }

    private func cardRow(_ card: ThoughtCard) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(RDDate.short(card.createdAt)) · \(card.chapterTitle)")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.muted)
                Text(card.judgment)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                .foregroundStyle(RDColor.faint)
                .padding(.top, 16)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

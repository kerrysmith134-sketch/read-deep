import SwiftUI

struct ArchiveView: View {
    @Environment(AppContainer.self) private var app

    private var filteredCards: [CardSnapshot] {
        app.cards(forBookID: app.archiveFilterBookID)
    }

    private var filterBooks: [BookSnapshot] {
        var seen = Set<UUID>()
        var result: [BookSnapshot] = []
        for card in app.confirmedCards {
            let meta = app.meta(for: card.id)
            guard let bookID = meta.bookID, !seen.contains(bookID) else { continue }
            seen.insert(bookID)
            result.append(BookSnapshot(id: bookID, title: meta.bookTitle))
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 18)

                weeklyEntry
                    .padding(.bottom, 22)

                if !app.confirmedCards.isEmpty {
                    filterChips
                        .padding(.bottom, 26)
                }

                if !app.drafts.isEmpty {
                    draftsSection
                        .padding(.bottom, 28)
                }

                cardsSection

                Text("卡片只在这台 iPhone 和你的 iCloud 里。导出由你自己触发。")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.faint)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 34)

                if !app.deletedCards.isEmpty {
                    NavigationLink(value: AppRoute.trash) {
                        HStack(spacing: 12) {
                            RDIcon(name: .trash, size: 15, lineWidth: 1.6)
                                .foregroundStyle(RDColor.muted)
                                .frame(width: 30, height: 30)
                                .background(RDColor.line.opacity(0.45), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("最近删除")
                                    .font(RDFont.uiSmall)
                                    .foregroundStyle(RDColor.ink)
                                Text("\(app.deletedCards.count) 张 · 30 天内可恢复")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer()
                            RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 62)
                        .contentShape(Rectangle())
                        .background(
                            RDColor.surface,
                            in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                        )
                    }
                    .buttonStyle(RDPressStyle(scale: 0.997))
                    .padding(.top, 18)
                    .accessibilityIdentifier("archive.trash")
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text("档案")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)
                Text("只属于你 · 只有确认过的卡会在这里")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.muted)
            }
            Spacer()
            RDSeal(size: 46)
        }
        .padding(.top, 8)
    }

    // MARK: Weekly review

    private var weeklyEntry: some View {
        NavigationLink(value: AppRoute.weekly) {
            HStack(spacing: 12) {
                RDIcon(name: .archive, size: 16, lineWidth: 1.6)
                    .foregroundStyle(RDColor.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("本周回看")
                        .font(RDFont.uiBody)
                        .foregroundStyle(RDColor.ink)
                    Text("\(app.weeklyReviewDocument().cards.count) 张卡 · 只在本机生成")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                }
                Spacer()
                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                    .fill(RDColor.surface)
            )
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("archive.weekly")
    }

    // MARK: Filters

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                RDChip(title: "全部", selected: app.archiveFilterBookID == nil) {
                    app.archiveFilterBookID = nil
                }
                ForEach(filterBooks) { book in
                    RDChip(
                        title: book.title,
                        selected: app.archiveFilterBookID == book.id
                    ) {
                        app.archiveFilterBookID = book.id
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Drafts

    private var draftsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "继续", detail: "\(app.drafts.count) 张未入档")

            VStack(spacing: 0) {
                ForEach(app.drafts) { draft in
                    let meta = app.meta(for: draft.id)
                    Button {
                        RDHaptic.tap()
                        app.presentedDraft = DraftBundle(card: draft, meta: meta)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            RDIcon(name: .pencil, size: 14, lineWidth: 1.6)
                                .foregroundStyle(RDColor.accent)
                                .frame(width: 28, height: 28)
                                .background(RDColor.accentSoft, in: Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                Text(draft.displayTitle)
                                    .font(RDFont.serif(16, relativeTo: .body))
                                    .lineSpacing(3)
                                    .foregroundStyle(RDColor.ink)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                                Text("\(meta.bookTitle) · \(meta.chapterTitle)")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer(minLength: 6)
                            Text("继续")
                                .font(RDFont.uiSmallMedium)
                                .foregroundStyle(RDColor.accent)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RDPressStyle(scale: 0.995))
                    .accessibilityIdentifier("archive.draft")

                    if draft.id != app.drafts.last?.id {
                        RDDivider(inset: 40)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        }
    }

    // MARK: Cards

    private var cardsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(
                title: app.archiveFilterBookID == nil ? "思考卡" : "这本书的卡",
                detail: "\(filteredCards.count) 张"
            )

            if filteredCards.isEmpty {
                RDEmptyState(
                    icon: .archive,
                    title: app.confirmedCards.isEmpty ? "档案还是空的" : "这本还没有卡",
                    message: app.confirmedCards.isEmpty
                        ? "读完一章，聊几句，就有一张草稿。确认之后，它才会出现在这里。"
                        : "换一本书，或者取消筛选看看全部。",
                    actionTitle: app.confirmedCards.isEmpty ? nil : "看全部"
                ) {
                    app.archiveFilterBookID = nil
                }
                .accessibilityIdentifier("archive.empty")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredCards.enumerated()), id: \.element.id) { index, card in
                        cardRow(card, index: index)
                        if card.id != filteredCards.last?.id {
                            RDDivider(inset: 2)
                        }
                    }
                }
            }
        }
    }

    private func cardRow(_ card: CardSnapshot, index: Int) -> some View {
        let meta = app.meta(for: card.id)
        return Button {
            RDHaptic.tap()
            app.archivePath.append(.card(card.id))
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text("\(RDDate.short(meta.createdAt)) · \(meta.bookTitle)")
                        .font(RDFont.uiTiny)
                        .tracking(0.4)
                        .foregroundStyle(RDColor.faint)
                    if !meta.chapterTitle.isEmpty {
                        Text(meta.chapterTitle)
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.faint)
                    }
                    Spacer()
                    if let stance = meta.stance {
                        RDStancePill(stance: stance)
                    }
                }

                Text(card.displayTitle)
                    .font(RDFont.serif(17, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)

                if !card.judgment.isEmpty,
                   card.judgment != card.displayTitle {
                    Text(card.judgment)
                        .font(RDFont.serif(14, relativeTo: .subheadline))
                        .lineSpacing(3)
                        .foregroundStyle(RDColor.muted)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
        .accessibilityIdentifier("archive.card.\(index)")
    }
}

#Preview {
    NavigationStack {
        ArchiveView()
            .environment(AppContainer(screenshot: .shelf))
    }
}

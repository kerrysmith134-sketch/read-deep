import SwiftUI

struct ArchiveView: View {
    @Environment(AppModel.self) private var model

    @State private var filterBookID: UUID?

    private var cards: [ThoughtCard] {
        guard let filterBookID else { return model.confirmedCards }
        return model.confirmedCards.filter { $0.bookID == filterBookID }
    }

    private var filterBooks: [(id: UUID, title: String)] {
        var seen = Set<UUID>()
        return model.confirmedCards.compactMap { card in
            guard !seen.contains(card.bookID) else { return nil }
            seen.insert(card.bookID)
            return (card.bookID, card.bookTitle)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                filters
                    .padding(.top, 20)

                if filterBookID == nil, model.draft != nil {
                    draftSection
                        .padding(.top, 26)
                }

                if filterBookID == nil, model.weeklyCardCount >= 2 {
                    weeklyCard
                        .padding(.top, 26)
                }

                recentSection
                    .padding(.top, 32)

                if filterBookID == nil, !model.staleCards.isEmpty {
                    reviewSection
                        .padding(.top, 34)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 6)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationBarHidden(true)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("档案")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)
                Spacer()
                Text("只属于你")
                    .font(RDFont.uiTiny)
                    .tracking(1.2)
                    .foregroundStyle(RDColor.faint)
            }

            Text("\(model.confirmedCards.count) 张卡 · \(model.booksWithCards) 本书")
                .font(RDFont.uiTiny)
                .tracking(0.6)
                .foregroundStyle(RDColor.muted)
                .padding(.top, 8)
        }
        .padding(.top, 8)
    }

    // MARK: Filters

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                RDChip(title: "全部", selected: filterBookID == nil) {
                    withAnimation(RDMotion.fade) { filterBookID = nil }
                }
                ForEach(filterBooks, id: \.id) { book in
                    RDChip(title: book.title, selected: filterBookID == book.id) {
                        withAnimation(RDMotion.fade) { filterBookID = book.id }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Draft

    private var draftSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "继续")

            if let draft = model.draft {
                Button {
                    RDHaptic.tap()
                    model.sheet = .cardDraft(draft)
                } label: {
                    HStack(spacing: 12) {
                        RDSeal(size: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("有一张卡还没入档")
                                .font(RDFont.uiSmallMedium)
                                .foregroundStyle(RDColor.ink)
                            Text("\(draft.bookTitle) · \(draft.chapterTitle)")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.muted)
                        }
                        Spacer()
                        Text("去确认")
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.accent)
                    }
                    .padding(14)
                    .background(RDColor.accentSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(RDPressStyle())
            }
        }
    }

    // MARK: Weekly

    private var weeklyCard: some View {
        NavigationLink(value: ArchiveRoute.weekly) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    RDSeal(size: 24)
                    RDText.Kicker(text: "本周", color: RDColor.muted)
                    Spacer()
                    RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                        .foregroundStyle(RDColor.muted)
                }
                .padding(.bottom, 12)

                Text("你确认了 \(model.weeklyCardCount) 张卡")
                    .font(RDFont.serif(21, relativeTo: .title3))
                    .foregroundStyle(RDColor.ink)

                Text("AI 根据这些卡做了归类，没有评价你。")
                    .font(RDFont.uiTiny)
                    .tracking(0.2)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 4)
            }
            .padding(18)
            .background {
                RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous)
                    .fill(RDColor.accentSoft.opacity(0.5))
            }
        }
        .buttonStyle(RDPressStyle(scale: 0.99))
    }

    // MARK: Recent cards

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(
                title: filterBookID == nil ? "最近" : filterBooks.first(where: { $0.id == filterBookID })?.title ?? "最近",
                detail: "\(cards.count) 张"
            )

            if cards.isEmpty {
                RDEmptyState(
                    icon: .archive,
                    title: "还没有思考卡",
                    message: "读完一章，和透聊几句。确认过的卡会留在这里。"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(cards) { card in
                        NavigationLink(value: ArchiveRoute.card(card.id)) {
                            cardRow(card)
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))

                        if card.id != cards.last?.id {
                            RDDivider()
                        }
                    }
                }
            }
        }
    }

    private func cardRow(_ card: ThoughtCard) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text("\(RDDate.short(card.createdAt)) · \(card.bookTitle)")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.muted)

                Spacer(minLength: 8)

                if let stance = card.stance {
                    RDStancePill(stance: stance)
                }
            }

            Text(card.judgment)
                .font(RDFont.serif(18, relativeTo: .body))
                .lineSpacing(5)
                .foregroundStyle(RDColor.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Text(card.chapterTitle)
                .font(RDFont.uiTiny)
                .tracking(0.3)
                .foregroundStyle(RDColor.faint)
        }
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }

    // MARK: Review

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "回看")

            if let oldest = model.staleCards.max(by: { $0.createdAt > $1.createdAt }) {
                NavigationLink(value: ArchiveRoute.card(oldest.id)) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("有 \(model.staleCards.count) 张卡，超过 7 天没回看")
                                .font(RDFont.serif(16, relativeTo: .body))
                                .foregroundStyle(RDColor.ink)
                            Text("最早的一张，是 \(oldest.daysOld) 天前写的。")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.muted)
                        }
                        Spacer(minLength: 8)
                        Text("回看")
                            .font(RDFont.uiSmallMedium)
                            .foregroundStyle(RDColor.accent)
                    }
                    .padding(16)
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .rdShadow()
                }
                .buttonStyle(RDPressStyle(scale: 0.99))
            }
        }
    }
}

// MARK: - Card detail

struct CardDetailView: View {
    @Environment(AppModel.self) private var model
    let cardID: UUID

    @State private var selectedStance: Stance?
    @State private var note = ""
    @FocusState private var noteFocused: Bool

    private var card: ThoughtCard? { model.card(id: cardID) }

    var body: some View {
        Group {
            if let card {
                content(card)
            } else {
                RDEmptyState(icon: .archive, title: "找不到这张卡", message: "它可能已经被删除。")
            }
        }
        .background(RDColor.paper)
        .navigationTitle("思考卡")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear {
            if let card {
                selectedStance = card.stance
                note = card.reviewNote
            }
        }
    }

    private func content(_ card: ThoughtCard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(RDDate.short(card.createdAt)) · \(card.bookTitle) · \(card.chapterTitle)")
                    .font(RDFont.uiTiny)
                    .tracking(0.5)
                    .foregroundStyle(RDColor.muted)

                Text(card.judgment)
                    .font(RDFont.serif(26, relativeTo: .title))
                    .tracking(0.4)
                    .lineSpacing(7)
                    .foregroundStyle(RDColor.ink)
                    .padding(.top, 12)

                HStack(spacing: 6) {
                    Text(card.author)
                    Text("·")
                    Text("第 \(card.version) 版")
                    if let reviewed = card.lastReviewedAt {
                        Text("·")
                        Text("回看于 \(RDDate.short(reviewed))")
                    }
                }
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .padding(.top, 10)

                recordedFields(card)
                    .padding(.top, 26)

                reviewSection(card)
                    .padding(.top, 34)

                if !card.reviewNote.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("你上次回看时写下的")
                            .font(RDFont.uiTiny)
                            .tracking(1)
                            .foregroundStyle(RDColor.muted)
                        Text(card.reviewNote)
                            .font(RDFont.serif(16, relativeTo: .body))
                            .lineSpacing(6)
                            .foregroundStyle(RDColor.inkSecondary)
                    }
                    .padding(.top, 24)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)
            .padding(.bottom, 44)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func recordedFields(_ card: ThoughtCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                RDText.Kicker(text: "当时的记录")
                Spacer()
                Text("只读")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.bottom, 14)

            VStack(spacing: 0) {
                ForEach([CardField.expression, .evidence, .question, .transfer]) { field in
                    let value = card.value(for: field)
                    if !value.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(field.label)
                                    .font(RDFont.uiTiny)
                                    .tracking(1.1)
                                    .foregroundStyle(RDColor.muted)
                                if let source = card.sources[field] {
                                    Text(source.rawValue)
                                        .font(RDFont.sans(9, weight: .medium, relativeTo: .caption2))
                                        .foregroundStyle(field == .expression ? RDColor.muted : RDColor.faint)
                                }
                            }
                            Text(value)
                                .font(RDFont.serif(17, relativeTo: .body))
                                .lineSpacing(6)
                                .foregroundStyle(RDColor.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)

                        RDDivider()
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        }
    }

    private func reviewSection(_ card: ThoughtCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDText.Kicker(text: "现在怎么看", color: RDColor.accent)
                .padding(.bottom, 6)

            Text("不用回答。选一个，也算一次回看。")
                .font(RDFont.serif(14, relativeTo: .subheadline))
                .foregroundStyle(RDColor.muted)
                .padding(.bottom, 14)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Stance.allCases) { stance in
                    stanceButton(stance)
                }
            }

            if let stance = selectedStance {
                questionCard(stance)
                    .padding(.top, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))

                TextField("可以只写一句，也可以不写", text: $note, axis: .vertical)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.ink)
                    .lineLimit(1...5)
                    .padding(14)
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(noteFocused ? RDColor.accent.opacity(0.45) : RDColor.line, lineWidth: 1)
                    }
                    .focused($noteFocused)
                    .padding(.top, 12)

                RDButton(title: "保存这次回看", icon: .check) {
                    model.saveReview(cardID: card.id, stance: stance, note: note)
                }
                .padding(.top, 14)
            }
        }
        .animation(RDMotion.calm, value: selectedStance)
    }

    private func stanceButton(_ stance: Stance) -> some View {
        let selected = selectedStance == stance
        return Button {
            RDHaptic.select()
            withAnimation(RDMotion.calm) {
                selectedStance = stance
            }
        } label: {
            HStack(spacing: 6) {
                Text(stance.rawValue)
                    .font(RDFont.uiSmallMedium)
                if selected {
                    RDIcon(name: .check, size: 11, lineWidth: 2)
                }
            }
            .foregroundStyle(selected ? RDColor.inkButtonLabel : RDColor.inkSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(selected ? RDColor.ink : RDColor.surface)
            }
            .overlay {
                if !selected {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
            }
        }
        .buttonStyle(RDPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func questionCard(_ stance: Stance) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RDSeal(size: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text("透问")
                    .font(RDFont.uiTiny)
                    .tracking(1)
                    .foregroundStyle(RDColor.muted)
                Text(stance.question)
                    .font(RDFont.serif(17, relativeTo: .body))
                    .lineSpacing(7)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RDColor.accentSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Weekly review

struct WeeklyReviewView: View {
    @Environment(AppModel.self) private var model

    private var weekly: WeeklyReview { SampleData.weekly }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("AI 根据你确认的 \(weekly.cardCount) 张卡整理")
                    .font(RDFont.uiTiny)
                    .tracking(0.8)
                    .foregroundStyle(RDColor.muted)

                Text("这一周，\n你想过什么")
                    .font(RDFont.serif(30, relativeTo: .title))
                    .tracking(0.5)
                    .lineSpacing(6)
                    .foregroundStyle(RDColor.ink)
                    .padding(.top, 12)

                Text("不是总结，是把你说过的话放回一起。")
                    .font(RDFont.serif(14, relativeTo: .subheadline))
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 10)

                section(number: "01", title: "你想过的问题") {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(weekly.questions, id: \.self) { question in
                            Text(question)
                                .font(RDFont.serif(18, relativeTo: .body))
                                .lineSpacing(6)
                                .foregroundStyle(RDColor.ink)
                            RDDivider()
                        }
                    }
                }

                section(number: "02", title: "反复出现的") {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(weekly.recurring) { thread in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(thread.text)
                                    .font(RDFont.serif(18, relativeTo: .body))
                                    .lineSpacing(5)
                                    .foregroundStyle(RDColor.ink)
                                sourceTag(thread.source)
                            }
                        }
                    }
                }

                section(number: "03", title: "还没有答案的") {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(weekly.unresolved, id: \.self) { item in
                            HStack(alignment: .top, spacing: 9) {
                                Circle()
                                    .strokeBorder(RDColor.muted, lineWidth: 1.2)
                                    .frame(width: 5, height: 5)
                                    .padding(.top, 8)
                                Text(item)
                                    .font(RDFont.serif(17, relativeTo: .body))
                                    .lineSpacing(5)
                                    .foregroundStyle(RDColor.inkSecondary)
                            }
                        }
                    }
                }

                section(number: "04", title: "你记录的变化") {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(weekly.changes) { thread in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(thread.text)
                                    .font(RDFont.serif(18, relativeTo: .body))
                                    .lineSpacing(5)
                                    .foregroundStyle(RDColor.ink)
                                sourceTag(thread.source)
                            }
                        }
                    }
                }

                Text("这些字都是你自己写的。透只做了归类，没有评价你。")
                    .font(RDFont.serif(13, relativeTo: .footnote))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 34)

                Text("没有连续天数，没有成长分。想不起来的时候，可以关掉。")
                    .font(RDFont.serif(12, relativeTo: .caption))
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 6)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 10)
            .padding(.bottom, 44)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("本周")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func section<Content: View>(number: String,
                                        title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(number)
                    .font(RDFont.serif(11, relativeTo: .caption))
                    .foregroundStyle(RDColor.accent)
                Text(title)
                    .font(RDFont.serif(13, relativeTo: .footnote))
                    .tracking(1)
                    .foregroundStyle(RDColor.muted)
            }
            .padding(.bottom, 14)

            content()
        }
        .padding(.top, 34)
    }

    private func sourceTag(_ text: String) -> some View {
        Text(text)
            .font(RDFont.uiTiny)
            .foregroundStyle(RDColor.faint)
    }
}

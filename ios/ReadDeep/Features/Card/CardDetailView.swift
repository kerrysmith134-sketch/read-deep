import SwiftUI

struct CardDetailView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss

    let cardID: UUID

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var note = ""
    @State private var noteSaved = false

    private var card: CardSnapshot? {
        app.confirmedCards.first { $0.id == cardID }
    }

    private var meta: DemoCardMeta { app.meta(for: cardID) }
    private var versions: [CardVersionSnapshot] { app.versionsByCard[cardID] ?? [] }

    var body: some View {
        Group {
            if let card {
                content(card)
            } else {
                RDEmptyState(
                    icon: .archive,
                    title: "这张卡不在了",
                    message: "它可能被删掉了。回档案看看别的卡。",
                    actionTitle: "回档案"
                ) {
                    dismiss()
                }
            }
        }
        .background(RDColor.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await app.loadVersions(for: cardID)
            note = meta.reviewNote ?? ""
        }
        .sheet(isPresented: $showEdit) {
            if let card {
                CardEditView(card: card) { edited in
                    Task { _ = await app.editCard(cardID: cardID, content: edited) }
                }
            }
        }
        .confirmationDialog("删除这张思考卡？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("移到最近删除", role: .destructive) {
                Task {
                    await app.deleteCard(cardID)
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会保留 30 天，可在「档案 → 最近删除」恢复。版本和回看记录一起保留。")
        }
    }

    private func content(_ card: CardSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 20)

                paper(card)

                stanceSection(card)
                    .padding(.top, 24)

                if !history(card).isEmpty {
                    historySection(card)
                        .padding(.top, 28)
                }

                versionsSection(card)
                    .padding(.top, 28)

                deleteSection
                    .padding(.top, 30)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
    }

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

            Spacer()

            RDText.Kicker(text: "思考卡")

            Spacer()

            Button {
                RDHaptic.tap()
                showEdit = true
            } label: {
                Text("编辑")
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityIdentifier("cardDetail.edit")
        }
        .padding(.top, 2)
    }

    // MARK: Paper

    private func paper(_ card: CardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDText.Kicker(text: "当时的记录 · 只读", color: RDColor.accent)
                .padding(.bottom, 10)

            Text(card.displayTitle)
                .font(RDFont.serif(24, relativeTo: .title2))
                .lineSpacing(4)
                .tracking(0.4)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Text(meta.bookTitle.isEmpty ? "未关联" : meta.bookTitle)
                if !meta.chapterTitle.isEmpty {
                    Text("·")
                    Text(meta.chapterTitle)
                }
                Text("· 第 \(card.version) 版")
            }
            .font(RDFont.uiTiny)
            .tracking(0.4)
            .foregroundStyle(RDColor.muted)
            .padding(.top, 6)

            RDDivider()
                .padding(.vertical, 18)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(CardFieldKey.allCases, id: \.self) { key in
                    let value = card.value(for: key).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !value.isEmpty {
                        fieldBlock(key, value: value)
                    }
                }
            }

            HStack(alignment: .top, spacing: 7) {
                RDIcon(name: .lock, size: 12, lineWidth: 1.5)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 2)
                Text("这是当时写下的内容，不会被后来的编辑覆盖；旧版都在下面的版本历史里。")
                    .font(RDFont.serif(12, relativeTo: .caption))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 18)
        }
        .padding(22)
        .background {
            RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous)
                .fill(RDColor.surface)
        }
        .rdShadow()
    }

    private func fieldBlock(_ key: CardFieldKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(key.label)
                    .font(RDFont.uiTiny)
                    .tracking(1.1)
                    .foregroundStyle(RDColor.muted)
                if let source = meta.sources[key] {
                    Text(source.rawValue)
                        .font(RDFont.sans(9, weight: .medium, relativeTo: .caption2))
                        .tracking(0.3)
                        .foregroundStyle(source.isMachine ? RDColor.accent : RDColor.faint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            source.isMachine ? RDColor.accentSoft.opacity(0.6) : RDColor.line.opacity(0.5),
                            in: Capsule(style: .continuous)
                        )
                }
                Spacer()
            }

            Text(value)
                .font(key == .judgment ? RDFont.serif(20, relativeTo: .title3) : RDFont.serif(17, relativeTo: .body))
                .lineSpacing(6)
                .tracking(0.2)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: History

    private func history(_ card: CardSnapshot) -> [CardReviewRecord] {
        app.reviewsByCard[card.id] ?? []
    }

    private func historySection(_ card: CardSnapshot) -> some View {
        let records = history(card)
        return VStack(alignment: .leading, spacing: 10) {
            RDSectionHeader(title: "回看历史", detail: "\(records.count) 次")
            ForEach(records) { record in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(RDDate.short(record.createdAt))
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                        .frame(width: 64, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.stance.displayName)
                            .font(RDFont.uiSmall)
                            .foregroundStyle(RDColor.ink)
                        if let note = record.note, !note.isEmpty {
                            Text(note)
                                .font(RDFont.serif(14, relativeTo: .subheadline))
                                .foregroundStyle(RDColor.inkSecondary)
                        }
                    }
                }
                .accessibilityIdentifier("cardDetail.history")
            }
        }
    }

    // MARK: Stance

    private func stanceSection(_ card: CardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            RDSectionHeader(title: "现在怎么看", detail: meta.stance?.displayName)

            HStack(spacing: 8) {
                ForEach(Array(ReviewStance.allCases.prefix(2)), id: \.self) { stance in
                    stanceButton(stance, card: card)
                }
            }
            HStack(spacing: 8) {
                ForEach(Array(ReviewStance.allCases.suffix(2)), id: \.self) { stance in
                    stanceButton(stance, card: card)
                }
            }

            if let stance = meta.stance {
                VStack(alignment: .leading, spacing: 8) {
                    Text(stancePrompt(stance))
                        .font(RDFont.serif(14, relativeTo: .subheadline))
                        .foregroundStyle(RDColor.inkSecondary)
                    TextField("可以只写一句，也可以不写", text: $note, axis: .vertical)
                        .font(RDFont.serif(15, relativeTo: .subheadline))
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.ink)
                        .tint(RDColor.accent)
                        .lineLimit(1...4)
                        .padding(12)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(RDColor.line, lineWidth: 1)
                        }
                        .accessibilityIdentifier("cardDetail.note")

                    HStack(spacing: 10) {
                        Button {
                            RDHaptic.select()
                            let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
                            Task {
                                await app.review(cardID: cardID, stance: stance, note: text.isEmpty ? nil : text)
                                noteSaved = true
                            }
                        } label: {
                            Text(noteSaved ? "已保存" : "保存这一句")
                                .font(RDFont.uiSmallMedium)
                                .foregroundStyle(noteSaved ? RDColor.pine : RDColor.accent)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("cardDetail.saveNote")
                        Spacer()
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    private func stanceButton(_ stance: ReviewStance, card: CardSnapshot) -> some View {
        let selected = meta.stance == stance
        return Button {
            RDHaptic.select()
            noteSaved = false
            Task { await app.review(cardID: cardID, stance: stance, note: note.isEmpty ? nil : note) }
        } label: {
            Text(stance.displayName)
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(selected ? RDColor.inkButtonLabel : RDColor.inkSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? RDColor.pine : RDColor.surface)
                }
                .overlay {
                    if !selected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(RDColor.line, lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
        .accessibilityIdentifier("cardDetail.stance.\(stance.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stancePrompt(_ stance: ReviewStance) -> String {
        switch stance {
        case .agree: "如果现在要补一个反例，你会补什么？"
        case .changed: "哪里变了——证据、前提，还是结论？"
        case .applied: "在哪件事上用上了？结果和预期一样吗？"
        case .unclear: "卡住你的是哪个词，或哪一步？"
        }
    }

    // MARK: Versions

    private func versionsSection(_ card: CardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: "版本历史", detail: "共 \(max(versions.count, 1)) 版")

            VStack(spacing: 0) {
                ForEach(versions) { version in
                    HStack(alignment: .top, spacing: 10) {
                        Text("第 \(version.snapshot.version) 版")
                            .font(RDFont.uiSmallMedium)
                            .foregroundStyle(version.snapshot.version == card.version ? RDColor.accent : RDColor.inkSecondary)
                            .frame(width: 70, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(version.snapshot.judgment.isEmpty
                                 ? version.snapshot.displayTitle
                                 : version.snapshot.judgment)
                                .font(RDFont.serif(14, relativeTo: .subheadline))
                                .foregroundStyle(RDColor.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text("\(RDDate.short(version.createdAt)) · 内容哈希 \(version.contentHash.prefix(8))")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.faint)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)

                    if version.id != versions.last?.id {
                        RDDivider()
                    }
                }

                if versions.isEmpty {
                    Text("还没有版本记录。")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        }
    }

    private var deleteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                RDHaptic.tap()
                showDeleteConfirm = true
            } label: {
                HStack(spacing: 8) {
                    RDIcon(name: .trash, size: 14, lineWidth: 1.7)
                    Text("删除这张卡")
                        .font(RDFont.uiSmallMedium)
                }
                .foregroundStyle(RDColor.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle(scale: 0.997))
            .accessibilityIdentifier("cardDetail.delete")

            Text("删除后有 30 天可以在「档案 → 最近删除」里恢复；30 天后连同版本与回看记录彻底删除。")
                .font(RDFont.uiTiny)
                .lineSpacing(4)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Edit

struct CardEditView: View {
    @Environment(\.dismiss) private var dismiss

    let card: CardSnapshot
    var onSave: (CardSnapshot) -> Void

    @State private var draft: CardSnapshot
    @FocusState private var focused: CardFieldKey?

    init(card: CardSnapshot, onSave: @escaping (CardSnapshot) -> Void) {
        self.card = card
        self.onSave = onSave
        _draft = State(initialValue: card)
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "编辑思考卡",
                subtitle: "保存后版本 +1，旧版保留",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(CardFieldKey.allCases, id: \.self) { key in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(key.label)
                                .font(RDFont.uiTiny)
                                .tracking(1.1)
                                .foregroundStyle(RDColor.muted)
                            TextField(key.hint, text: Binding(
                                get: { draft.value(for: key) },
                                set: { draft.setValue($0, for: key) }
                            ), axis: .vertical)
                            .font(RDFont.serif(17, relativeTo: .body))
                            .lineSpacing(5)
                            .foregroundStyle(RDColor.ink)
                            .tint(RDColor.accent)
                            .focused($focused, equals: key)
                            .lineLimit(1...8)
                            .padding(12)
                            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(RDColor.line, lineWidth: 1)
                            }
                            .accessibilityIdentifier("card.field.\(key.rawValue)")
                        }
                    }
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 0) {
                RDDivider()
                RDButton(title: "保存新版本", icon: .check) {
                    RDHaptic.success()
                    onSave(draft)
                    dismiss()
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 12)
                .padding(.bottom, 10)
                .accessibilityIdentifier("cardEdit.save")
            }
            .background(RDColor.paper)
        }
        .background(RDColor.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }
}

#Preview {
    NavigationStack {
        CardDetailView(cardID: UUID())
            .environment(AppContainer(screenshot: .card))
    }
}

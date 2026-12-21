import SwiftUI

struct SettingsView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var keyInput = ""
    @State private var showDeleteConfirm = false
    @State private var showScreenshotMemory = false

    /// Accessibility sizes get the stacked row: kicker on its own line, then
    /// the value/control full width underneath. Below that the rows keep the
    /// horizontal rhythm exactly as drawn.
    private var isAX: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                section("AI 与模型") {
                    VStack(spacing: 0) {
                        providerRow
                        RDDivider(inset: 58)
                        modelRow
                        RDDivider(inset: 58)
                        keyRow
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                }

                section("陪读偏好") {
                    VStack(spacing: 0) {
                        preferencesToggle
                        ForEach(app.notes) { note in
                            RDDivider(inset: 58)
                            noteRow(note)
                        }
                        RDDivider(inset: 58)
                        addNoteRow
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))

                    Text("这些是对你阅读方式的观察，只在本机/iCloud，可随时关掉或删掉。默认关闭，新会话最多带 3 条。")
                        .font(RDFont.uiTiny)
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.faint)
                        .padding(.horizontal, 4)
                        .padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }

                section("记忆与隐私") {
                    VStack(spacing: 0) {
                        NavigationLink {
                            MemoryView()
                        } label: {
                            settingsRow(
                                icon: .archive,
                                title: "AI 记得什么",
                                detail: memoryDetail
                            ) {
                                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                    .foregroundStyle(RDColor.faint)
                            }
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))
                        .accessibilityIdentifier("settings.memory")

                        RDDivider(inset: 58)

                        syncRow
                        RDDivider(inset: 58)
                        exportRow
                        RDDivider(inset: 58)
                        exportJSONRow
                        RDDivider(inset: 58)
                        diagnosticsRow
                        RDDivider(inset: 58)
                        feedbackRow
                        RDDivider(inset: 58)
                        readerCasesRow
                        RDDivider(inset: 58)
                        NavigationLink {
                            PrivacyView()
                        } label: {
                            settingsRow(
                                icon: .lock,
                                title: "隐私说明",
                                detail: "数据、记忆和删除的边界"
                            ) {
                                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                    .foregroundStyle(RDColor.faint)
                            }
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))
                        .accessibilityIdentifier("settings.privacy")

                        RDDivider(inset: 58)

                        Button {
                            RDHaptic.warning()
                            showDeleteConfirm = true
                        } label: {
                            HStack(alignment: isAX ? .top : .center, spacing: 12) {
                                rowIcon(.trash, tint: RDColor.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("清空演示数据")
                                        .font(RDFont.uiSmall)
                                        .foregroundStyle(RDColor.accent)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("书架、卡片和草稿都会消失")
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.faint)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, isAX ? 14 : 0)
                            .frame(minHeight: 62)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))
                        .accessibilityIdentifier("settings.clear")
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                }

                section("关于") {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("读透不替你读。")
                                .font(RDFont.serif(19, relativeTo: .headline))
                                .foregroundStyle(RDColor.ink)
                            Text("不存非公版全文，不引用原文，不判断对错，不编造标准答案。AI 只整理，没有改你的意思。")
                                .font(RDFont.serif(13, relativeTo: .footnote))
                                .lineSpacing(5)
                                .foregroundStyle(RDColor.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))

                        infoRow(title: "教练方法", value: "coach-v1 · 演示")
                            .padding(.top, 14)

                        infoRow(title: "版本", value: AppVersion.display)
                            .padding(.top, 10)
                    }
                }

                Text("书架、卡片和偏好存在这台 iPhone；对话会发给你选择的模型供应商。Key 只存本机。")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.faint)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 30)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("清空演示数据？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("清空全部", role: .destructive) {
                Task { await app.clearAllData() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("书架、思考卡和草稿都会消失，且不能撤销。")
        }
        .navigationDestination(isPresented: $showScreenshotMemory) {
            MemoryView()
        }
        .task {
            if app.screenshot == .memory { showScreenshotMemory = true }
        }
    }

    // MARK: Header

    private var header: some View {
        Group {
            if isAX {
                // The seal only needs the title's line; giving the tagline the
                // full column keeps it from orphaning a single character.
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("我的")
                            .font(RDFont.pageTitle)
                            .tracking(1)
                            .foregroundStyle(RDColor.ink)
                        Spacer(minLength: 8)
                        RDSeal(size: 46)
                    }
                    Text("本地优先 · 没有账号 · 没有排行榜")
                        .font(RDFont.uiTiny)
                        .tracking(0.4)
                        .foregroundStyle(RDColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("我的")
                            .font(RDFont.pageTitle)
                            .tracking(1)
                            .foregroundStyle(RDColor.ink)
                        Text("本地优先 · 没有账号 · 没有排行榜")
                            .font(RDFont.uiTiny)
                            .tracking(0.4)
                            .foregroundStyle(RDColor.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    RDSeal(size: 46)
                }
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 30)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDSectionHeader(title: title)
            content()
        }
        .padding(.bottom, 28)
    }

    // MARK: AI rows

    private var providerRow: some View {
        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 6) {
                    providerIdentity
                    providerMenu
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    providerIdentity
                    Spacer(minLength: 8)
                    providerMenu
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isAX ? 14 : 0)
        .frame(minHeight: 62)
    }

    /// Name + endpoint, read as one element instead of the raw endpoint URL.
    private var providerIdentity: some View {
        HStack(alignment: isAX ? .top : .center, spacing: 12) {
            rowIcon(.spark)
            VStack(alignment: .leading, spacing: 2) {
                Text("供应商")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                Text(app.currentProvider.baseURL.absoluteString)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .lineLimit(isAX ? 3 : 1)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                    // The URL is for the eye only; reading it aloud is noise.
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("供应商，当前 \(app.currentProvider.displayName)")
        }
    }

    private var providerMenu: some View {
        Menu {
            ForEach(LLMProviderPresets.all) { provider in
                Button {
                    app.selectProvider(provider)
                } label: {
                    if provider.id == app.selectedProviderID {
                        Label(provider.displayName, systemImage: "checkmark")
                    } else {
                        Text(provider.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(app.currentProvider.displayName)
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                RDIcon(name: .chevronDown, size: 12, lineWidth: 1.8)
                    .foregroundStyle(RDColor.muted)
            }
            .frame(maxWidth: isAX ? .infinity : nil, alignment: .leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settings.provider")
        .accessibilityLabel("选择供应商，当前 \(app.currentProvider.displayName)")
    }

    private var modelRow: some View {
        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        rowIcon(.sliders)
                        Text("模型")
                            .font(RDFont.uiSmall)
                            .foregroundStyle(RDColor.ink)
                    }
                    modelField
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(RDColor.line, lineWidth: 1)
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    rowIcon(.sliders)
                    Text("模型")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.ink)
                    Spacer(minLength: 8)
                    modelField
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 190)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isAX ? 14 : 0)
        .frame(minHeight: 62)
    }

    /// The field carries its own 44pt hit area at every size: as a borderless
    /// TextField its intrinsic height was only the glyphs, which the audit
    /// flagged as too small. Normal layout centers the same text in a 62pt row.
    private var modelField: some View {
        TextField("模型名", text: Binding(
            get: { app.modelName },
            set: { app.modelName = $0 }
        ))
        .font(RDFont.sans(12, relativeTo: .footnote))
        .foregroundStyle(RDColor.inkSecondary)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .lineLimit(1)
        .frame(minHeight: 44)
        .accessibilityIdentifier("settings.model")
    }

    /// A memory-only key must not claim to be saved: the status line already
    /// says "仅本次运行有效（内存）", so the button agrees instead of fighting it.
    private var saveKeyTitle: String {
        switch app.keyStatus {
        case .missing: "保存"
        case .keychain: "已保存"
        case .memoryOnly: "仅本次"
        }
    }

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: isAX ? 12 : 10) {
            keyHeader

            if isAX {
                VStack(alignment: .leading, spacing: 10) {
                    keyField
                    HStack {
                        Spacer(minLength: 0)
                        saveKeyButton
                    }
                }
            } else {
                HStack(spacing: 8) {
                    keyField
                    saveKeyButton
                }
            }

            Text("Key 先存本机 Keychain（仅这台设备）；不可用时只在这次运行的内存里，重启就清空。不写日志、不进截图。")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var keyHeader: some View {
        if isAX {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    rowIcon(.lock)
                    Text("API Key")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.ink)
                }
                keyStatusText
                if app.keyStatus != .missing {
                    maskedKeyText
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 12) {
                rowIcon(.lock)
                VStack(alignment: .leading, spacing: 2) {
                    Text("API Key")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.ink)
                        .lineLimit(1)
                    keyStatusText
                }
                Spacer(minLength: 8)
                if app.keyStatus != .missing {
                    maskedKeyText
                        .layoutPriority(1)
                }
            }
        }
    }

    private var keyStatusText: some View {
        Text(app.keyStatus.label)
            .font(RDFont.uiTiny)
            .foregroundStyle(app.keyStatus == .missing ? RDColor.faint : RDColor.pine)
            .lineLimit(isAX ? 2 : 1)
            .minimumScaleFactor(isAX ? 1 : 0.85)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("settings.keyStatus")
    }

    private var maskedKeyText: some View {
        Text(app.maskedKey)
            .font(RDFont.sans(11, weight: .regular, relativeTo: .caption2))
            .foregroundStyle(RDColor.muted)
            .lineLimit(isAX ? 2 : 1)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("settings.keyMasked")
    }

    private var keyField: some View {
        SecureField("sk-...", text: $keyInput)
            .font(RDFont.sans(12, relativeTo: .footnote))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(RDColor.line, lineWidth: 1)
            }
            .accessibilityIdentifier("settings.key")
    }

    private var saveKeyButton: some View {
        Button {
            RDHaptic.select()
            app.saveKey(keyInput)
            keyInput = ""
        } label: {
            Text(saveKeyTitle)
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(app.keyStatus == .missing ? RDColor.accent : RDColor.pine)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, isAX ? 16 : 0)
                .frame(minWidth: isAX ? 88 : 52, minHeight: 44)
                .background {
                    if isAX {
                        Capsule(style: .continuous).fill(RDColor.paper)
                    }
                }
                .overlay {
                    if isAX {
                        Capsule(style: .continuous).strokeBorder(RDColor.line, lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settings.saveKey")
    }

    // MARK: Preferences

    private var preferencesToggle: some View {
        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 12) {
                        rowIcon(.person)
                        preferencesLabel
                    }
                    preferencesSwitch
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    rowIcon(.person)
                    preferencesLabel
                    Spacer()
                    preferencesSwitch
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isAX ? 14 : 0)
        .frame(minHeight: 62)
    }

    private var preferencesLabel: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("陪读偏好")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.ink)
            Text("\(app.notes.count) 条观察 · 开启时最多带 3 条")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var preferencesSwitch: some View {
        RDSwitch(
            isOn: app.preferencesEnabled,
            accessibilityLabel: "陪读偏好",
            accessibilityIdentifier: "settings.preferencesToggle"
        ) {
            app.preferencesEnabled.toggle()
        }
    }

    private func noteRow(_ note: CoachNoteSnapshot) -> some View {
        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 8) {
                    noteText(note)
                    HStack(spacing: 8) {
                        // Claim the whole leftover line: a Spacer here was
                        // winning the width and forcing this label to ellipsis.
                        noteState(note)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        noteToggle(note)
                        noteDelete(note)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        noteText(note)
                        noteState(note)
                    }
                    Spacer(minLength: 6)
                    noteToggle(note)
                    noteDelete(note)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isAX ? 14 : 10)
    }

    private func noteText(_ note: CoachNoteSnapshot) -> some View {
        Text(note.text)
            .font(RDFont.serif(14, relativeTo: .subheadline))
            .lineSpacing(3)
            .foregroundStyle(RDColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func noteState(_ note: CoachNoteSnapshot) -> some View {
        Text(note.enabled ? "会带入会话" : "已关闭")
            .font(RDFont.uiTiny)
            .foregroundStyle(RDColor.muted)
            .lineLimit(1)
    }

    private func noteToggle(_ note: CoachNoteSnapshot) -> some View {
        RDSwitch(
            isOn: note.enabled,
            accessibilityLabel: "开关这条偏好：\(note.text)",
            accessibilityIdentifier: "settings.note.toggle.\(note.id.uuidString)"
        ) {
            Task { await app.toggleNote(note) }
        }
    }

    private func noteDelete(_ note: CoachNoteSnapshot) -> some View {
        Button {
            RDHaptic.tap()
            Task { await app.deleteNote(note) }
        } label: {
            RDIcon(name: .trash, size: 14, lineWidth: 1.6)
                .foregroundStyle(RDColor.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("删除这条偏好")
        .accessibilityIdentifier("settings.note.delete")
    }

    private var addNoteRow: some View {
        Button {
            RDHaptic.tap()
            Task { await app.addSampleNote() }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                RDIcon(name: .plus, size: 13, lineWidth: 1.8)
                    .padding(.top, isAX ? 8 : 0)
                Text("加一条（演示，最多 5 条）")
                    .font(RDFont.uiSmall)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .foregroundStyle(RDColor.muted)
            .padding(.horizontal, 16)
            .padding(.vertical, isAX ? 6 : 0)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("settings.note.add")
    }

    // MARK: Sync

    private var memoryDetail: String {
        if app.confirmedCards.isEmpty { return "还没有已确认的卡" }
        if app.memoryEligibleCards.isEmpty { return "全部已关闭 · 可随时打开" }
        let off = app.memoryDisabledCardIDs.count
        return off == 0
            ? "\(app.memoryEligibleCards.count) 张可带入 · 默认最近 2 张"
            : "\(app.memoryEligibleCards.count) 张可带入 · 已关 \(off) 张"
    }

    private var syncRow: some View {
        settingsRow(
            icon: .archive,
            title: "iCloud 同步",
            detail: app.syncStatus.userMessage
        ) {
            EmptyView()
        }
        .accessibilityIdentifier("settings.sync")
    }

    // MARK: Export

    private var exportRow: some View {
        Group {
            if let url = app.exportURL {
                ShareLink(
                    item: url,
                    subject: Text("读透导出"),
                    message: Text("思考卡与陪读偏好")
                ) {
                    settingsRow(
                        icon: .share,
                        title: "导出我的数据",
                        detail: "Markdown，卡片和来源都在"
                    ) {
                        RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                            .foregroundStyle(RDColor.faint)
                    }
                }
                .buttonStyle(RDPressStyle(scale: 0.997))
                .accessibilityIdentifier("settings.export")
            } else {
                settingsRow(
                    icon: .share,
                    title: "导出我的数据",
                    detail: "正在准备文件…"
                ) {
                    EmptyView()
                }
                .opacity(0.5)
            }
        }
    }

    private var exportJSONRow: some View {
        Group {
            if let url = app.exportJSONURL {
                ShareLink(
                    item: url,
                    subject: Text("读透导出（JSON）"),
                    message: Text("结构化思考卡，便于备份或迁移")
                ) {
                    settingsRow(
                        icon: .archive,
                        title: "导出 JSON",
                        detail: "结构化数据，备份/迁移用"
                    ) {
                        RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                            .foregroundStyle(RDColor.faint)
                    }
                }
                .buttonStyle(RDPressStyle(scale: 0.997))
                .accessibilityIdentifier("settings.exportJSON")
            } else {
                settingsRow(
                    icon: .archive,
                    title: "导出 JSON",
                    detail: "正在准备文件…"
                ) {
                    EmptyView()
                }
                .opacity(0.5)
            }
        }
    }

    private var feedbackRow: some View {
        NavigationLink {
            FeedbackListView()
        } label: {
            settingsRow(
                icon: .sliders,
                title: "反馈记录",
                detail: "\(app.feedbackRecords.count) 条 · 只在本机"
            ) {
                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                    .foregroundStyle(RDColor.faint)
            }
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("settings.feedback")
    }

    private var readerCasesRow: some View {
        NavigationLink {
            ReaderCaseListView()
        } label: {
            settingsRow(
                icon: .spark,
                title: "本读者案例",
                detail: "\(app.readerCases.count) 条 · \(app.readerCasesEnabled ? "已开启" : "已关闭")"
            ) {
                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                    .foregroundStyle(RDColor.faint)
            }
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("settings.readerCases")
    }

    private var diagnosticsRow: some View {
        Group {
            if let url = app.diagnosticsURL {
                ShareLink(
                    item: url,
                    subject: Text("读透诊断事件"),
                    message: Text("只有事件名和白名单字段，不含对话内容")
                ) {
                    settingsRow(
                        icon: .lock,
                        title: "导出诊断事件",
                        detail: "事件名 + 白名单字段，不含内容"
                    ) {
                        RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                            .foregroundStyle(RDColor.faint)
                    }
                }
                .buttonStyle(RDPressStyle(scale: 0.997))
                .accessibilityIdentifier("settings.diagnostics")
            } else {
                settingsRow(
                    icon: .lock,
                    title: "导出诊断事件",
                    detail: "正在准备文件…"
                ) {
                    EmptyView()
                }
                .opacity(0.5)
            }
        }
    }

    // MARK: Rows

    private func rowIcon(_ icon: RDIconName, tint: Color = RDColor.muted) -> some View {
        RDIcon(name: icon, size: 15, lineWidth: 1.6)
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(RDColor.line.opacity(0.45), in: Circle())
    }

    private func settingsRow<Trailing: View>(
        icon: RDIconName,
        title: String,
        detail: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: isAX ? .top : .center, spacing: 12) {
            rowIcon(icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing()
                .padding(.top, isAX ? 6 : 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isAX ? 14 : 0)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }

    /// Quiet key/value row used by 关于. At AX sizes the two lines stack so the
    /// value can never be squeezed off the card.
    private func infoRow(title: String, value: String) -> some View {
        Group {
            if isAX {
                VStack(alignment: .leading, spacing: 4) {
                    infoTitle(title)
                    infoValue(value)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack {
                    infoTitle(title)
                    Spacer(minLength: 8)
                    infoValue(value)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, isAX ? 14 : 0)
        .frame(minHeight: 54)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
    }

    private func infoTitle(_ text: String) -> some View {
        Text(text)
            .font(RDFont.uiSmall)
            .foregroundStyle(RDColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func infoValue(_ text: String) -> some View {
        Text(text)
            .font(RDFont.uiTiny)
            .foregroundStyle(RDColor.faint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    private let sections: [(String, String, String)] = [
        ("01", "我不看你的书", "读透不存非公版全文，也不要求你上传。你写下的只是转述、例子，和一个位置。"),
        ("02", "AI 看得到什么", "当前会话里你说的话，以及你允许带入的少量旧卡和陪读偏好。你可以在「我的 → AI 记得什么」长期关掉某张卡，也可以在会话顶部的「本次发送」逐张取消。它看不到书的原文，也不会假装看过。"),
        ("03", "对话会发给谁", "只发给你在设置里选择的模型供应商，用它自己的额度。读透没有自己的服务器，也不转存对话；供应商如何处理，以它的条款为准。"),
        ("04", "数据在哪里", "当前版本只存在这台设备（本地 SQLite）。启用 iCloud 后同步到你的私有库；未登录时全部功能照样可用。会话轮次 90 天后在本机删除；诊断事件只记事件名与白名单字段，13 个月后删除；安全事件只记类别与状态，180 天后删除。"),
        ("05", "语音怎么处理", "只有你点麦克风才会启动；优先在本机识别，音频不保存，转写要你确认后才发送。拒绝权限就继续打字。"),
        ("06", "你能做什么", "随时关掉偏好、导出卡片、删除全部数据。删除会连同会话、卡片版本、反馈、安全记录、诊断事件和本机保存的 Key 一起删掉。")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("隐私说明")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text("默认把数据留在你的设备上。")
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 8)

                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(section.0)
                                .font(RDFont.serif(11, relativeTo: .caption))
                                .foregroundStyle(RDColor.accent)
                            Text(section.1)
                                .font(RDFont.serif(18, relativeTo: .headline))
                                .foregroundStyle(RDColor.ink)
                        }
                        Text(section.2)
                            .font(RDFont.serif(15, relativeTo: .body))
                            .lineSpacing(6)
                            .foregroundStyle(RDColor.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 28)
                }

                Text("版本 \(AppVersion.display) · 2026-12")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 36)
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("隐私说明")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .accessibilityIdentifier("privacy.root")
    }
}

#Preview {
    NavigationStack {
        SettingsView()
            .environment(AppContainer(screenshot: .settings))
    }
}

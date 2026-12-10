import SwiftUI

struct SettingsView: View {
    @Environment(AppContainer.self) private var app

    @State private var keyInput = ""
    @State private var showDeleteConfirm = false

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
                        syncRow
                        RDDivider(inset: 58)
                        exportRow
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
                            HStack(spacing: 12) {
                                rowIcon(.trash, tint: RDColor.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("清空演示数据")
                                        .font(RDFont.uiSmall)
                                        .foregroundStyle(RDColor.accent)
                                    Text("书架、卡片和草稿都会消失")
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.faint)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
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

                        HStack {
                            Text("教练方法")
                                .font(RDFont.uiSmall)
                                .foregroundStyle(RDColor.ink)
                            Spacer()
                            Text("coach-v1 · 演示")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 54)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                        .padding(.top, 14)

                        HStack {
                            Text("版本")
                                .font(RDFont.uiSmall)
                                .foregroundStyle(RDColor.ink)
                            Spacer()
                            Text("0.2 · Demo")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 54)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                        .padding(.top, 10)
                    }
                }

                Text("所有数据只在这台 iPhone 和你的 iCloud 里。演示版不联网，重启后回到初始状态。")
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.faint)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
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
    }

    // MARK: Header

    private var header: some View {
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
            }
            Spacer()
            RDSeal(size: 46)
        }
        .padding(.top, 8)
        .padding(.bottom, 30)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RDText.Kicker(text: title)
                .padding(.bottom, 10)
            content()
        }
        .padding(.bottom, 28)
    }

    // MARK: AI rows

    private var providerRow: some View {
        HStack(spacing: 12) {
            rowIcon(.spark)
            VStack(alignment: .leading, spacing: 2) {
                Text("供应商")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                Text(app.currentProvider.baseURL.absoluteString)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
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
                    RDIcon(name: .chevronDown, size: 12, lineWidth: 1.8)
                        .foregroundStyle(RDColor.muted)
                }
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("settings.provider")
            .accessibilityLabel("选择供应商，当前 \(app.currentProvider.displayName)")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 62)
    }

    private var modelRow: some View {
        HStack(spacing: 12) {
            rowIcon(.sliders)
            Text("模型")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.ink)
            Spacer(minLength: 8)
            TextField("模型名", text: Binding(
                get: { app.modelName },
                set: { app.modelName = $0 }
            ))
            .multilineTextAlignment(.trailing)
            .font(RDFont.sans(12, relativeTo: .footnote))
            .foregroundStyle(RDColor.inkSecondary)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .frame(maxWidth: 190)
            .accessibilityIdentifier("settings.model")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 62)
    }

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                rowIcon(.lock)
                VStack(alignment: .leading, spacing: 2) {
                    Text("API Key")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.ink)
                    Text(app.keyStatus.label)
                        .font(RDFont.uiTiny)
                        .foregroundStyle(app.keyStatus == .missing ? RDColor.faint : RDColor.pine)
                        .accessibilityIdentifier("settings.keyStatus")
                }
                Spacer()
                if app.keyStatus != .missing {
                    Text(app.maskedKey)
                        .font(RDFont.sans(11, weight: .regular, relativeTo: .caption2))
                        .foregroundStyle(RDColor.muted)
                        .accessibilityIdentifier("settings.keyMasked")
                }
            }

            HStack(spacing: 8) {
                SecureField("sk-...", text: $keyInput)
                    .font(RDFont.sans(12, relativeTo: .footnote))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(RDColor.line, lineWidth: 1)
                    }
                    .accessibilityIdentifier("settings.key")

                Button {
                    RDHaptic.select()
                    app.saveKey(keyInput)
                    keyInput = ""
                } label: {
                    Text(app.keyStatus.isSaved ? "已保存" : "保存")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(app.keyStatus.isSaved ? RDColor.pine : RDColor.accent)
                        .frame(minWidth: 52, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("settings.saveKey")
            }

            Text("Key 先存本机 Keychain（仅这台设备）；不可用时只在这次运行的内存里，重启就清空。不写日志、不进截图。")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: Preferences

    private var preferencesToggle: some View {
        HStack(spacing: 12) {
            rowIcon(.person)
            VStack(alignment: .leading, spacing: 2) {
                Text("陪读偏好")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                Text("\(app.notes.count) 条观察 · 开启时最多带 3 条")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { app.preferencesEnabled },
                set: { app.preferencesEnabled = $0 }
            ))
            .labelsHidden()
            .tint(RDColor.accent)
            .accessibilityLabel("陪读偏好")
            .accessibilityIdentifier("settings.preferencesToggle")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 62)
    }

    private func noteRow(_ note: CoachNoteSnapshot) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(note.text)
                    .font(RDFont.serif(14, relativeTo: .subheadline))
                    .lineSpacing(3)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(note.enabled ? "会带入会话" : "已关闭")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: Binding(
                get: { note.enabled },
                set: { _ in Task { await app.toggleNote(note) } }
            ))
            .labelsHidden()
            .tint(RDColor.accent)
            .accessibilityLabel("开关这条偏好")

            Button {
                RDHaptic.tap()
                Task { await app.deleteNote(note) }
            } label: {
                RDIcon(name: .trash, size: 14, lineWidth: 1.6)
                    .foregroundStyle(RDColor.muted)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("删除这条偏好")
            .accessibilityIdentifier("settings.note.delete")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var addNoteRow: some View {
        Button {
            RDHaptic.tap()
            Task { await app.addSampleNote() }
        } label: {
            HStack(spacing: 10) {
                RDIcon(name: .plus, size: 13, lineWidth: 1.8)
                Text("加一条（演示，最多 5 条）")
                    .font(RDFont.uiSmall)
                Spacer()
            }
            .foregroundStyle(RDColor.muted)
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier("settings.note.add")
    }

    // MARK: Sync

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
        HStack(spacing: 12) {
            rowIcon(icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                Text(detail)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    private let sections: [(String, String, String)] = [
        ("01", "我不看你的书", "读透不存非公版全文，也不要求你上传。你写下的只是转述、例子，和一个位置。"),
        ("02", "AI 看得到什么", "当前会话里你说的话，以及你允许带入的少量旧卡和陪读偏好。它看不到书的原文，也不会假装看过。"),
        ("03", "数据在哪里", "本地存储，加你的 iCloud 私有库。没有账号系统，读透没有自己的服务器。"),
        ("04", "你能做什么", "随时关掉偏好、导出卡片、删除全部数据。删掉的卡不会再进入后续上下文。")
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

                Text("版本 0.2 · 2026-12")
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

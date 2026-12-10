import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var showDeleteConfirm = false
    @State private var preferencesOn = false

    private let models = ["GLM-4-Flash", "DeepSeek-V3", "通义千问 Max"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                section("AI 与模型") {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            rowIcon(.spark)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("模型")
                                    .font(RDFont.uiSmall)
                                    .foregroundStyle(RDColor.ink)
                                Text("你的 Key，直连模型")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer()
                            Menu {
                                ForEach(models, id: \.self) { name in
                                    Button {
                                        model.setModel(name)
                                    } label: {
                                        if name == model.modelName {
                                            Label(name, systemImage: "checkmark")
                                        } else {
                                            Text(name)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(model.modelName)
                                        .font(RDFont.uiSmallMedium)
                                        .foregroundStyle(RDColor.inkSecondary)
                                    RDIcon(name: .chevronDown, size: 12, lineWidth: 1.8)
                                        .foregroundStyle(RDColor.muted)
                                }
                                .frame(minHeight: 44)
                            }
                            .accessibilityLabel("选择模型，当前 \(model.modelName)")
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 62)

                        RDDivider(inset: 58)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                rowIcon(.sliders)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("语气")
                                        .font(RDFont.uiSmall)
                                        .foregroundStyle(RDColor.ink)
                                    Text(model.tone.detail)
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.faint)
                                }
                                Spacer()
                            }

                            HStack(spacing: 4) {
                                ForEach(CompanionTone.allCases) { tone in
                                    Button {
                                        RDHaptic.select()
                                        withAnimation(RDMotion.quick) { model.tone = tone }
                                    } label: {
                                        Text(tone.rawValue)
                                            .font(RDFont.uiSmallMedium)
                                            .foregroundStyle(model.tone == tone ? RDColor.inkButtonLabel : RDColor.inkSecondary)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 36)
                                            .background {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(model.tone == tone ? RDColor.ink : Color.clear)
                                            }
                                            .padding(.vertical, 4)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(RDPressStyle())
                                    .accessibilityAddTraits(model.tone == tone ? .isSelected : [])
                                }
                            }
                            .padding(4)
                            .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(RDColor.line, lineWidth: 1)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)

                        RDDivider(inset: 58)

                        HStack(spacing: 12) {
                            rowIcon(.lock)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("API Key")
                                    .font(RDFont.uiSmall)
                                    .foregroundStyle(RDColor.ink)
                                Text("只保存在这台 iPhone")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer()
                            Text("sk-••••••••3f2a")
                                .font(RDFont.sans(11, weight: .regular, relativeTo: .caption2))
                                .foregroundStyle(RDColor.muted)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 62)
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                }

                section("教练与偏好") {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            rowIcon(.spark)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("教练方法")
                                    .font(RDFont.uiSmall)
                                    .foregroundStyle(RDColor.ink)
                                Text("coach-v1.0 · 6 个类型")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer()
                            RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 62)

                        RDDivider(inset: 58)

                        HStack(spacing: 12) {
                            rowIcon(.person)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("陪读偏好")
                                    .font(RDFont.uiSmall)
                                    .foregroundStyle(RDColor.ink)
                                Text("默认关闭 · 最多 5 条")
                                    .font(RDFont.uiTiny)
                                    .foregroundStyle(RDColor.faint)
                            }
                            Spacer()
                            Toggle("", isOn: $preferencesOn)
                                .labelsHidden()
                                .tint(RDColor.accent)
                                .accessibilityLabel("陪读偏好")
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 62)
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                }

                section("记忆与隐私") {
                    VStack(spacing: 0) {
                        Button {
                            RDHaptic.tap()
                            model.sheet = .memory
                        } label: {
                            settingsRow(
                                icon: .spark,
                                title: "AI 记得什么",
                                detail: "记得 \(model.memoryCards.count) 张旧卡 · 可随时关掉"
                            ) {
                                RDIcon(name: .chevronRight, size: 13, lineWidth: 1.7)
                                    .foregroundStyle(RDColor.faint)
                            }
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))
                        .accessibilityLabel("AI 记得什么，当前记得 \(model.memoryCards.count) 张旧卡")

                        RDDivider(inset: 58)

                        Button {
                            model.exportData()
                        } label: {
                            settingsRow(
                                icon: .share,
                                title: "导出我的数据",
                                detail: "Markdown，卡片和来源都在"
                            ) {
                                EmptyView()
                            }
                        }
                        .buttonStyle(RDPressStyle(scale: 0.997))

                        RDDivider(inset: 58)

                        Button {
                            showDeleteConfirm = true
                        } label: {
                            HStack(spacing: 12) {
                                rowIcon(.trash, tint: RDColor.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("删除所有数据")
                                        .font(RDFont.uiSmall)
                                        .foregroundStyle(RDColor.accent)
                                    Text("书架、卡片和草稿")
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
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                }

                section("关于") {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("读透不替你读。")
                                .font(RDFont.serif(19, relativeTo: .headline))
                                .foregroundStyle(RDColor.ink)
                            Text("不存非公版全文，不引用原文，不判断对错，不编造标准答案。")
                                .font(RDFont.serif(13, relativeTo: .footnote))
                                .lineSpacing(5)
                                .foregroundStyle(RDColor.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))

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
                        .padding(.top, 14)

                        HStack {
                            Text("版本")
                                .font(RDFont.uiSmall)
                                .foregroundStyle(RDColor.ink)
                            Spacer()
                            Text("0.5.3 · UI 原型")
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.faint)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 54)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                        .padding(.top, 14)
                    }
                }

                Text("所有数据只在这台 iPhone 和你的 iCloud 里。")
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
        .navigationBarHidden(true)
        .confirmationDialog("删除所有数据？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除全部", role: .destructive) { model.deleteAllData() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("书架、思考卡和草稿都会消失，且不能撤销。")
        }
    }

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

    private func rowIcon(_ icon: RDIconName, tint: Color = RDColor.muted) -> some View {
        RDIcon(name: icon, size: 15, lineWidth: 1.6)
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(RDColor.line.opacity(0.45), in: Circle())
    }

    private func settingsRow<Trailing: View>(icon: RDIconName,
                                             title: String,
                                             detail: String,
                                             @ViewBuilder trailing: () -> Trailing) -> some View {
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

// MARK: - Memory sheet

struct MemorySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "AI 记得什么",
                subtitle: "只在你允许时带入",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("新会话最多带入 3 张旧卡。关掉之后，它不再进入任何上下文。")
                        .font(RDFont.serif(14, relativeTo: .subheadline))
                        .lineSpacing(5)
                        .foregroundStyle(RDColor.muted)
                        .padding(.bottom, 16)

                    VStack(spacing: 0) {
                        ForEach(model.confirmedCards) { card in
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(card.judgment)
                                        .font(RDFont.serif(15, relativeTo: .subheadline))
                                        .lineSpacing(3)
                                        .foregroundStyle(RDColor.ink)
                                        .lineLimit(2)
                                    Text("\(card.bookTitle) · \(card.chapterTitle)")
                                        .font(RDFont.uiTiny)
                                        .foregroundStyle(RDColor.faint)
                                }
                                Spacer(minLength: 6)
                                Toggle("", isOn: Binding(
                                    get: { model.memoryCardIDs.contains(card.id) },
                                    set: { _ in model.toggleMemory(for: card.id) }
                                ))
                                .labelsHidden()
                                .tint(RDColor.accent)
                                .accessibilityLabel("允许 AI 记住这张卡")
                            }
                            .padding(.vertical, 14)

                            if card.id != model.confirmedCards.last?.id {
                                RDDivider()
                            }
                        }
                    }

                    Text("记忆只在本地。删除一张卡，它也会从这里消失。")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                        .padding(.top, 16)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background(RDColor.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    private let sections: [(String, String, String)] = [
        ("01", "我不看你的书", "读透不存非公版全文，也不要求你上传。你写下的只是转述、例子，和一个位置。"),
        ("02", "AI 看得到什么", "当前会话里你说的话，以及你允许带入的少量旧卡。它看不到书的原文，也不会假装看过。"),
        ("03", "数据在哪里", "本地 Core Data，加你的 iCloud 私有库。没有账号系统，读透没有自己的服务器。"),
        ("04", "你能做什么", "随时关掉记忆、导出卡片、删除全部数据。删掉的卡不会再进入后续上下文。")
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
                    }
                    .padding(.top, 28)
                }

                Text("版本 0.1 · 2026-12")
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
    }
}

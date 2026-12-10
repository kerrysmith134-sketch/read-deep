import SwiftUI

/// Three screens: the boundary, the data / AI terms, and BYOK. Skippable.
struct OnboardingView: View {
    @Environment(AppContainer.self) private var app

    @State private var step = 0
    @State private var key = ""
    @State private var savedKey = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            progress

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch step {
                    case 0: boundary
                    case 1: dataAndAI
                    default: byok
                    }
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 32)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)

            bottomBar
        }
        .background(RDColor.paper.ignoresSafeArea())
        .onAppear {
            key = app.apiKey
            if app.onboardingStep > 0 { step = app.onboardingStep }
        }
        .onChange(of: app.onboardingStep) { _, value in
            if value > 0 { step = value }
        }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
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
            Spacer()
            Button(step == 2 ? "稍后配置" : "跳过") { finish() }
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(RDColor.muted)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("onboarding.skip")
        }
        .padding(.horizontal, RDSpace.page)
        .padding(.top, 8)
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? RDColor.ink : RDColor.line)
                    .frame(height: 3)
            }
        }
        .padding(.horizontal, RDSpace.page)
        .padding(.top, 14)
        .animation(RDMotion.quick, value: step)
        .accessibilityElement()
        .accessibilityLabel("第 \(step + 1) 步，共 3 步")
    }

    // MARK: Steps

    private var boundary: some View {
        VStack(alignment: .leading, spacing: 18) {
            RDText.Kicker(text: "读透 · 先认识一下")
            Text("它不替你读。\n你读完，讲给它听。")
                .font(RDFont.serif(34, weight: .light, relativeTo: .largeTitle))
                .lineSpacing(8)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("读透不提供摘要、书评或标准答案，也不会假装读过你的书。它只做一件事：接住你的话，问一个问题，直到你把理解讲清楚。")
                .font(RDFont.readingSmall)
                .lineSpacing(8)
                .foregroundStyle(RDColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                RDSeal(size: 26)
                Text("你讲，我来问。")
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .foregroundStyle(RDColor.muted)
            }
            .padding(.top, 8)
        }
    }

    private var dataAndAI: some View {
        VStack(alignment: .leading, spacing: 18) {
            RDText.Kicker(text: "数据 · 说清楚")
            Text("书和思考卡\n都在你手里。")
                .font(RDFont.serif(32, weight: .light, relativeTo: .largeTitle))
                .lineSpacing(7)
                .foregroundStyle(RDColor.ink)

            infoRow("本机 + 你的 iCloud", "不经过读透的服务器；换手机时由 iCloud 对齐。")
            infoRow("对话发给你选的供应商", "只带 genre 等短标签，不带书名、作者、章节或原文。")
            infoRow("可导出、可删除", "单张卡、单本书或全部数据；导出由你自己触发。")

            Text("读透不承诺“数据不出设备”。AI 请求会离开这台 iPhone，发给你选择的模型供应商。")
                .font(RDFont.uiTiny)
                .lineSpacing(5)
                .foregroundStyle(RDColor.faint)
                .padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var byok: some View {
        VStack(alignment: .leading, spacing: 18) {
            RDText.Kicker(text: "AI · 用你自己的 Key")
            Text("先把自己的 Key\n放进来。")
                .font(RDFont.serif(32, weight: .light, relativeTo: .largeTitle))
                .lineSpacing(7)
                .foregroundStyle(RDColor.ink)
            Text("外部试点不提供共享 Key。你用自己的模型账号，对话直接发给该供应商。")
                .font(RDFont.readingSmall)
                .lineSpacing(7)
                .foregroundStyle(RDColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                providerRow
                RDDivider()
                modelRow
                RDDivider()
                keyRow
                Text(keySavedText)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                Button {
                    RDHaptic.select()
                    app.saveKey(key)
                    savedKey = !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                } label: {
                    HStack(spacing: 6) {
                        Text(savedKey ? "已记在本机" : "记在本机（演示）")
                            .font(RDFont.uiSmallMedium)
                        if savedKey {
                            RDIcon(name: .check, size: 12, lineWidth: 1.8)
                        }
                    }
                    .foregroundStyle(savedKey ? RDColor.pine : RDColor.accent)
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("onboarding.saveKey")
            }
            .padding(16)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(RDColor.line, lineWidth: 1)
            }

        }
    }

    private var providerRow: some View {
        HStack {
            Text("供应商")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.ink)
            Spacer()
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
            .accessibilityIdentifier("onboarding.provider")
            .accessibilityLabel("选择供应商，当前 \(app.currentProvider.displayName)")
        }
    }

    private var modelRow: some View {
        HStack {
            Text("模型")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.ink)
            Spacer()
            TextField("模型名", text: Binding(
                get: { app.modelName },
                set: { app.modelName = $0 }
            ))
            .multilineTextAlignment(.trailing)
            .font(RDFont.uiSmall)
            .foregroundStyle(RDColor.inkSecondary)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .frame(maxWidth: 190)
            .accessibilityIdentifier("onboarding.model")
        }
        .frame(minHeight: 44)
    }

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("API Key")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.ink)
            SecureField("sk-...", text: $key)
                .font(RDFont.sans(13, relativeTo: .footnote))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .accessibilityIdentifier("onboarding.key")
            Text("演示版只存在内存里，重启就清空；不会发起真实网络请求。")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
        }
    }

    private var keySavedText: String {
        if savedKey { return "已记录。演示环境不联网校验，也不会写入磁盘。" }
        return "只保存在这台 iPhone；不 iCloud 同步。"
    }

    private func infoRow(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RDIcon(name: .check, size: 13, lineWidth: 1.8)
                .foregroundStyle(RDColor.pine)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.ink)
                Text(detail)
                    .font(RDFont.uiSmall)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Bottom

    private var bottomBar: some View {
        VStack(spacing: 0) {
            RDDivider()
            HStack(spacing: 12) {
                if step > 0 {
                    Button("上一步") {
                        RDHaptic.tap()
                        withAnimation(RDMotion.quick) { step -= 1 }
                    }
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.muted)
                    .frame(width: 64, height: 56)
                }
                RDButton(title: step == 2 ? "开始使用" : "继续", icon: .arrowRight) {
                    if step == 2 {
                        finish()
                    } else {
                        withAnimation(RDMotion.quick) { step += 1 }
                    }
                }
                .accessibilityIdentifier("onboarding.continue")
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.vertical, 10)
        }
        .background(RDColor.paper)
    }

    private func finish() {
        RDHaptic.success()
        app.didOnboard = true
        app.tab = .read
    }
}

#Preview {
    OnboardingView()
        .environment(AppContainer(screenshot: .onboarding))
}

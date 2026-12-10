import SwiftUI

/// v0.5.3 Onboarding: boundary → data / BYOK → ready.
/// Prototype only: no network, no real key validation.
struct OnboardingView: View {
    let onDone: () -> Void

    @State private var step: Int
    @State private var key = "sk-••••••••••••3f2a"
    @State private var tested = false

    init(initialStep: Int = 0, onDone: @escaping () -> Void) {
        self.onDone = onDone
        _step = State(initialValue: initialStep)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? RDColor.ink : RDColor.line)
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch step {
                    case 0: boundary
                    case 1: dataAndAI
                    default: byok
                    }
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 38)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)

            bottomBar
        }
        .background(RDColor.paper.ignoresSafeArea())
    }

    private var boundary: some View {
        VStack(alignment: .leading, spacing: 18) {
            RDText.Kicker(text: "读透 · 先认识一下")
            Text("它不替你读。\n你读完，讲给它听。")
                .font(RDFont.serif(34, weight: .light, relativeTo: .largeTitle))
                .lineSpacing(8)
                .foregroundStyle(RDColor.ink)
            Text("读透不提供摘要、书评或标准答案，也不会假装读过你的书。它只做一件事：接住你的话，问一个问题，直到你把理解讲清楚。")
                .font(RDFont.readingSmall)
                .lineSpacing(8)
                .foregroundStyle(RDColor.inkSecondary)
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
            infoRow("对话发给你选的供应商", "外部试点用自己的 Key；具体数据条款以供应商为准。")
            infoRow("可导出、可删除", "单张卡、单本书或全部数据；iCloud 备份可能保留一段时间。")

            Text("读透不承诺“数据不出设备”。AI 请求会离开这台 iPhone，发给你选择的模型供应商。")
                .font(RDFont.uiTiny)
                .lineSpacing(5)
                .foregroundStyle(RDColor.faint)
                .padding(.top, 4)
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

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("供应商")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.ink)
                    Spacer()
                    Text("Agnes ›")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.muted)
                }
                RDDivider()
                Text("API Key")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.ink)
                TextField("sk-...", text: $key)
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
                Text("只保存在这台 iPhone；不 iCloud 同步。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                Button {
                    RDHaptic.select()
                    withAnimation(RDMotion.quick) { tested = true }
                } label: {
                    HStack(spacing: 6) {
                        Text(tested ? "连接正常" : "测试连接")
                            .font(RDFont.uiSmallMedium)
                        if tested {
                            RDIcon(name: .check, size: 12, lineWidth: 1.8)
                        }
                    }
                    .foregroundStyle(tested ? RDColor.pine : RDColor.accent)
                    .frame(minHeight: 44)
                }
            }
            .padding(16)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button("稍后配置，先逛书架") { onDone() }
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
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
            }
        }
    }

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
                    if step == 2 { onDone() } else { withAnimation(RDMotion.quick) { step += 1 } }
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.vertical, 10)
        }
        .background(RDColor.paper)
    }
}
